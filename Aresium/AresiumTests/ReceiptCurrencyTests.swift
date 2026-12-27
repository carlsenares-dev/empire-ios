import Foundation
import Testing
@testable import Aresium

/// A receipt's currency from its reading to the stored row, in a store that counts in euros and in one that doesn't.
@MainActor
struct ReceiptCurrencyTests {
    private typealias T = HomeTest
    private static let yen = HomeCurrency("JPY")!, francs = HomeCurrency("CHF")!
    private static let gap = "\u{a0}"

    // MARK: helpers

    private func phone(_ home: HomeCurrency = .euro, chosen: [String] = ["groceries", "eating-out"]) async throws -> PhoneBackend {
        let phone = try await PhoneTest.backend(chosen: chosen)
        _ = try await phone.ledger.setHomeCurrency(home)
        return phone
    }

    /// A slip with these rows under the shop and the day, each with its amount at the right.
    private func slip(_ rows: (String, String)..., codes: [String] = []) -> ReceiptCapture {
        var pieces = [("MUSTERMARKT", 0.1, 0.05), ("26.10.2025", 0.1, 0.1)]
        for (index, row) in rows.enumerated() {
            let y = 0.2 + Double(index) * 0.05
            pieces.append((row.0, 0.1, y))
            if !row.1.isEmpty { pieces.append((row.1, 0.7, y)) }
        }
        return ReceiptCapture(observations: pieces.map { .init(text: $0.0, x: $0.1, y: $0.2, width: 0.25, height: 0.03) }, codes: codes)
    }

    private func check(_ capture: ReceiptCapture, in phone: PhoneBackend, home: HomeCurrency,
                       language: AppLanguage = .english) async throws -> ReceiptCheckModel {
        let check = ReceiptCheckModel(reading: try await phone.readReceipt(capture), phone: phone, home: home, language: language)
        await check.load()
        return check
    }

    private func stored(_ total: String, _ currency: String, id: String = "slip", cost: String? = nil, in costCurrency: String? = nil,
                        method: ReceiptMethod = .cash) -> LedgerReceipt {
        LedgerReceipt(id: id, date: "2025-10-20", time: "12:15", shop: "Fictional Kiosk", total: total, currency: currency, euroAmount: cost,
                      method: method, category: "groceries", categorySource: .starter, rows: ["Fictional row"], from: "text",
                      paymentID: nil, created: Date(timeIntervalSince1970: 1_000), shopAsRead: "FICTIONAL KIOSK",
                      homeAmountCurrency: costCurrency)
    }

    private func edit(_ id: String = "slip", in phone: PhoneBackend, home: HomeCurrency,
                      language: AppLanguage = .english) async throws -> ReceiptCheckModel {
        let receipt = try #require(try await phone.receipt(id))
        let check = ReceiptCheckModel(editing: receipt, phone: phone, home: home, language: language)
        await check.load()
        return check
    }

    private static let openLine = "The receipt doesn’t say its currency."
    private static let twoLine = "This slip names two currencies. Check the amount and the currency."

    // MARK: reading

    private struct Slip {
        let name: String, total: (String, String)
        var paid: (String, String)?
        var code: String?
        let source: ReceiptReading.CurrencySource
        /// What is proposed under a home in euros and in pounds.
        let euro: String?, pounds: String?
        var amount = 12.34, sure = true
        let line: String?
    }

    private static let slips = [
        Slip(name: "£", total: ("TOTAL", "£12.34"), source: .stated, euro: "GBP", pounds: "GBP", line: nil),
        Slip(name: "EUR", total: ("TOTAL", "EUR 12.34"), source: .stated, euro: "EUR", pounds: "EUR", line: nil),
        Slip(name: "$", total: ("TOTAL", "$12.34"), source: .symbol, euro: "USD", pounds: "USD", line: openLine),
        Slip(name: "kr", total: ("TOTAL", "120,00 kr"), source: .ambiguous, euro: nil, pounds: nil, amount: 120, line: nil),
        Slip(name: "none", total: ("TOTAL", "12.34"), source: .assumed, euro: "EUR", pounds: "GBP", line: openLine),
        Slip(name: "two", total: ("TOTAL", "CHF 12.34"), paid: ("VISA", "EUR 13.10"), source: .ambiguous, euro: "CHF", pounds: "CHF",
             sure: false, line: twoLine),
        Slip(name: "register code", total: ("TOTAL", "12.34"), code: ReceiptSample.code, source: .stated, euro: "EUR", pounds: "EUR",
             amount: 27.65, line: nil)
    ]

