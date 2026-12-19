import Foundation
import Testing
@testable import Aresium

/// A payment whose payee is a payment service (PayPal, Klarna, SumUp, …) shows the shop its bank text names where the
/// engine keys it by that shop (a German PayPal purchase), else the service's short name; the payment's page keeps the
/// bank's payee and text.
@MainActor
struct PaymentServiceNameTests {
    static let paypal = "PayPal Europe S.a.r.l. et Cie S.C.A"

    @Test func aServicesTextNamesItsShopCleaned() {
        let examples = [
            ("Ihr Einkauf bei Fiktiv Spielwaren", "Fiktiv Spielwaren"),
            ("PP.4711.PP . Fiktiv Spielwaren, Ihr Einkauf bei Fiktiv Spielwaren", "Fiktiv Spielwaren"),
            ("Your purchase at Fictional Books", "Fictional Books"),
            ("YOUR PURCHASE AT FICTIONAL BOOKS LTD", "Fictional Books"),
            ("IHR EINKAUF BEI FIKTIV KAFFEEROESTEREI GMBH", "Fiktiv Kaffeeroesterei"),
            ("Ihr Einkauf bei Fictional Shop, UAB", "Fictional Shop"),
            ("Ihr Einkauf bei Baeckerei bei der Kirche", "Baeckerei bei der Kirche"),
            ("Ihr Einkauf bei Lena Beispiel", "Lena Beispiel"),
            ("Ihr Einkauf bei Fiktiv Mode. Vielen Dank", "Fiktiv Mode"),
            ("Ihr Einkauf bei Fiktiv Mode\nEREF: 12345678", "Fiktiv Mode"),
            ("PAYPAL *FIKTIVSHOP 4029357733", "Fiktivshop"),
        ]
        for (text, shop) in examples {
            #expect(MerchantNameRule.paidThrough(payee: Self.paypal, text: text) == shop, "\(text)")
        }
    }

    @Test func aServicesTextWithoutAShopGivesTheServicesName() {
        for text in ["PP.4712.PP . Guthaben", "Ihr Einkauf bei ", "Ihr Einkauf bei", "Ihr Einkauf bei ...", "", "   "] {
            #expect(MerchantNameRule.paidThrough(payee: Self.paypal, text: text) == "PayPal", "\(text)")
        }
        #expect(MerchantNameRule.paidThrough(payee: Self.paypal, text: nil) == "PayPal")
        #expect(MerchantNameRule.paidThrough(payee: "SumUp Payments Limited", text: "Kartenzahlung") == "SumUp")
    }

