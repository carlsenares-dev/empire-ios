import Foundation
import Testing
@testable import Aresium

/// What the person chose for a bank payment stays theirs while its purchase in PayPal's file counts, and what the app asks and
/// says about the two is true.
@MainActor
@Suite(.serialized)
struct PaypalPairChoicesTests {
    private typealias Desk = PaypalNoticeTests.Desk
    private let files = PaypalPairsTests()

    private func stored(_ id: String, in desk: Desk) async throws -> LedgerPayment { try #require(try await desk.phone.payment(id)) }

    private func purchase(_ desk: Desk) async throws -> LedgerPayment { try #require(try await files.purchases(desk).first) }

    /// One payment of 20 from the bank, which the person sorted, and then PayPal's file with its purchase.
    private func pair(in desk: Desk, category: String = "Groceries") async throws -> (bank: String, file: UUID) {
        let first = try await desk.give(files.bank([("16.09.2025", 20)]))
        let bank = try #require(first.results.first?.newIDs.first)
        _ = try await desk.store.switchCategory(ids: [bank], to: category, learnImmediately: true)
        let file = try #require(try await desk.give(files.paypal([("15.09.2025", 20)])).results.first?.attemptID)
        #expect(try files.row(bank, in: desk).paypalMark == .purchaseCounts)
        #expect(files.spending(desk) == 20)
        return (bank, file)
    }

    // MARK: unticking the bank payment's category

    nonisolated enum Purchase: CaseIterable, Sendable { case moved, leftUnsorted }

    /// The purchase took the category over, and the person decided otherwise for it.
    private func decide(_ purchase: Purchase, in desk: Desk) async throws {
        let bought = try await self.purchase(desk)
        switch purchase {
        case .moved: _ = try await desk.store.switchCategory(ids: [bought.id], to: "Hobbies")
        case .leftUnsorted:
            try await desk.phone.ledger.setCategory(bought.id, category: nil, source: .none)
            await desk.store.reloadAfterTransactionChange()
            _ = try await desk.store.leaveUnsorted(ids: [bought.id])
        }
        #expect(try await self.purchase(desk).category == (purchase == .moved ? "hobbies" : nil))
        #expect(files.spending(desk) == 20)
    }

    @Test(arguments: Purchase.allCases) func untickingAsksWhereTheBankPaymentGoes(purchase: Purchase) async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("hobbies")
        let (bank, file) = try await pair(in: desk)
        try await decide(purchase, in: desk)
        #expect(try await phone.paymentCount(in: "groceries") == 1)

        let picker = CategoryPickerModel(phone: phone) { await desk.store.reloadAfterTransactionChange() }
        await picker.load()
        #expect(picker.count(of: "groceries") == 1)
        await picker.toggle("groceries")
        #expect(picker.untick?.categoryID == "groceries" && picker.untick?.count == 1)
        #expect(picker.list?.isChosen("groceries") == true, "ticked until the answer")
        #expect(try await stored(bank, in: desk).category == "groceries")
        #expect(await picker.flush())

        try await phone.deleteImport(file, plan: phone.deletionPlan(file))
        await desk.store.reloadAfterTransactionChange()
        let kept = try await stored(bank, in: desk)
        #expect(kept.category == "groceries" && kept.categorySource.isByHand)
        #expect(files.spending(desk) == 20)
    }

    /// The answer moves the bank payment, not the purchase.
    @Test func theAnswerMovesTheBankPayment() async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("hobbies")
        try await phone.choose("household")
        let (bank, _) = try await pair(in: desk)
        try await decide(.moved, in: desk)
        let picker = CategoryPickerModel(phone: phone) { await desk.store.reloadAfterTransactionChange() }
        await picker.load()
        await picker.toggle("groceries")
        await picker.resolveUntick(moveTo: "household")
        #expect(await picker.flush())
        #expect(picker.list?.isChosen("groceries") == false)
        let moved = try await stored(bank, in: desk)
        #expect(moved.category == "household" && moved.categorySource.isByHand)
        #expect(try await self.purchase(desk).category == "hobbies" && files.spending(desk) == 20)
    }