    @Test(arguments: ["£", "EUR", "$", "kr", "none", "two", "register code"], ["EUR", "GBP"])
    func aSlipProposesItsCurrencyAndSaysWhenItIsOpen(name: String, code: String) async throws {
        try await T.open {
            let slip = try #require(Self.slips.first { $0.name == name })
            let home = try #require(HomeCurrency(code)), phone = try await phone(home)
            let capture = slip.paid.map { self.slip(slip.total, $0, ("Card", "")) }
                ?? self.slip(slip.total, ("Card", ""), codes: slip.code.map { [$0] } ?? [])
            let check = try await check(capture, in: phone, home: home)
            let proposed = home == .euro ? slip.euro : slip.pounds
            #expect(check.reading.currencySource == slip.source && check.reading.total == slip.amount)
            #expect(check.currency == proposed && check.currencyNote == slip.line)
            #expect(check.mark(.total) == (slip.sure ? .sure : .unsure), "the amount has a mark of its own")
            #expect(check.fieldsToCheck.contains(.total) == (slip.line != nil || !slip.sure))
            #expect(check.fieldsRead.contains(.total) != check.fieldsToCheck.contains(.total))
            check.method = .card
            if proposed == nil {
                #expect(check.missing == "Choose the currency.")
                check.currency = "SEK"
            }
            _ = try #require(await check.save())
            let receipt = try #require(try await phone.receipts().first)
            #expect(receipt.currency == proposed ?? "SEK" && receipt.totalValue == slip.amount)
            #expect(receipt.euroAmount == nil && receipt.homeAmountCurrency == nil)
        }
    }

    /// Without a home of its own the store reads a slip in the proposed currency, and the first receipt settles that.
    @Test func aNewStoreReadsInTheRegionsCurrency() async throws {
        try await T.open {
            let phone = try await PhoneTest.backend()
            let reading = try await phone.readReceipt(slip(("TOTAL", "12.34"), ("Card", "")))
            #expect(reading.currency == "GBP" && reading.currencySource == .assumed)
            let capture = ReceiptCaptureModel { phone }
            capture.read([ReceiptPage(image: ReceiptSample.blankImage())])
            await capture.finished()
            guard case .checking(let check)? = capture.reading?.phase else { Issue.record("no window"); return }
            #expect(check.nothingRead && check.currency == "GBP" && check.home == T.pounds)
            (check.totalText, check.method) = ("12.30", .cash)
            check.date = try #require(ReceiptDay.date("2025-10-20"))
            #expect(check.missing == nil, "pounds cost no other money")
            _ = try #require(await check.save())
            #expect(try await phone.ledger.settingsForTest() == ["GBP"])
            #expect(try await phone.dashboard().total.expense == 12.3)
        }
        // While other home currencies are closed, a new store reads in euros.
        let closed = try await PhoneTest.backend()
        #expect(try await closed.readReceipt(slip(("TOTAL", "12.34"))).currency == "EUR")
    }

    // MARK: the check window

    private func reading(_ source: ReceiptReading.CurrencySource?, currency: String? = "EUR", total: Double? = 27.65) -> ReceiptReading {
        ReceiptReading(shop: "MUSTERMARKT LINDE", date: "2025-10-26", time: "12:00", total: total, currency: currency, method: .card,
                       language: "de", from: "text", rows: ["MUSTERMARKT LINDE"],
                       sure: .init(shop: true, date: true, total: total != nil, method: true), currencySource: source)
    }