    @Test func onlyAPayeeThatIsAServiceItselfIsOne() {
        let services = [(Self.paypal, "PayPal"), ("PayPal (Europe) S.a r.l. et Cie, S.C.A.", "PayPal"), ("PAYPAL", "PayPal"),
                        ("Klarna Bank AB (publ)", "Klarna"), ("SumUp Payments Limited", "SumUp"),
                        ("Stripe Payments Europe Ltd", "Stripe"), ("Adyen N.V.", "Adyen")]
        for (payee, name) in services { #expect(MerchantNameRule.service(payee) == name, "\(payee)") }
        for payee in ["Mollie Beispiel", "PAYPAL *KORNBLICKSHOP 4029357733", "Fiktivpay Europe GmbH", "Fiktiv Laden", "", "   "] {
            #expect(MerchantNameRule.service(payee) == nil, "\(payee)")
            #expect(MerchantNameRule.paidThrough(payee: payee, text: "Ihr Einkauf bei Fiktiv Mode") == nil, "\(payee)")
        }
    }

    @Test func theBankSideNameShowsAShopOnlyWhereTheEngineKeysByIt() {
        let klarna = "Klarna Bank AB (publ)"
        let cases: [(payee: String, text: String?, merchant: String, line: String?, shown: String)] = [
            (Self.paypal, "Ihr Einkauf bei Fiktiv Spielwaren", "fiktiv spielwaren", nil, "Fiktiv Spielwaren"),
            (Self.paypal, "Ihr Einkauf bei Fiktiv Spielwaren", "fiktiv spielwaren", "FIKTIV SPIELWAREN GMBH",
             "FIKTIV SPIELWAREN GMBH"),
            (Self.paypal, "Your purchase at Fictional Books", "", nil, "PayPal"),
            (Self.paypal, "PP.4712.PP . Guthaben", "", nil, "PayPal"),
            (klarna, "Ihr Einkauf bei Fiktiv Mode", "klarna bank ab (publ)", klarna, "Klarna"),
            (klarna, "Ihr Einkauf bei Fiktiv Mode", "klarna bank ab publ", nil, "Klarna"),
            ("SumUp Payments Limited", "Ihr Einkauf bei Fiktiv Cafe", "sumup payments limited", nil, "SumUp"),
            ("Fiktiv Laden GmbH", "Einkauf", "fiktiv laden", "FIKTIV LADEN", "FIKTIV LADEN"),
            ("Fiktiv Laden GmbH", "Einkauf", "", "FIKTIV LADEN", "Fiktiv Laden GmbH"),
            ("Fiktiv Laden GmbH", "Einkauf", "fiktiv laden", klarna, "Klarna"),
        ]
        for item in cases {
            #expect(PaymentNames.bankSideName(payee: item.payee, text: item.text, merchant: item.merchant,
                                              shopLine: item.line) == item.shown, "\(item)")
        }
    }

    @Test func paymentsThroughAServiceShowTheShopOnlyWhereTheEngineKeysByIt() async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        _ = try await phone.importFiles([PhoneTest.vrBank([
            ("01.10.2025", Self.paypal, "PP.1001.PP . Fiktiv Spielwaren, Ihr Einkauf bei Fiktiv Spielwaren", -2_499),
            ("02.10.2025", Self.paypal, "Ihr Einkauf bei Fiktiv Spielwaren", -1_250),
            ("03.10.2025", Self.paypal, "PP.1002.PP . Guthaben", -2_000),
            ("04.10.2025", "Klarna Bank AB (publ)", "Ihr Einkauf bei Fiktiv Mode", -5_990),
            ("05.10.2025", "Klarna Bank AB (publ)", "Ihr Einkauf bei Fiktiv Hutladen", -3_990),
            ("06.10.2025", "Fiktivpay Europe GmbH", "Ihr Einkauf bei Fiktiv Mode", -1_000),
        ])])
        let dashboard = try await phone.dashboard()
        let rows = Dictionary(uniqueKeysWithValues: dashboard.transactions.map { (Int((-$0.amount * 100).rounded()), $0) })
        let toys = try #require(rows[2_499]), toysAgain = try #require(rows[1_250]), plain = try #require(rows[2_000])
        let fashion = try #require(rows[5_990]), hats = try #require(rows[3_990]), unknown = try #require(rows[1_000])
        #expect(toys.place == "Fiktiv Spielwaren" && toys.bankName == Self.paypal && toys.isOwnName == false)
        #expect(MerchantNameRule.shown(toys.place, of: toys) == "Fiktiv Spielwaren")
        #expect(toysAgain.place == "Fiktiv Spielwaren" && toysAgain.nameKey == toys.nameKey)
        #expect(plain.place == "PayPal" && plain.bankName == Self.paypal && plain.nameKey != toys.nameKey)
        #expect(fashion.place == "Klarna" && hats.place == "Klarna" && fashion.bankName == "Klarna Bank AB (publ)")
        #expect(fashion.nameKey == hats.nameKey, "a purchase through Klarna adds up under the engine's key, Klarna's")
        #expect(unknown.place == "Fiktivpay Europe GmbH" && unknown.bankName == nil)
        let group = try #require(toys.nameKey.flatMap { dashboard.nameGroups?[$0] })
        #expect(group.rows.count == 2)
        #expect(group.names?.contains("Fiktiv Spielwaren") == true && group.names?.contains(Self.paypal) == true)

        let detail = try await phone.transactionDetail(id: toys.id)
        #expect(detail.place == "Fiktiv Spielwaren" && detail.bankName == Self.paypal)
        #expect(detail.description.contains("Ihr Einkauf bei Fiktiv Spielwaren"), "the page keeps the bank's text")
        #expect(try await phone.renameInfo(id: plain.id).bankDisplayName == "PayPal")
        #expect(try await phone.renameInfo(id: fashion.id).bankDisplayName == "Klarna")
        let fashionPage = try await phone.transactionDetail(id: fashion.id)
        #expect(fashionPage.place == "Klarna" && fashionPage.nameKey == fashion.nameKey)
        #expect(fashionPage.description.contains("Ihr Einkauf bei Fiktiv Mode"), "the page keeps the bank's text")

        phone.setOwnNames(true)
        _ = try await phone.rename(id: plain.id, name: "Fiktiv Taschengeld", scope: .payment)
        let renamed = try #require(try await phone.dashboard().transactions.first { $0.id == plain.id })
        #expect(renamed.place == "Fiktiv Taschengeld" && renamed.isOwnName == true)
        #expect(MerchantNameRule.shown(renamed.place, of: renamed) == "Fiktiv Taschengeld")
    }

    // MARK: One identity: the engine's

    static let klarna = "Klarna Bank AB (publ)"

    static func rows(_ phone: PhoneBackend) async throws -> [Int: Transaction] {
        Dictionary(uniqueKeysWithValues: try await phone.dashboard().transactions.map { (Int((-$0.amount * 100).rounded()), $0) })
    }

    /// The keys rows and pages group under are the engine's shop identities, as before payments through a service
    /// showed their shop, so Add up choices, name rules, learned categories and fixed-cost marks saved then still apply.
    @Test func namesKeepTheirKeys() async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        _ = try await phone.importFiles([PhoneTest.vrBank([
            ("01.10.2025", Self.paypal, "PP.1001.PP . Fiktiv Spielwaren, Ihr Einkauf bei Fiktiv Spielwaren", -2_499),
            ("02.10.2025", Self.paypal, "Ihr Einkauf bei Fiktiv Spielwaren", -1_250),
            ("03.10.2025", Self.paypal, "PP.1002.PP . Guthaben", -2_000),
            ("04.10.2025", Self.paypal, "Your purchase at Fictional Books", -1_799),
            ("05.10.2025", Self.klarna, "Ihr Einkauf bei Fiktiv Mode", -5_990),
            ("06.10.2025", Self.klarna, "Ihr Einkauf bei Fiktiv Hutladen", -3_990),
            ("07.10.2025", "SumUp Payments Limited", "Ihr Einkauf bei Fiktiv Cafe", -450),
            ("08.10.2025", Self.paypal, "Your purchase at Fictional Records", -650),
        ])])
        let rows = try await Self.rows(phone)
        let expected: [Int: (place: String, key: String)] = [
            2_499: ("Fiktiv Spielwaren", "merchant:fiktiv spielwaren"),
            1_250: ("Fiktiv Spielwaren", "merchant:fiktiv spielwaren"),
            2_000: ("PayPal", "bank:PayPal Europe S.a.r.l. et Cie S.C.A"),
            1_799: ("PayPal", "bank:PayPal Europe S.a.r.l. et Cie S.C.A"),
            650: ("PayPal", "bank:PayPal Europe S.a.r.l. et Cie S.C.A"),
            5_990: ("Klarna", "merchant:klarna bank ab publ"),
            3_990: ("Klarna", "merchant:klarna bank ab publ"),
            450: ("SumUp", "merchant:sumup payments"),
        ]
        for (cents, want) in expected {
            let row = try #require(rows[cents])
            #expect(row.place == want.place && row.nameKey == want.key, "\(cents): \(row.place) \(row.nameKey ?? "nil")")
            #expect(try await phone.transactionDetail(id: row.id).nameKey == want.key, "the page groups as its row")
        }

        // Add up choices saved under those keys, as the app's defaults keep them, still add the same payments up.
        for row in rows.values { try await phone.ledger.setCategory(row.id, category: "groceries", source: .manual) }
        let saved = #"{"everywhere":false,"categories":{},"names":{"merchant:fiktiv spielwaren":true},"#
            + #""pairs":{"id:groceries":{"merchant:klarna bank ab publ":true,"bank:PayPal Europe S.a.r.l. et Cie S.C.A":true}}}"#
        let choices = try JSONDecoder().decode(SumChoices.self, from: Data(saved.utf8))
        let store = DashboardStore(phone: phone, sums: PaymentSums(choices: choices))
        await store.reload()
        #expect(store.sumCategoryKey("Groceries") == "id:groceries")
        let list = store.paymentList(category: "Groceries", month: "2025-10", side: .expenses)
        let sums = list.entries.compactMap { entry -> SummedPayments? in
            if case let .summed(sum) = entry { return sum }
            return nil
        }
        #expect(Set(sums.map(\.key)) == ["merchant:fiktiv spielwaren", "merchant:klarna bank ab publ",
                                         "bank:PayPal Europe S.a.r.l. et Cie S.C.A"])
        let counts = Dictionary(uniqueKeysWithValues: sums.map { ($0.key, $0.count) })
        #expect(counts["merchant:fiktiv spielwaren"] == 2 && counts["merchant:klarna bank ab publ"] == 2)
        #expect((counts["bank:PayPal Europe S.a.r.l. et Cie S.C.A"] ?? 0) >= 2)
    }

    /// Over the samples: a row whose payee is a payment service shows a shop only where the engine keys it by a shop
    /// that is no service; every other such row shows the service's short name.
    @Test func samplesShowAShopOnlyWhereTheEngineKeysByIt() async throws {
        func check(_ dashboard: Dashboard) -> (shops: Int, services: Int) {
            var shops = 0, services = 0
            for row in dashboard.transactions where row.coveredBy == nil && row.receiptId == nil && row.isOwnName != true {
                let payee = row.bankName ?? row.place
                guard let service = MerchantNameRule.service(payee) else { continue }
                if row.place == service { services += 1; continue }
                shops += 1
                let key = row.nameKey ?? ""
                let shop = key.hasPrefix("merchant:") ? String(key.dropFirst("merchant:".count)) : ""
                #expect(!shop.isEmpty && MerchantNameRule.service(shop) == nil, "\(row.place) from \(payee) under \(key)")
            }
            return (shops, services)
        }
        let sample = try await PhoneSample.backend(empty: false, storage: PhoneTest.storage()).backend
        let phoneRows = check(try await sample.dashboard())
        #expect(phoneRows.shops > 0, "the sample's PayPal purchase shows its shop")

        let odd = try await PhoneCountingTests.backend(chosen: ["groceries"])
        let now = try #require(Calendar(identifier: .gregorian).date(from: DateComponents(year: 2025, month: 10, day: 15, hour: 12)))
        _ = try await odd.importFiles([ImportFile(name: "odd.csv", data: Data(PhoneSample.oddLines(now: now).utf8))])
        let oddDashboard = try await odd.dashboard()
        let oddRows = check(oddDashboard)
        #expect(oddRows.shops >= 2 && oddRows.services >= 4)
        let klarna = oddDashboard.transactions.filter { $0.bankName == Self.klarna }
        #expect(!klarna.isEmpty && klarna.allSatisfy { $0.place == "Klarna" })
    }

    /// Two shops paid through German PayPal: renaming and recategorising all from one touches that shop alone, payments
    /// imported later follow both, and a backup restored keeps them per shop, also after the rules are rebuilt.
    @Test func twoShopsThroughPayPalKeepTheirChoicesApart() async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries", "hobbies"])
        _ = try await phone.importFiles([PhoneTest.vrBank([
            ("01.10.2025", Self.paypal, "Ihr Einkauf bei Fiktiv Spielwaren", -2_499),
            ("02.10.2025", Self.paypal, "Ihr Einkauf bei Fiktiv Spielwaren", -1_250),
            ("03.10.2025", Self.paypal, "Ihr Einkauf bei Fiktiv Buecherstube", -1_799),
            ("04.10.2025", Self.paypal, "Ihr Einkauf bei Fiktiv Buecherstube", -899),
            ("05.10.2025", Self.paypal, "PP.1002.PP . Guthaben", -2_000),
        ])])
        phone.setOwnNames(true)
        var rows = try await Self.rows(phone)
        let toys = try #require(rows[2_499]), books = try #require(rows[1_799]), plain = try #require(rows[2_000])

        let info = try await phone.renameInfo(id: toys.id)
        #expect(info.otherPaymentCount == 1 && info.shownBankName == "Fiktiv Spielwaren")
        guard case let .ask(question) = RenamePlan(info: info).outcome(.name("Fiktiv Spiele")) else {
            Issue.record("All from the shop is not asked")
            return
        }
        #expect(question.bankName == "Fiktiv Spielwaren" && question.allCount == 2, "the question names the row's shop")
        for step in question.all { _ = try await phone.rename(id: toys.id, name: step.name, scope: step.scope) }

        let switched = try await phone.switchCategory(id: books.id, to: "Hobbies")
        let followUp = try #require(switched.followUp)
        #expect(followUp.shop == "Fiktiv Buecherstube" && followUp.count == 1)
        #expect(followUp.wording.question() == "Also the other payments from Fiktiv Buecherstube?")
        try await followUp.apply(.all)

        func expectPerShop(_ phone: PhoneBackend, _ label: String) async throws {
            let rows = try await phone.dashboard().transactions.filter { $0.bankName == Self.paypal || $0.place == Self.paypal }
            for row in rows {
                let text = try #require(try await phone.ledger.countedPayment(row.id)).text
                if text.contains("Spielwaren") {
                    #expect(row.place == "Fiktiv Spiele" && row.categoryName != "Hobbies", "\(label): \(text)")
                } else if text.contains("Buecherstube") {
                    #expect(row.place == "Fiktiv Buecherstube" && row.categoryName == "Hobbies", "\(label): \(text)")
                } else {
                    #expect(row.place == "PayPal" && row.categoryName != "Hobbies", "\(label): \(text)")
                }
            }
        }
        try await expectPerShop(phone, "after All")
        rows = try await Self.rows(phone)
        #expect(rows[1_250]?.place == "Fiktiv Spiele" && rows[899]?.categoryName == "Hobbies")
        #expect(rows[2_000]?.place == "PayPal" && rows[2_000]?.nameKey == plain.nameKey)

        _ = try await phone.importFiles([PhoneTest.vrBank([
            ("20.10.2025", Self.paypal, "Ihr Einkauf bei Fiktiv Spielwaren", -3_333),
            ("21.10.2025", Self.paypal, "Ihr Einkauf bei Fiktiv Buecherstube", -4_444),
        ])])
        rows = try await Self.rows(phone)
        #expect(rows[3_333]?.place == "Fiktiv Spiele" && rows[3_333]?.categoryName != "Hobbies", "a new payment takes its shop's name")
        #expect(rows[4_444]?.place == "Fiktiv Buecherstube" && rows[4_444]?.categoryName == "Hobbies",
                "a new payment takes its shop's category")
        try await expectPerShop(phone, "after a new import")

        let restored = try await PhoneCountingTests.backend(chosen: ["groceries", "hobbies"])
        try await restored.restore(try await phone.export().encoded())
        restored.setOwnNames(true)
        try await expectPerShop(restored, "restored")
        try await restored.ledger.rebuildMerchantRules(engine: restored.engine)
        try await restored.refresh()
        try await expectPerShop(restored, "rules rebuilt")
        #expect(try await restored.ledger.learned()["fiktiv buecherstube"] == "hobbies")
        #expect(try await restored.ledger.paymentNames().map(\.merchant) == ["fiktiv spielwaren"])
    }

    /// Every question about a shop's other payments names the shop as its rows show it, not the payment service.
    @Test func questionsNameTheShopTheRowShows() async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries", "hobbies"])
        _ = try await phone.importFiles([PhoneTest.vrBank([
            ("01.10.2025", Self.paypal, "Ihr Einkauf bei Fiktiv Spielwaren", -2_499),
            ("02.10.2025", Self.paypal, "Ihr Einkauf bei Fiktiv Spielwaren", -1_250),
            ("03.10.2025", Self.paypal, "Ihr Einkauf bei Fiktiv Spielwaren", -999),
            ("05.10.2025", Self.klarna, "Ihr Einkauf bei Fiktiv Mode", -5_990),
            ("06.10.2025", Self.klarna, "Ihr Einkauf bei Fiktiv Hutladen", -3_990),
        ])])
        phone.setOwnNames(true)
        let rows = try await Self.rows(phone)
        let toys = try #require(rows[2_499]), toysAgain = try #require(rows[1_250]), mode = try #require(rows[5_990])

        // Rename: "Also the other payments from …?" and "“…” is your name for every payment from …".
        guard case let .ask(klarnaQuestion) = RenamePlan(info: try await phone.renameInfo(id: mode.id)).outcome(.name("X"))
        else { Issue.record("All from Klarna is not asked"); return }
        #expect(klarnaQuestion.bankName == "Klarna")
        _ = try await phone.rename(id: toys.id, name: "Fiktiv Spiele", scope: .shop)
        let named = try await phone.renameInfo(id: toysAgain.id)
        guard case let .confirmBankName(bankQuestion) = RenamePlan(info: named).outcome(.bankName) else {
            Issue.record("Use the bank's name is not asked")
            return
        }
        #expect(bankQuestion.shopName == "Fiktiv Spiele" && bankQuestion.bankName == "Fiktiv Spielwaren")
        _ = try await phone.rename(id: toys.id, name: "", scope: .shop)

        // A selection's category: "Also move N other payments from …?"
        let selected = try await phone.switchCategory(ids: [toys.id, toysAgain.id], to: "Hobbies")
        let selection = try #require(selected.followUp)
        #expect(selection.shop == "Fiktiv Spielwaren")
        #expect(selection.question == "Also move 1 other payment from Fiktiv Spielwaren?")

        // Add's extras for one payment: "Also add … to the other N payments from …?"
        for id in [mode.id, try #require(rows[3_990]).id] {
            try await phone.ledger.setCategory(id, category: "groceries", source: .manual)
        }
        let added = try await phone.saveTags(id: mode.id, categories: ["Groceries", "Hobbies"], dropCurrent: false)
        let extras = try #require(added.followUp)
        #expect(extras.shop == "Klarna")
        #expect(extras.wording.question() == "Also add Hobbies to the other 1 payment from Klarna?")
    }
}