    @Test(arguments: Purchase.allCases) func theLongPressNamesTheBankPayment(purchase: Purchase) async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("hobbies")
        let (bank, _) = try await pair(in: desk)
        try await decide(purchase, in: desk)
        let picker = CategoryPickerModel(phone: phone) {}
        await picker.load()
        await picker.askToRemove("groceries")
        #expect(picker.removal?.count == 1)
        #expect(picker.removal?.message(language: .english).contains("Its 1 payment is sorted again.") == true)
        #expect(try await stored(bank, in: desk).category == "groceries")
    }

    /// The person's own category asks where its payments go, too, and not only whether to delete it.
    @Test(arguments: Purchase.allCases) func anOwnCategoryAsksWhereTheBankPaymentGoes(purchase: Purchase) async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("hobbies")
        let own = try await phone.addCustom(named: "Basar", side: .spend)
        await desk.store.reloadIfCategoriesChanged()
        let (bank, _) = try await pair(in: desk, category: "Basar")
        try await decide(purchase, in: desk)
        let picker = CategoryPickerModel(phone: phone) {}
        await picker.load()
        await picker.toggle(own)
        #expect(picker.untick?.categoryID == own && picker.untick?.count == 1 && picker.untick?.isCustom == true)
        #expect(picker.removal == nil)
        #expect(try await stored(bank, in: desk).category == own)
        picker.cancelUntick()
        await picker.askToRemove(own)
        #expect(picker.removal?.count == 1)
        #expect(picker.removal?.message(language: .english).contains("Its 1 payment is sorted again.") == true)
    }

    /// Both in one category are one payment.
    @Test func aPairInOneCategoryIsOnePayment() async throws {
        let desk = try await Desk(), phone = desk.phone
        _ = try await pair(in: desk)
        #expect(try await purchase(desk).category == "groceries")
        #expect(try await phone.paymentCount(in: "groceries") == 1)
        let picker = CategoryPickerModel(phone: phone) {}
        await picker.load()
        #expect(picker.count(of: "groceries") == 1)
        await picker.toggle("groceries")
        #expect(picker.untick?.count == 1)
    }

    /// "Also in it": the same for an extra category that the purchase took over with the other one.
    @Test func aPairWithTheSameExtraCategoryIsOnePayment() async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("hobbies")
        let first = try await desk.give(files.bank([("16.09.2025", 20)]))
        let bank = try #require(first.results.first?.newIDs.first)
        try await phone.ledger.setCategory(bank, category: "groceries", extras: ["hobbies"], source: .single)
        try await desk.give(files.paypal([("15.09.2025", 20)]))
        let bought = try await purchase(desk)
        #expect(bought.extraCategories == ["hobbies"])
        #expect(try await phone.extraPaymentCount(in: "hobbies") == 1)
        try await phone.ledger.setCategory(bought.id, category: "groceries", extras: [], source: .single)
        await desk.store.reloadAfterTransactionChange()
        #expect(try await phone.extraPaymentCount(in: "hobbies") == 1, "the bank payment's own")
    }

    // MARK: money from PayPal that may count twice

    nonisolated enum Credit: CaseIterable, Sendable {
        case sortedAlone, unsorted
        /// Too late for the days PayPal's file covers: it counts although nobody sorted it.
        case unsortedLater
        case taught
    }

    /// Its text can name a shop. Moved to Own transfers as the app says, it teaches nothing about the shop's purchases.
    @Test(arguments: Credit.allCases, [false, true])
    func moneyFromPaypalTeachesNothingAboutTheShop(credit: Credit, purchasesFirst: Bool) async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("selling-things")
        let day = credit == .unsortedLater ? "22.09.2025" : "17.09.2025"
        let first = try await desk.give(PhoneTest.vrBank([(day, "PAYPAL *FICTIONALSHOP", "PAYPAL *FICTIONALSHOP", 2_500)]))
        let id = try #require(first.results.first?.newIDs.first)
        switch credit {
        case .sortedAlone: try await phone.ledger.setCategory(id, category: "selling-things", source: .single)
        case .taught: _ = try await desk.store.switchCategory(ids: [id], to: "Selling things", learnImmediately: true)
        case .unsorted, .unsortedLater: break
        }
        await desk.store.reloadAfterTransactionChange()
        let rules = try await phone.ledger.learned()
        #expect(rules == (credit == .taught ? ["fictionalshop": "selling-things"] : [:]))
        let sale = try await desk.give(ImportFile(name: "sale.csv", data: Data("""
            Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Zugehöriger Transaktionscode
            16.09.2025,Fictional Buyer,Allgemeine Zahlung,EUR,"25,00","25,00",FICTIONAL-SALE,Credit,
            16.09.2025,,Von Nutzer eingeleitete Abbuchung,EUR,"-25,00","-25,00",FICTIONAL-OUT,Debit,

            """.utf8)))
        if credit != .unsorted { #expect(sale.paypalNotices == [PaypalNotice(kind: .mayCountTwice, ids: [id])]) }

        let october = PhoneTest.vrBank([("05.10.2025", "Fictionalshop", "Order one", -3_000), ("12.10.2025", "Fictionalshop", "Order two", -4_000)])
        if purchasesFirst { try await desk.give(october) }
        let moved = try await desk.store.switchCategory(ids: [id], to: "Own transfers")
        #expect(moved.followUp == nil && moved.changed.bankPayments == 1)
        #expect(try await phone.ledger.learned() == rules)
        let credited = try await stored(id, in: desk)
        #expect(credited.category == CategoryCatalog.ownTransfers && credited.categorySource == .single)
        if !purchasesFirst { try await desk.give(october) }
        _ = try await phone.sort()
        await desk.store.reloadAfterTransactionChange()
        #expect(desk.store.dashboard?.byMonth["2025-10"]?.expense == 70)
        #expect(desk.store.dashboard?.byMonth["2025-09"]?.income == 25, "the sale at PayPal")
    }

    nonisolated enum SaleFile: CaseIterable, Sendable { case none, leftOut }

    /// The same without the sale's file: never imported, or left out just then. It can come in later, with the shop's purchases.
    @Test(arguments: SaleFile.allCases) func moneyFromPaypalTeachesNothingWithoutItsFile(_ file: SaleFile) async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("selling-things")
        let first = try await desk.give(PhoneTest.vrBank([("17.09.2025", "PAYPAL *FICTIONALSHOP", "PAYPAL *FICTIONALSHOP", 2_500)]))
        let id = try #require(first.results.first?.newIDs.first)
        try await phone.ledger.setCategory(id, category: "selling-things", source: .single)
        await desk.store.reloadAfterTransactionChange()
        let sale = ImportFile(name: "sale.csv", data: Data("""
            Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Zugehöriger Transaktionscode
            16.09.2025,Fictional Buyer,Allgemeine Zahlung,EUR,"25,00","25,00",FICTIONAL-SALE,Credit,
            16.09.2025,,Von Nutzer eingeleitete Abbuchung,EUR,"-25,00","-25,00",FICTIONAL-OUT,Debit,

            """.utf8))
        var left: UUID?
        if file == .leftOut {
            let given = try #require(try await desk.give(sale).results.first?.attemptID)
            try await phone.setImportLeftOut(given, to: true)
            await desk.store.reloadAfterTransactionChange()
            left = given
        }
        let moved = try await desk.store.switchCategory(ids: [id], to: "Own transfers")
        #expect(moved.followUp == nil && moved.changed.bankPayments == 1)
        #expect(try await phone.ledger.learned().isEmpty)
        if let left { try await phone.setImportLeftOut(left, to: false) } else { try await desk.give(sale) }
        try await desk.give(PhoneTest.vrBank([("05.10.2025", "Fictionalshop", "Order one", -3_000), ("12.10.2025", "Fictionalshop", "Order two", -4_000)]))
        _ = try await phone.sort()
        await desk.store.reloadAfterTransactionChange()
        #expect(desk.store.dashboard?.byMonth["2025-10"]?.expense == 70)
        #expect(desk.store.dashboard?.byMonth["2025-09"]?.income == 25, "the sale at PayPal")
    }

    // MARK: count once

    nonisolated enum Between: CaseIterable, Sendable { case nothing, repayment, cash, fileOff }

    /// After "Count this one too" something else can keep the two from being a pair. Then "Count once" changes no total.
    @Test(arguments: Between.allCases) func afterCountOnceTheLineSaysWhatIsTrue(between: Between) async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("cash")
        let (bank, file) = try await pair(in: desk)
        _ = try #require(try await desk.store.countToo(bank))
        #expect(files.spending(desk) == 40)
        var friend: String?
        switch between {
        case .nothing: break
        case .repayment:
            let given = try await desk.give(PhoneTest.vrBank([("18.09.2025", "Fictional Friend", "Share", 500)]))
            friend = try #require(given.results.first?.newIDs.first)
            _ = try await desk.store.setPayback(from: #require(friend), to: bank, amount: 5)
        case .cash: _ = try await desk.store.switchCategory(ids: [bank], to: "Cash withdrawals")
        case .fileOff:
            try await phone.setImportLeftOut(file, to: true)
            await desk.store.reloadAfterTransactionChange()
        }
        let before = [.nothing: 40.0, .repayment: 35, .cash: 40, .fileOff: 20][between]
        #expect(files.spending(desk) == before)

        let once = try #require(try await desk.store.countOnce(bank))
        #expect(files.spending(desk) == (between == .nothing ? 20 : before))
        #expect(once.message == (between == .nothing ? "This payment counts once" : "This payment still counts"))
        #expect(BatchWording.result(once.action, count: 1, category: nil, skipped: BatchCounts(), language: .german)
                == (between == .nothing ? "Diese Buchung zählt nur einmal" : "Diese Buchung zählt weiter mit"))
        #expect(try await once.undo.perform() == .undone)
        #expect(files.spending(desk) == before)
        #expect(try await stored(bank, in: desk).categorySource == .apart)

        // The same from its page. Without the link the purchase counts instead.
        let page = desk.store.transactionDetailStore(for: try files.row(bank, in: desk))
        await page.load()
        await page.countOnce()
        #expect(page.paybacks.undo?.message == once.message && page.paybacks.undo?.undo != nil)
        if let friend {
            _ = try await desk.store.removePayback(from: friend, to: bank)
            #expect(files.spending(desk) == 20)
        }
    }

    // MARK: a purchase paid in parts

    /// What deleting PayPal's import loses: only a category that none of the purchase's payments has.
    @Test func aCategoryIsKeptByAnyOfThePurchasesPayments() async throws {
        let desk = try await Desk(), phone = desk.phone
        for id in ["hobbies", "household"] { try await phone.choose(id) }
        // Each purchase of 50 and more is paid in two parts, one sorted into Groceries and one into Hobbies.
        let parts = (0..<10).map { (day: String(format: "%02d.09.2025", 2 * $0 + 1), first: 20 + $0, second: 30 + $0) }
        let first = try await desk.give(files.bank(parts.flatMap { [($0.day, $0.first), ($0.day, $0.second)] }))
        let ids = try #require(first.results.first?.newIDs)
        try #require(ids.count == 20)
        for (index, id) in ids.enumerated() {
            try await phone.ledger.setCategory(id, category: index.isMultiple(of: 2) ? "groceries" : "hobbies", source: .single)
        }
        let file = try #require(try await desk.give(PaypalNoticeTests().paypal(parts.flatMap {
            [($0.day, -$0.first - $0.second), ($0.day, $0.first), ($0.day, $0.second)]
        }, shop: "Fiktivladen")).results.first?.attemptID)
        for id in ids { #expect(try files.row(id, in: desk).paypalMark == .purchaseCounts) }
        let bought = try await files.purchases(desk)
        #expect(bought.count == 10 && bought.allSatisfy { $0.category == nil }, "the two don't agree")
        for (index, one) in bought.enumerated() {
            try await phone.ledger.setCategory(one.id, category: index.isMultiple(of: 2) ? "groceries" : "hobbies", source: .single)
        }
        await desk.store.reloadAfterTransactionChange()
        #expect(try await phone.deletionPlan(file).categories == 0)

        // Extra categories of both parts together, and one purchase in a category of its own.
        try await phone.ledger.setCategory(ids[0], category: "groceries", extras: ["cash"], source: .single)
        try await phone.ledger.setCategory(ids[1], category: "groceries", extras: ["household"], source: .single)
        try await phone.ledger.setCategory(bought[0].id, category: "groceries", extras: ["cash", "household"], source: .single)
        try await phone.ledger.setCategory(bought[1].id, category: "household", source: .single)
        await desk.store.reloadAfterTransactionChange()
        #expect(try await phone.deletionPlan(file).categories == 1)
    }

    // MARK: the category passes to the purchase at once

    nonisolated enum Joining: CaseIterable, Sendable { case saved, edited, answered, byHand }

    /// Booked after the days of PayPal's file, the payment has no category yet. The one its receipt brings is the purchase's too.
    @Test(arguments: Joining.allCases) func aReceiptsCategoryReachesThePurchase(joining: Joining) async throws {
        let desk = try await Desk(), phone = desk.phone
        let first = try await desk.give(files.bank([("20.09.2025", 40)]))
        let bank = try #require(first.results.first?.newIDs.first)
        try await desk.give(files.paypal([("15.09.2025", 40)]))
        #expect(try files.row(bank, in: desk).paypalMark == .purchaseCounts)
        #expect(try await stored(bank, in: desk).category == nil)
        #expect(try await purchase(desk).category == nil)
        func receipt(_ total: Double) -> ReceiptDraft {
            ReceiptDraft(date: "2025-09-20", shop: "Fiktivladen", total: total, currency: "EUR", method: .card, category: "groceries",
                         categorySource: .manual, rows: [], from: "text")
        }
        switch joining {
        case .saved: _ = try await phone.saveReceipt(receipt(40))
        case .edited:
            _ = try await phone.saveReceipt(receipt(11))
            #expect(try await phone.receipt(joinedTo: bank) == nil)
            let id = try #require(try await phone.receipts().first?.id)
            _ = try await phone.updateReceipt(id, with: receipt(40))
        case .answered:
            guard case let .question(question) = try await phone.saveReceipt(receipt(20)) else { Issue.record("not asked"); return }
            #expect(question.options.map(\.payment.id).contains(bank))
            #expect(try await phone.answer(question, with: bank) == .joined)
        case .byHand:
            let kept = receipt(40).receipt()
            try await phone.ledger.addReceipt(kept)
            _ = try await phone.join(receipt: kept, to: bank)
        }
        #expect(try await phone.receipt(joinedTo: bank) != nil)
        #expect(try await stored(bank, in: desk).categorySource == .receipt)
        let bought = try await purchase(desk)
        #expect(bought.category == "groceries" && bought.categorySource == .single)
        await desk.store.reloadAfterTransactionChange()
        #expect(files.spending(desk) == 40)
        #expect(desk.store.dashboard?.total.categories.first { $0.name == "Groceries" }?.total == 40)
    }

    /// Purchases in another currency make no pair. They do once the person counts in it.
    @Test func anotherHomeCurrencyPassesTheCategoryOn() async throws {
        let desk = try await Desk(), phone = desk.phone
        _ = try await phone.setHomeCurrency(.euro)
        let first = try await desk.give(ImportFile(name: "vr.csv", data: Data("""
            IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung
            ;16.09.2025;16.09.2025;PayPal Europe;Kartenzahlung;Ihr Einkauf bei Fiktivladen;20,00;USD;S;

            """.utf8)))
        let bank = try #require(first.results.first?.newIDs.first)
        try await phone.ledger.setCategory(bank, category: "groceries", source: .single)
        try await desk.give(PaypalNoticeTests().paypal([("15.09.2025", -20), ("15.09.2025", 20)], currency: "USD", shop: "Fiktivladen"))
        #expect(try await purchase(desk).category == nil && files.spending(desk) == 0)

        try await desk.store.changeHome(to: HomeTest.dollars)
        #expect(files.spending(desk) == 20)
        #expect(try files.row(bank, in: desk).paypalMark == .purchaseCounts)
        let bought = try await purchase(desk)
        #expect(bought.category == "groceries" && bought.categorySource == .single)
        #expect(desk.store.dashboard?.total.categories.first { $0.name == "Groceries" }?.total == 20)
    }

    /// Two payments fit one purchase, so nobody knows whose category it has. A file that is left out for a while, or deleted,
    /// doesn't answer that.
    @Test(arguments: [false, true]) func withoutOneFileTheDoubtStays(deleting: Bool) async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("hobbies")
        let first = try await desk.give(files.bank([("16.09.2025", 20)])), second = try await desk.give(files.bank([("17.09.2025", 20)]))
        try await phone.ledger.setCategory(#require(first.results.first?.newIDs.first), category: "groceries", source: .single)
        try await phone.ledger.setCategory(#require(second.results.first?.newIDs.first), category: "hobbies", source: .single)
        try await desk.give(files.paypal([("15.09.2025", 20)]))
        #expect(try await purchase(desk).category == nil && files.spending(desk) == 40)

        let file = try #require(second.results.first?.attemptID)
        if deleting { try await phone.deleteImport(file, plan: phone.deletionPlan(file)) }
        else { try await phone.setImportLeftOut(file, to: true) }
        #expect(try await purchase(desk).category == nil)
        await desk.store.reloadAfterTransactionChange()
        #expect(files.spending(desk) == 20)
        guard !deleting else { return }
        try await phone.setImportLeftOut(file, to: false)
        await desk.store.reloadAfterTransactionChange()
        #expect(try await purchase(desk).category == nil && files.spending(desk) == 40)
    }

    // MARK: amounts, and stores without PayPal

    /// A store from an earlier version can hold a third decimal. The engine pairs whole cents, and so does the look at whether
    /// there is anything to pass on.
    @Test func aThirdDecimalPassesTheCategoryOnToo() async throws {
        let desk = try await Desk(), phone = desk.phone
        _ = try await phone.ledger.add(HomeTest.file([HomeTest.row("odd", "EUR", name: "PayPal Europe", day: "2025-09-16", amount: "-20.001")]),
                                       account: HomeTest.account, fileName: "old.csv")
        let bank = try #require(try await phone.ledger.payments().first?.id)
        #expect(try await stored(bank, in: desk).amountValue == -20.001)
        try await phone.ledger.setCategory(bank, category: "groceries", source: .single)
        try await desk.give(files.paypal([("15.09.2025", 20)]))
        #expect(try files.row(bank, in: desk).paypalMark == .purchaseCounts)
        #expect(try await purchase(desk).category == "groceries")
    }

    /// Nor does an amount that is too large for cents, in a currency that isn't even counted, end the app: two equal pairs that
    /// can change places look at every payment.
    @Test func anAmountTooLargeForCentsStopsNothing() async throws {
        let desk = try await Desk(), phone = desk.phone
        _ = try await phone.ledger.add(HomeTest.file([HomeTest.row("huge", "CHF", amount: "-100000000000000000.00")]),
                                       account: HomeTest.account, fileName: "old.csv")
        let ids = try #require(try await desk.give(files.bank([("16.09.2025", 5), ("17.09.2025", 5)])).results.first?.newIDs)
        try #require(ids.count == 2)
        for id in ids { try await phone.ledger.setCategory(id, category: "groceries", source: .single) }
        try await desk.give(files.paypal([("15.09.2025", 5), ("16.09.2025", 5)]))
        for id in ids { #expect(try files.row(id, in: desk).paypalMark == .purchaseCounts) }
        #expect(try await files.purchases(desk).map(\.category) == ["groceries", "groceries"])
        #expect(files.spending(desk) == 10)
    }

    /// Without a file from PayPal there is nothing to pass on, and no payment is read to find that out.
    @Test func withoutPaypalNoPaymentIsRead() async throws {
        let phone = try await PhoneCountingTests.backend(), ledger = phone.ledger, catalog = try #require(phone.catalog)
        let rows = (0..<3_000).map { index in
            HomeTest.row("fictional-\(index)", "EUR", day: String(format: "2025-%02d-%02d", index % 9 + 1, index % 28 + 1), amount: "-\(index + 1).00")
        }
        _ = try await ledger.add(HomeTest.file(rows), account: HomeTest.account, fileName: "a.csv")
        let clock = ContinuousClock()
        var reading = Duration.seconds(1_000), asking = reading
        for _ in 0..<3 {
            let start = clock.now
            let read = try await ledger.countedPayments().rows.count
            let middle = clock.now
            let given = try await ledger.handOverCategories(engine: phone.engine, catalog: catalog)
            asking = min(asking, middle.duration(to: clock.now))
            reading = min(reading, start.duration(to: middle))
            #expect(read == 3_000 && given.isEmpty)
        }
        #expect(asking < reading / 5)
    }

    // MARK: out of date

    /// The long press was open while the pair ended.
    @Test(arguments: [true, false]) func countThisOneTooNeedsThePair(sorted: Bool) async throws {
        let desk = try await Desk(), phone = desk.phone
        let first = try await desk.give(files.bank([("16.09.2025", 20)]))
        let bank = try #require(first.results.first?.newIDs.first)
        if sorted { try await phone.ledger.setCategory(bank, category: "groceries", source: .single) }
        let file = try #require(try await desk.give(files.paypal([("15.09.2025", 20)])).results.first?.attemptID)
        let shown = try files.row(bank, in: desk)
        try await phone.setImportLeftOut(file, to: true)
        await desk.store.reloadAfterTransactionChange()
        let before = try await phone.ledger.batchSnapshot()

        await #expect(throws: BatchChangeError.changed) { try await desk.store.countToo(bank) }
        let menu = PaymentRowMenu()
        menu.countToo(shown, in: desk.store)
        #expect(try await line(of: menu) == "The payments changed meanwhile. Try again.")
        #expect(menu.changing == nil, "no window for a category either")
        #expect(try await phone.ledger.batchSnapshot() == before)
        try await phone.setImportLeftOut(file, to: false)
        await desk.store.reloadAfterTransactionChange()
        #expect(files.spending(desk) == 20)
    }

    /// Something was saved since the rows were shown. The refusal brings them up to date, so the next try works.
    @Test func aRefusedRowActionWorksTheNextTime() async throws {
        let desk = try await Desk(), phone = desk.phone
        let (bank, _) = try await pair(in: desk)
        let other = try #require(try await desk.give(files.bank([("20.10.2025", 7)])).results.first?.newIDs.first)
        let menu = PaymentRowMenu()
        for (action, done, spending) in [(PaymentRowMenu.countToo, "This payment counts too", 47.0),
                                         (PaymentRowMenu.countOnce, "This payment counts once", 27)] {
            let shown = try files.row(bank, in: desk)
            let extras = try await stored(other, in: desk).extraCategories.isEmpty ? ["hobbies"] : []
            try await phone.ledger.setCategory(other, category: "groceries", extras: extras, source: .single)
            action(menu)(shown, desk.store)
            #expect(try await line(of: menu) == "The payments changed meanwhile. Try again.")
            #expect(files.spending(desk) == (done.hasSuffix("too") ? 27 : 47), "nothing changed yet")
            action(menu)(shown, desk.store)
            #expect(try await line(of: menu) == done)
            #expect(files.spending(desk) == spending)
        }
    }

    /// The window for a category was open while the pair ended: it becomes the ordinary one.
    @Test func theOpenWindowGoesOnWithoutThePair() async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("hobbies")
        let first = try await desk.give(files.bank([("16.09.2025", 20)]))
        let bank = try #require(first.results.first?.newIDs.first)
        let file = try #require(try await desk.give(files.paypal([("15.09.2025", 20)])).results.first?.attemptID)
        let page = desk.store.transactionDetailStore(for: try files.row(bank, in: desk))
        await page.load()
        await page.countToo()
        #expect(page.showsRecategorisation && page.countsToo)
        page.select("Hobbies")
        try await phone.setImportLeftOut(file, to: true)
        await desk.store.reloadAfterTransactionChange()
        await page.save()
        #expect(page.saveError != nil && page.showsRecategorisation)
        await page.retrySave()
        #expect(page.showsRecategorisation && !page.countsToo && page.saveError == nil)
        page.select("Hobbies")
        await page.save()
        #expect(page.saveError == nil)
        let saved = try await stored(bank, in: desk)
        #expect(saved.category == "hobbies" && saved.categorySource != .apart)
        #expect(files.spending(desk) == 20)
    }

    /// The line a row's action shows when it is done.
    private func line(of menu: PaymentRowMenu) async throws -> String {
        for _ in 0..<3_000 where menu.undo == nil { try await Task.sleep(for: .milliseconds(10)) }
        let line = try #require(menu.undo?.message)
        menu.undo = nil
        return line
    }
}