    @Test func aStatedReceiptInEurosIsSavedAsBefore() async throws {
        let phone = try await phone()
        let check = ReceiptCheckModel(reading: reading(.stated), phone: phone, language: .english)
        await check.load()
        #expect(check.fieldsToCheck.isEmpty && check.currencyNote == nil && check.canSave && !check.showsHomeAmount)
        #expect(check.totalText == "27.65" && check.currency == "EUR")
        #expect(check.currencyChoices == ["EUR", "GBP", "USD", "CAD", "AUD", "CHF", "SEK", "NOK", "DKK", "PLN", "CZK", "HUF"])
        let draft = try #require(check.draft())
        #expect(draft == ReceiptDraft(date: "2025-10-26", time: "12:00", shop: "MUSTERMARKT LINDE", total: 27.65, currency: "EUR",
                                      euroAmount: nil, method: .card, category: nil, categorySource: .none,
                                      rows: ["MUSTERMARKT LINDE"], from: "text", shopAsRead: "MUSTERMARKT LINDE"))
        #expect(await check.save() == .waiting)
        let receipt = try #require(try await phone.receipts().first)
        #expect(receipt.total == "27.65" && receipt.currency == "EUR" && receipt.euroAmount == nil && receipt.homeAmountCurrency == nil)
    }

    /// The proposal may be the euro itself: it is confirmed with the amount all the same.
    @Test(arguments: [ReceiptReading.CurrencySource.symbol, .inferred, .assumed, .unknown, .ambiguous])
    func anOpenCurrencyInEurosIsConfirmedToo(source: ReceiptReading.CurrencySource) async throws {
        let phone = try await phone()
        let check = ReceiptCheckModel(reading: reading(source), phone: phone, language: .english)
        await check.load()
        #expect(check.fieldsToCheck == [.total] && check.fieldsRead == [.shop, .date, .method])
        #expect(check.currencyNote == (source == .ambiguous ? Self.twoLine : Self.openLine))
        #expect(check.note(.total) == nil && check.currency == "EUR" && check.canSave)
        _ = try #require(await check.save())
        #expect(try await phone.receipts().first?.currency == "EUR")
        let german = ReceiptCheckModel(reading: reading(source), phone: phone, language: .german)
        #expect(german.currencyNote == (source == .ambiguous
            ? "Auf diesem Beleg stehen zwei Währungen. Prüf den Betrag und die Währung." : "Auf dem Beleg steht keine Währung."))
    }

    @Test func noLineWhereTheReceiptStatesItOrThePersonTypesEverything() async throws {
        let phone = try await phone()
        @MainActor func note(_ reading: ReceiptReading) -> String? {
            ReceiptCheckModel(reading: reading, phone: phone, language: .english).currencyNote
        }
        #expect(note(reading(.stated)) == nil && note(reading(nil)) == nil)
        #expect(note(reading(.ambiguous, currency: nil)) == nil, "Choose says it")
        var nothing = ReceiptReading.nothing(in: .euro)
        #expect(note(nothing) == nil)
        nothing.currencySource = .assumed
        let check = ReceiptCheckModel(reading: nothing, phone: phone, language: .english)
        #expect(check.nothingRead && check.currencyNote == nil && check.fieldsToCheck == ReceiptCheckModel.Field.allCases)
        nothing.shop = "MUSTERMARKT LINDE"
        #expect(note(nothing) == Self.openLine, "a slip with something on it")

        try await phone.ledger.addReceipt(stored("12.34", "EUR", method: .card))
        let editing = try await edit(in: phone, home: .euro)
        #expect(editing.currencyNote == nil && editing.fieldsToCheck.isEmpty)
    }

    @Test func theCurrenciesOffered() async throws {
        let phone = try await phone()
        @MainActor func choices(_ own: String?, _ home: HomeCurrency) -> [String] {
            ReceiptCheckModel(reading: reading(.stated, currency: own), phone: phone, home: home).currencyChoices
        }
        let usual = ReceiptCheckModel.currencies
        #expect(choices("EUR", .euro) == usual && choices(nil, .euro) == usual && choices("CHF", .euro) == usual)
        #expect(choices("JPY", .euro) == ["JPY"] + usual, "as always")
        #expect(choices("GBP", T.pounds) == ["GBP", "EUR", "USD", "CAD", "AUD", "CHF", "SEK", "NOK", "DKK", "PLN", "CZK", "HUF"])
        #expect(choices("BHD", T.pounds) == ["GBP", "EUR", "USD", "CAD", "AUD", "CHF", "SEK", "NOK", "DKK", "PLN", "CZK", "HUF", "BHD"])
        #expect(choices("JPY", Self.yen) == ["JPY"] + usual)
    }

    @Test func anotherCurrencyKeepsTheTypedTotal() async throws {
        let phone = try await phone()
        let check = ReceiptCheckModel(reading: reading(.symbol, currency: "USD", total: 12.5), phone: phone, home: Self.yen,
                                      language: .english)
        #expect(check.totalText == "12.50" && check.canSave)
        check.currency = "JPY"
        #expect(check.totalText == "12.50" && check.missing == "JPY has no decimals.")
        check.currency = "CHF"
        #expect(check.totalText == "12.50" && check.canSave && check.draft()?.total == 12.5)
    }

    /// Dinars have three decimals: they are typed, saved and shown again with them. What a slip says stays as it was read.
    @Test func aTotalWithThreeDecimals() async throws {
        let phone = try await phone()
        let check = ReceiptCheckModel(reading: reading(.stated, currency: "KWD", total: 12.34), phone: phone, home: .euro,
                                      language: .english)
        #expect(check.totalText == "12.340" && check.total == 12.34)
        check.totalText = "12.345"
        #expect(check.total == 12.345)
        #expect(check.draft()?.receipt().total == "12.345")
        try await phone.ledger.addReceipt(stored("12.345", "KWD"))
        let editing = try await edit(in: phone, home: .euro)
        #expect(editing.totalText == "12.345" && !editing.hasChanges)
        editing.totalText = "12345"
        #expect(editing.hasChanges && editing.total == 12_345)
    }

    /// Only the currency is changed: the amount stays, whether it was saved, read or typed.
    @Test func aTotalStaysTheSameAmountInAnotherCurrency() async throws {
        for home in [HomeCurrency.euro, T.pounds] {
            let phone = try await phone(home)
            try await phone.ledger.addReceipt(stored("12.34", "KWD", method: .card))
            let saved = try await edit(in: phone, home: home)
            #expect(saved.totalText == "12.340")
            saved.currency = "EUR"
            #expect(saved.totalText == "12.34" && saved.total == 12.34 && saved.draft()?.receipt().total == "12.34")
            saved.currency = "KWD"
            #expect(saved.totalText == "12.340" && saved.total == 12.34 && !saved.hasChanges)

            // The other way, and typed in German.
            let typed = ReceiptCheckModel(reading: reading(.stated, currency: "KWD", total: 5), phone: phone, home: home, language: .german)
            typed.currency = "EUR"
            typed.totalText = "1.234"
            typed.currency = "KWD"
            #expect(typed.totalText == "1234,000" && typed.total == 1_234)
            typed.totalText = "0,5"
            typed.currency = "GBP"
            #expect(typed.totalText == "0,50" && typed.total == 0.5)
        }
    }

    /// Euros have no place for the third decimal: the digits stay in sight, and nothing is saved until they are typed again.
    @Test func aThirdDecimalIsRefusedInACurrencyWithoutIt() async throws {
        let phone = try await phone()
        try await phone.ledger.addReceipt(stored("12.345", "KWD", method: .card))
        let saved = try await edit(in: phone, home: .euro)
        let typed = ReceiptCheckModel(reading: reading(.stated, currency: "KWD", total: 5), phone: phone, home: .euro, language: .english)
        typed.method = .card
        typed.totalText = "12.345"
        for check in [saved, typed] {
            for code in ["EUR", "GBP"] {
                check.currency = code
                #expect(check.totalText == "12.345" && check.total == nil && !check.canSave && check.draft() == nil)
                #expect(check.missing == "Type the total with two decimals.")
            }
            check.currency = "KWD"
            #expect(check.totalText == "12.345" && check.total == 12.345 && check.canSave)
            check.currency = "EUR"
            check.totalText = "12.35"
            #expect(check.total == 12.35 && check.canSave)
        }
        let yen = ReceiptCheckModel(reading: reading(.stated, currency: "KWD", total: 5), phone: phone, home: Self.yen, language: .english)
        yen.totalText = "12.345"
        yen.currency = "JPY"
        #expect(yen.totalText == "12.345" && yen.total == nil && yen.missing == "JPY has no decimals.")
    }

    @Test func aTotalWithoutDecimals() async throws {
        let phone = try await phone()
        let check = ReceiptCheckModel(reading: .nothing(in: Self.yen), phone: phone, home: Self.yen, language: .english)
        check.method = .card
        #expect(ReceiptAmount.placeholder(currency: check.totalDigits, language: .english) == "0")
        #expect(check.missing == "Type the total.")
        check.totalText = "12.50"
        #expect(check.missing == "JPY has no decimals.")
        check.totalText = "1,200"
        #expect(check.missing == nil && check.draft()?.total == 1_200)
        // A slip that names no currency can print an amount yen don't have: it stays in sight.
        let read = ReceiptCheckModel(reading: reading(.assumed, currency: "JPY", total: 12.34), phone: phone, home: Self.yen,
                                     language: .english)
        #expect(read.totalText == "12.34" && read.missing == "JPY has no decimals.")
        #expect(ReceiptCheckModel(reading: reading(.stated, currency: "JPY", total: 1_200), phone: phone, home: Self.yen,
                                  language: .english).totalText == "1200")
        // Under any other home yen are read with two decimals.
        #expect(ReceiptCheckModel(reading: reading(.stated, currency: "JPY", total: 1_200), phone: phone,
                                  language: .english).totalText == "1200.00")
    }

    // MARK: what it cost at home

    @Test(arguments: [("EUR", nil), ("GBP", "GBP")] as [(String, String?)])
    func cashAbroadKeepsTheCurrencyItsCostWasTypedIn(code: String, mark: String?) async throws {
        try await T.open {
            let home = try #require(HomeCurrency(code)), phone = try await phone(home)
            let check = ReceiptCheckModel(reading: reading(.stated, currency: "CHF", total: 12.5), phone: phone, home: home,
                                          language: .english)
            #expect(!check.needsHomeAmount && !check.showsHomeAmount, "a card's bank payment says it")
            check.method = .cash
            #expect(check.needsHomeAmount && check.homeAmountCurrency == code)
            #expect(check.missing == (code == "EUR" ? "Type what it cost in euros." : "Type what it cost in GBP."))
            check.homeText = "11.20"
            #expect(check.canSave && check.draft()?.homeAmountCurrency == mark)
            #expect(await check.save() == .cash)
            let receipt = try #require(try await phone.receipts().first)
            #expect(receipt.total == "12.50" && receipt.currency == "CHF")
            #expect(receipt.euroAmount == "11.20" && receipt.homeAmountCurrency == mark)
            #expect(try await phone.dashboard().total.expense == 11.2)
            check.currency = code
            #expect(!check.needsHomeAmount && check.draft()?.receipt().euroAmount == nil && check.draft()?.receipt().homeAmountCurrency == nil)
        }
    }

    // MARK: editing

    /// An amount the person didn't touch is stored back as it was, whatever the window makes of it.
    @Test(arguments: ["JPY", "EUR"])
    func aNewNameLeavesAnOldAmountAlone(code: String) async throws {
        try await T.open {
            let home = try #require(HomeCurrency(code)), phone = try await phone(home)
            let payment = LedgerPayment(id: "bank", account: T.account.id, source: "bank", externalId: "1", bookingDate: "2025-10-20",
                                        amount: "-12.50", currency: "JPY", text: "Fictional Kiosk", counterparty: "Fictional Kiosk",
                                        category: nil, categorySource: .none, extraCategories: [], sequence: 1)
            let other = LedgerPayment(id: "other", account: T.account.id, source: "bank", externalId: "2", bookingDate: "2025-10-21",
                                      amount: "-90", currency: "JPY", text: "Fictional", category: nil, categorySource: .none,
                                      extraCategories: [], sequence: 2)
            try await phone.ledger.insertPaymentForTest(payment)
            try await phone.ledger.insertPaymentForTest(other)
            for (id, joined) in [("joined", true), ("waiting", false)] {
                var receipt = stored("12.50", "JPY", id: id, method: .card)
                if !joined { receipt.declined = ["other"] }
                try await phone.ledger.addReceipt(receipt)
                if joined { _ = try await phone.ledger.applyReceiptChoice(receipt, paymentID: "bank", automatically: true) }
            }
            for id in ["joined", "waiting"] {
                let before = try #require(try await phone.receipt(id))
                #expect(before.paymentID == (id == "joined" ? "bank" : nil))
                let check = try await edit(id, in: phone, home: home)
                #expect(check.missing == nil && !check.hasChanges && check.matchesAgainNote == nil)
                check.shop = "Fictional Corner"
                #expect(check.matchesAgainNote == nil)
                #expect(await check.save() == .updated)
                var expected = before
                expected.shop = "Fictional Corner"
                #expect(try await phone.receipt(id) == expected)
            }
        }
    }

    /// Odd texts of an old backup go back as they are too.
    @Test func aNewNameLeavesOddTextsAlone() async throws {
        let phone = try await phone()
        try await phone.ledger.addReceipt(stored("12.5", "chf", cost: "13.350", in: "EUR"))
        let before = try #require(try await phone.receipt("slip"))
        let check = try await edit(in: phone, home: .euro)
        #expect(check.totalText == "12.50" && check.currency == "CHF" && check.homeText == "13.35" && check.canSave)
        check.shop = "Fictional Corner"
        #expect(await check.save() == .updated)
        var expected = before
        expected.shop = "Fictional Corner"
        #expect(try await phone.receipt("slip") == expected)

        // Another total is a purchase of its own; the cost beside it wasn't touched.
        let again = try await edit(in: phone, home: .euro)
        again.totalText = "13"
        _ = try #require(await again.save())
        let changed = try #require(try await phone.receipt("slip"))
        #expect(changed.total == "13.00" && changed.currency == "CHF" && changed.euroAmount == "13.350")
    }

    @Test func aCostInAFormerHomeStaysUntilThePurchaseChanges() async throws {
        try await T.open {
            let phone = try await phone(T.pounds)
            try await phone.ledger.addReceipt(stored("12.50", "CHF", cost: "13.35"))
            let before = try #require(try await phone.receipt("slip"))

            // Its name: the cost stays, shown in its own currency.
            let renamed = try await edit(in: phone, home: T.pounds)
            #expect(renamed.showsHomeAmount && renamed.homeText == "13.35" && renamed.homeAmountCurrency == "EUR" && renamed.canSave)
            renamed.shop = "Fictional Corner"
            #expect(renamed.confirmsSave())
            _ = try #require(await renamed.save())
            var expected = before
            expected.shop = "Fictional Corner"
            #expect(try await phone.receipt("slip") == expected)

            // Its total: the cost in pounds is asked, and only the save replaces the old one.
            let changed = try await edit(in: phone, home: T.pounds)
            changed.totalText = "14.00"
            #expect(changed.homeText.isEmpty && changed.homeAmountCurrency == "GBP")
            #expect(changed.missing == "Type what it cost in GBP." && !changed.confirmsSave())
            #expect(try await phone.receipt("slip") == expected, "Cancel keeps it")
            changed.totalText = "12.50"
            #expect(changed.homeText == "13.35" && changed.homeAmountCurrency == "EUR" && !changed.hasChanges, "back as it was")
            changed.totalText = "14.00"
            changed.homeText = "11.90"
            #expect(changed.formerCostQuestion == nil && changed.confirmsSave())
            _ = try #require(await changed.save())
            let replaced = try #require(try await phone.receipt("slip"))
            #expect(replaced.total == "14.00" && replaced.euroAmount == "11.90" && replaced.homeAmountCurrency == "GBP")
            #expect(try await phone.dashboard().total.expense == 11.9)
        }
    }

    /// The old cost itself can be corrected, in its own currency.
    @Test func aCostInAFormerHomeCanBeCorrected() async throws {
        try await T.open {
            let phone = try await phone(T.pounds)
            try await phone.ledger.addReceipt(stored("12.50", "CHF", cost: "13.35"))
            let check = try await edit(in: phone, home: T.pounds)
            check.homeText = ""
            #expect(check.missing == "Type what it cost in euros.")
            check.homeText = "13.53"
            _ = try #require(await check.save())
            let receipt = try #require(try await phone.receipt("slip"))
            #expect(receipt.total == "12.50" && receipt.euroAmount == "13.53" && receipt.homeAmountCurrency == nil)
        }
    }

    enum Unneeded: CaseIterable, Sendable { case card, homeCurrency }

    @Test(arguments: Unneeded.allCases)
    func aSaveThatDropsAFormerCostAsksFirst(change: Unneeded) async throws {
        try await T.open {
            let phone = try await phone(T.pounds)
            try await phone.ledger.addReceipt(stored("12.50", "CHF", cost: "13.35"))
            let before = try await phone.receipt("slip")
            @MainActor func changed(_ language: AppLanguage = .english) async throws -> ReceiptCheckModel {
                let check = try await edit(in: phone, home: T.pounds, language: language)
                if change == .card { check.method = .card } else { check.currency = "GBP" }
                return check
            }
            let german = try await changed(.german)
            #expect(german.formerCostQuestion == "Ohne die Kosten von 13,35\(Self.gap)EUR speichern?")
            let check = try await changed()
            #expect(!check.showsHomeAmount && check.canSave)
            #expect(check.formerCostQuestion == "Save without the cost of EUR\(Self.gap)13.35?")
            #expect(!check.confirmsSave() && check.asksAboutFormerCost)
            #expect(try await phone.receipt("slip") == before, "nothing is saved before the answer")
            _ = try #require(await check.save())
            let after = try #require(try await phone.receipt("slip"))
            #expect(after.euroAmount == nil && after.homeAmountCurrency == nil && after.total == "12.50")
            #expect(after.method == (change == .card ? .card : .cash) && after.currency == (change == .card ? "CHF" : "GBP"))
        }
    }

    /// A receipt whose own currency became the home needs no cost: the old one shows and stays until the purchase changes.
    @Test func aFormerCostOfAReceiptThatNowCountsItself() async throws {
        try await T.open {
            let phone = try await phone(Self.francs)
            try await phone.ledger.addReceipt(stored("12.50", "CHF", cost: "13.35"))
            let before = try await phone.receipt("slip")
            let check = try await edit(in: phone, home: Self.francs)
            #expect(!check.needsHomeAmount && check.showsHomeAmount && check.homeText == "13.35")
            check.category = "eating-out"
            _ = try #require(await check.save())
            let sorted = try #require(try await phone.receipt("slip"))
            #expect(sorted.euroAmount == before?.euroAmount && sorted.homeAmountCurrency == before?.homeAmountCurrency)
            let changed = try await edit(in: phone, home: Self.francs)
            changed.totalText = "14"
            #expect(changed.missing == nil && !changed.confirmsSave() && changed.asksAboutFormerCost)
        }
    }

    @Test func aCostThatWasNeverAskedDoesNotBlockAnotherChange() async throws {
        try await T.open {
            let phone = try await phone(T.pounds)
            try await phone.ledger.addReceipt(stored("20.00", "EUR"))
            let before = try #require(try await phone.receipt("slip"))
            let check = try await edit(in: phone, home: T.pounds)
            #expect(check.showsHomeAmount && check.homeText.isEmpty && check.homeAmountCurrency == "GBP" && check.canSave)
            check.shop = "Fictional Corner"
            _ = try #require(await check.save())
            var expected = before
            expected.shop = "Fictional Corner"
            #expect(try await phone.receipt("slip") == expected)

            let changed = try await edit(in: phone, home: T.pounds)
            changed.totalText = "21"
            #expect(changed.missing == "Type what it cost in GBP.")
            changed.method = .card
            #expect(changed.missing == nil && changed.confirmsSave(), "no cost, no question")
            // Typed unasked, it is kept.
            let typed = try await edit(in: phone, home: T.pounds)
            typed.homeText = "17"
            _ = try #require(await typed.save())
            let receipt = try #require(try await phone.receipt("slip"))
            #expect(receipt.total == "20.00" && receipt.euroAmount == "17.00" && receipt.homeAmountCurrency == "GBP")
        }
    }

    /// In euros the window works as it always did: the cost stays beside a new total, and goes without a word.
    @Test func inEurosACostIsNeverAskedAbout() async throws {
        let phone = try await phone()
        try await phone.ledger.addReceipt(stored("12.50", "CHF", cost: "13.35"))
        let check = try await edit(in: phone, home: .euro)
        check.totalText = "14.00"
        #expect(check.homeText == "13.35" && check.canSave && check.confirmsSave())
        _ = try #require(await check.save())
        let changed = try #require(try await phone.receipt("slip"))
        #expect(changed.total == "14.00" && changed.euroAmount == "13.35" && changed.homeAmountCurrency == nil)
        let card = try await edit(in: phone, home: .euro)
        card.method = .card
        #expect(card.formerCostQuestion == nil && card.confirmsSave())
        _ = try #require(await card.save())
        #expect(try await phone.receipt("slip")?.euroAmount == nil)
    }

    /// The cash receipt in francs of a store an earlier build made, once the store counts in pounds.
    @Test(.enabled(if: HomeTest.isRecorded("ledger-v10.store")))
    func theFrancsOfAnOldStoreUnderPounds() async throws {
        try await T.open {
            let (phone, storage) = try await T.oldStore()
            defer { try? FileManager.default.removeItem(at: storage.root) }
            _ = try await phone.setHomeCurrency(T.pounds)
            let before = try #require(try await phone.receipts().first { $0.currency == "CHF" })
            #expect(before.euroAmount == "13.35" && before.homeAmountCurrency == nil && before.method == .cash)
            let page = ReceiptPageModel(id: before.id, phone: phone) {}
            await page.load()
            await page.beginEdit()
            guard case .checking(let check)? = page.editing?.phase else { Issue.record("no edit window"); return }
            #expect(check.home == T.pounds && check.homeText == "13.35" && check.homeAmountCurrency == "EUR")
            check.shop = "Fictional Corner"
            await page.saveEdit(check)
            var expected = before
            expected.shop = "Fictional Corner"
            #expect(try await phone.receipt(before.id) == expected)
            #expect(expected.homeAmount(in: .euro) == 13.35 && expected.homeAmount(in: T.pounds) == nil)
        }
    }

    // MARK: words

    @Test func theWordsOfEachHome() {
        func words(_ code: String, _ language: AppLanguage) -> [String] {
            [HomeWords.amount(in: code, language: language), HomeWords.typeCost(in: code, language: language)]
        }
        #expect(words("EUR", .english) == ["Amount in euros", "Type what it cost in euros."])
        #expect(words("EUR", .german) == ["Betrag in Euro", "Tipp ein, was es in Euro gekostet hat."])
        #expect(words("GBP", .english) == ["Amount in GBP", "Type what it cost in GBP."])
        #expect(words("GBP", .german) == ["Betrag in GBP", "Tipp ein, was es in GBP gekostet hat."])
        #expect(words(" jpy ", .english) == ["Amount in JPY", "Type what it cost in JPY."])
        #expect(words("JPY", .german) == ["Betrag in JPY", "Tipp ein, was es in JPY gekostet hat."])
        #expect(HomeWords.noDecimals(in: "JPY", language: .english) == "JPY has no decimals.")
        #expect(HomeWords.noDecimals(in: "JPY", language: .german) == "JPY hat keine Nachkommastellen.")
    }

    /// In euros with the word, in another home currency alone, in a former one with its code.
    @Test func aReceiptsPageSaysWhatItCost() {
        func line(_ receipt: LedgerReceipt, _ home: HomeCurrency, _ language: AppLanguage = .english) -> String? {
            ReceiptPageWording.homeAmount(receipt, home: home, language: language)
        }
        let pounds = stored("12.50", "CHF", cost: "11.20", in: "GBP"), euros = stored("12.50", "CHF", cost: "13.35")
        #expect(line(euros, .euro) == "€13.35 in euros" && line(euros, .euro, .german) == "13,35\(Self.gap)€ in Euro")
        #expect(line(pounds, T.pounds) == "£11.20" && line(pounds, T.pounds, .german) == "11,20\(Self.gap)£")
        #expect(line(pounds, .euro) == "GBP\(Self.gap)11.20" && line(pounds, .euro, .german) == "11,20\(Self.gap)GBP")
        #expect(line(euros, T.pounds) == "EUR\(Self.gap)13.35")
        #expect(line(euros, Self.francs) == "EUR\(Self.gap)13.35", "its own currency is the home now; the cost is still kept")
        #expect(line(stored("1200.00", "JPY", cost: "1210.00", in: "ISK"), T.pounds) == "ISK\(Self.gap)1,210")
        // No line without a cost, on a card receipt, or for one that is the total itself.
        #expect(line(stored("12.50", "CHF"), .euro) == nil && line(stored("12.50", "CHF", cost: "13.35", method: .card), T.pounds) == nil)
        #expect(line(stored("13.35", "EUR", cost: "13.35"), .euro) == nil && line(stored("13.35", "EUR", cost: "13.35"), T.pounds) == nil)
    }

    @Test func aDifferenceIsWrittenInTheReceiptsCurrency() {
        let more = ReceiptCandidate(id: "bank", why: .amountDiffers, days: 1, difference: 20)
        func line(_ currency: String?, _ home: HomeCurrency, _ language: AppLanguage = .english) -> String? {
            ReceiptWording.difference(more, sameAmount: 0, receiptCurrency: currency, home: home, language: language)
        }
        #expect(line("EUR", .euro) == "€20.00 more: cash back or a tip?" && line(nil, .euro) == line("EUR", .euro))
        #expect(line("CHF", .euro) == "CHF\(Self.gap)20.00 more: cash back or a tip?")
        #expect(line("CHF", .euro, .german)?.hasPrefix("20,00\(Self.gap)CHF mehr") == true)
        #expect(line("EUR", .euro, .german)?.hasPrefix("20,00\(Self.gap)€ mehr") == true)
        #expect(line("GBP", T.pounds) == "£20.00 more: cash back or a tip?")
        #expect(line("EUR", T.pounds) == "EUR\(Self.gap)20.00 more: cash back or a tip?")
        #expect(line("JPY", Self.yen) == "¥20 more: cash back or a tip?")
    }

    /// The question after saving and "Join with a payment…" take the line from the same place.
    @Test func anOfferedPaymentIsComparedInTheReceiptsCurrency() throws {
        let payment = LedgerPayment(id: "bank", account: "fictional", source: "bank", externalId: "bank", bookingDate: "2025-10-21",
                                    amount: "-43.00", currency: "USD", text: "Fictional Kiosk", categorySource: .none,
                                    extraCategories: [], sequence: 0)
        func line(_ receipt: LedgerReceipt, _ why: ReceiptCandidate.Why, _ difference: Double?) -> String? {
            let option = ReceiptOption(payment: payment, candidate: .init(id: payment.id, why: why, days: 1, difference: difference))
            return ReceiptQuestion(receipt: receipt, options: [option, option]).difference(option, home: T.pounds, language: .english)
        }
        let dollars = stored("40.00", "USD", method: .card), pounds = stored("40.00", "GBP", method: .card)
        #expect(line(dollars, .amountDiffers, 3) == "USD\(Self.gap)3.00 more: cash back or a tip?")
        #expect(line(dollars, .amountDiffers, -0.5) == "USD\(Self.gap)0.50 less than the receipt")
        #expect(line(pounds, .amountDiffers, 3) == "£3.00 more: cash back or a tip?")
        #expect(line(dollars, .severalSame, 0) == "One of 2 payments with this amount")
    }

    // MARK: a shop's category

    @Test func aShopLearnedFromAPoundPaymentIsProposedForItsReceipt() async throws {
        try await T.open {
            let phone = try await PhoneTest.backend(chosen: ["groceries", "eating-out"])
            _ = try await phone.ledger.add(T.file([T.row("1", name: "Fictional Cafe")]), account: T.account, fileName: "fictional.csv", home: T.pounds)
            try await phone.refresh()
            let payment = try #require(try await phone.ledger.payments().first)
            let switched = try await phone.switchCategory(id: payment.id, to: "Eating out")
            try await switched.followUp?.apply(.all)
            #expect(try await phone.learnedCategory(forShop: "Fictional Cafe") == "eating-out")
            let slip = ReceiptReading(shop: "Fictional Cafe", date: "2025-10-26", total: 4, currency: "GBP", method: .cash, from: "text",
                                      rows: [], sure: .init(shop: true, date: true, total: true, method: true), currencySource: .stated)
            let check = ReceiptCheckModel(reading: slip, phone: phone, home: T.pounds, language: .english)
            await check.load()
            #expect(check.category == "eating-out" && check.presetSource == .learned)
        }
    }
}
