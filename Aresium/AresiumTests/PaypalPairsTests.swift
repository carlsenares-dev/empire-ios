import Foundation
import Testing
@testable import Aresium

/// A purchase in PayPal's file and the bank's payment for it count once: the purchase, in the category the person gave the
/// payment. A payment the person lets count beside it does so until they take that back.
@MainActor
@Suite(.serialized)
struct PaypalPairsTests {
    typealias Desk = PaypalNoticeTests.Desk

    private static let days = [("15.09.2025", "16.09.2025", 20), ("18.09.2025", "19.09.2025", 31), ("21.09.2025", "22.09.2025", 45)]

    /// PayPal's file with each purchase and the money it took from the bank for it.
    func paypal(_ purchases: [(String, Int)] = days.map { ($0.0, $0.2) }, name: String = "paypal.csv",
                        shop: String = "Fiktivladen") -> ImportFile {
        PaypalNoticeTests().paypal(purchases.flatMap { [($0.0, -$0.1), ($0.0, $0.1)] }, name: name, shop: shop)
    }

    func bank(_ debits: [(String, Int)] = days.map { ($0.1, $0.2) }, shop: String = "Fiktivladen") -> ImportFile {
        PhoneTest.vrBank(debits.map { ($0.0, "PayPal Europe", "Ihr Einkauf bei \(shop)", -100 * $0.1) })
    }

    func spending(_ desk: Desk) -> Double? { desk.store.dashboard?.total.expense }

    /// The bank's payments in the file's order, sorted into Groceries for this payment only.
    private func sorted(_ desk: Desk, _ debits: [(String, Int)] = days.map { ($0.1, $0.2) }) async throws -> [String] {
        let first = try await desk.give(bank(debits))
        let ids = try #require(first.results.first?.newIDs)
        for id in ids { try await desk.phone.ledger.setCategory(id, category: "groceries", source: .single) }
        await desk.store.reloadAfterTransactionChange()
        return ids
    }

    func purchases(_ desk: Desk) async throws -> [LedgerPayment] {
        try await desk.phone.ledger.payments().filter { $0.source == "paypal" && $0.amountValue < 0 }
            .sorted { $0.bookingDate < $1.bookingDate }
    }

    func row(_ id: String, in desk: Desk) throws -> Transaction {
        try #require(desk.store.dashboard?.transactions.first { $0.id == id })
    }

    // MARK: the bank's file first

    nonisolated enum Sorting: CaseIterable, Sendable { case quickSort, alsoTheOthers, onlyThis, renamed, receipts }

    @Test(arguments: Sorting.allCases) func whatThePersonSortedStays(_ sorting: Sorting) async throws {
        let desk = try await Desk(), phone = desk.phone
        let first = try await desk.give(bank())
        let ids = try #require(first.results.first?.newIDs)
        switch sorting {
        case .quickSort:
            _ = try await desk.store.switchCategory(ids: Set(ids), to: "Groceries", learnImmediately: true)
        case .alsoTheOthers:
            let change = try await desk.store.switchCategory(ids: [ids[0]], to: "Groceries")
            _ = try await #require(change.followUp).apply(.all)
        case .onlyThis:
            for id in ids { try await phone.ledger.setCategory(id, category: "groceries", extras: ["hobbies"], source: .single) }
        case .renamed:
            for id in ids { try await phone.ledger.setCategory(id, category: "groceries", source: .manual) }
            await desk.store.reloadAfterTransactionChange()
            _ = try await desk.store.rename(ids: [ids[0]], to: "Mein Laden", scope: .shops)
        case .receipts:
            for (id, day) in zip(ids, Self.days) {
                let receipt = ReceiptDraft(date: "2025-09-\(day.1.prefix(2))", shop: "Fiktivladen", total: Double(day.2),
                                           currency: "EUR", method: .card, category: "groceries", categorySource: .manual,
                                           rows: [], from: "text").receipt()
                try await phone.ledger.addReceipt(receipt)
                _ = try await phone.join(receipt: receipt, to: id)
            }
        }
        await desk.store.reloadAfterTransactionChange()
        #expect(spending(desk) == 96)
        desk.imports.close()
        let before = try await phone.ledger.payments().sorted { $0.id < $1.id }

        let result = try await desk.give(paypal())
        #expect(spending(desk) == 96, "each purchase counts once")
        let groceries = desk.store.dashboard?.total.categories.first { $0.name == "Groceries" }?.total
        #expect(groceries == 96, "where the person had put it")
        let bought = try await purchases(desk)
        #expect(bought.count == 3 && bought.allSatisfy { $0.category == "groceries" })
        #expect(bought.allSatisfy { $0.extraCategories == (sorting == .onlyThis ? ["hobbies"] : []) })
        let after = try await phone.ledger.payments().filter { $0.source == "bank" }.sorted { $0.id < $1.id }
        #expect(after.map(\.id) == before.map(\.id))
        if sorting != .alsoTheOthers {      // the sort can take what a rule had given back, not what a person did
            #expect(after.map(\.category) == before.map(\.category) && after.map(\.categorySource) == before.map(\.categorySource))
        }

        #expect(result.paypalNotices.map(\.kind) == [.pairs] && result.paypalNotices.first?.ids == Set(ids))
        let notice = try #require(result.paypalNotices.first)
        #expect(notice.message(language: .english) == "You paid for 3 purchases with PayPal. They are in your bank’s file too, so each counts once. Your categories stay.")
        #expect(notice.message(language: .german) == "3 Einkäufe hast du mit PayPal bezahlt. Sie stehen auch in der Datei deiner Bank, deshalb zählt jeder nur einmal. Deine Kategorien bleiben.")
        desk.timer.advance(by: .seconds(30))
        #expect(desk.imports.banner?.id == result.id, "it stays until Close")
        for id in ids { #expect(try row(id, in: desk).paypalMark == .purchaseCounts) }
    }

    /// The purchase keeps what the person chose for it, also leaving it unsorted.
    @Test func aChoiceForThePurchaseIsNeverOverwritten() async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("hobbies")
        let ids = try await sorted(desk)
        try await desk.give(paypal())
        let bought = try await purchases(desk)
        #expect(bought.allSatisfy { $0.category == "groceries" && $0.categorySource == .single })
        _ = try await phone.switchCategory(id: bought[0].id, to: "Hobbies")
        try await phone.ledger.setCategory(bought[1].id, category: nil, source: .none)
        await desk.store.reloadAfterTransactionChange()
        _ = try await desk.store.leaveUnsorted(ids: [bought[1].id])
        try await phone.ledger.setCategory(ids[2], category: "hobbies", source: .single)
        _ = try await phone.sort()
        let now = try await purchases(desk)
        #expect(now.map(\.category) == ["hobbies", nil, "groceries"])
        #expect(now[1].categorySource == .left)
        await desk.store.reloadAfterTransactionChange()
        #expect(spending(desk) == 96)
    }

    /// Cash, Own transfers and a category that nobody chose say nothing about the purchase.
    @Test(arguments: ["cash", CategoryCatalog.ownTransfers, CategoryCatalog.savings]) func theseCategoriesAreNotHandedOver(_ category: String) async throws {
        let desk = try await Desk()
        let ids = try await sorted(desk)
        try await desk.phone.choose("cash")
        for id in ids { try await desk.phone.ledger.setCategory(id, category: category, source: .single) }
        try await desk.give(paypal())
        #expect(try await purchases(desk).allSatisfy { $0.category != category && $0.categorySource != .single })
    }

    // MARK: PayPal's file first

    @Test func thePaymentsArriveWithoutCounting() async throws {
        let desk = try await Desk()
        try await desk.give(paypal())
        #expect(spending(desk) == 96)
        let bought = try await purchases(desk)
        _ = try await desk.phone.switchCategory(id: bought[0].id, to: "Groceries")
        let result = try await desk.give(bank())
        #expect(spending(desk) == 96)
        let notice = try #require(result.paypalNotices.first)
        #expect(result.paypalNotices.count == 1 && notice.kind == .pairs && notice.ids.count == 3 && !notice.waits)
        #expect(notice.message(language: .english) == "You paid for 3 purchases with PayPal. They are in your bank’s file too, so each counts once.")
        desk.timer.advance(by: .seconds(5))
        #expect(desk.imports.banner == nil, "nothing of theirs changed: it closes by itself")

        for file in [bank(), paypal()] { #expect(try await desk.give(file).paypalNotices.isEmpty) }
        #expect(spending(desk) == 96)
    }

    @Test func bothInOneSelection() async throws {
        let desk = try await Desk()
        let result = try await desk.give(bank(), paypal())
        #expect(result.paypalNotices.map(\.kind) == [.pairs] && result.paypalNotices.first?.ids.count == 3)
        #expect(spending(desk) == 96)
    }

    // MARK: imports come and go

    @Test func switchedOffDeletedAndImportedAgain() async throws {
        let desk = try await Desk(), phone = desk.phone
        let ids = try await sorted(desk)
        let file = try await desk.give(paypal())
        let id = try #require(file.results.first?.attemptID)
        #expect(spending(desk) == 96)

        try await phone.setImportLeftOut(id, to: true)
        await desk.store.reloadAfterTransactionChange()
        #expect(spending(desk) == 96, "the bank's payments, in the categories they kept")
        #expect(desk.store.dashboard?.total.categories.first { $0.name == "Groceries" }?.total == 96)
        #expect(desk.imports.banner?.paypalNotices.isEmpty == true)
        try await phone.setImportLeftOut(id, to: false)
        await desk.store.reloadAfterTransactionChange()
        #expect(spending(desk) == 96)
        #expect(desk.imports.banner?.paypalNotices.first?.ids == Set(ids))

        let plan = try await phone.deletionPlan(id)
        #expect(plan.categories == 0, "the bank's payments keep the same category")
        try await phone.deleteImport(id, plan: plan)
        await desk.store.reloadAfterTransactionChange()
        #expect(spending(desk) == 96)
        desk.imports.close()
        try await desk.give(paypal())
        #expect(spending(desk) == 96)
        #expect(try await purchases(desk).allSatisfy { $0.category == "groceries" })
    }

    /// Switched on again, the file's purchases take over what was sorted while it was off.
    @Test func sortedWhileTheFileWasOff() async throws {
        let desk = try await Desk(), phone = desk.phone
        let first = try await desk.give(bank())
        let ids = try #require(first.results.first?.newIDs)
        let id = try #require(try await desk.give(paypal()).results.first?.attemptID)
        try await phone.setImportLeftOut(id, to: true)
        await desk.store.reloadAfterTransactionChange()
        _ = try await desk.store.switchCategory(ids: Set(ids), to: "Groceries", learnImmediately: true)
        try await phone.setImportLeftOut(id, to: false)
        await desk.store.reloadAfterTransactionChange()
        #expect(spending(desk) == 96)
        #expect(try await purchases(desk).allSatisfy { $0.category == "groceries" && $0.categorySource == .single })
    }

    // MARK: count this one too

    @Test func countsUntilItIsTakenBack() async throws {
        let desk = try await Desk(), phone = desk.phone
        let ids = try await sorted(desk)
        try await desk.give(paypal())
        let change = try #require(try await desk.store.countToo(ids[1]))
        #expect(change.message == "This payment counts too")
        #expect(spending(desk) == 96.0 + 31)
        #expect(try row(ids[1], in: desk).paypalMark == .apart && row(ids[1], in: desk).categoryName == "Groceries")
        #expect(try await phone.payment(ids[1])?.categorySource == .apart)
        #expect(desk.imports.banner?.paypalNotices.first?.ids == [ids[0], ids[2]])
        #expect(try await change.undo.perform() == .undone)
        #expect(spending(desk) == 96)

        _ = try await desk.store.countToo(ids[1])
        // Every later sort, import and switch leaves it as it is.
        _ = try await phone.sort()
        try await desk.give(paypal([("25.09.2025", 12)], name: "later.csv"))
        #expect(spending(desk) == 96.0 + 31 + 12)
        let again = try await desk.give(bank())
        #expect(again.paypalNotices.allSatisfy { !$0.ids.contains(ids[1]) }, "the person has decided it")
        let once = try #require(try await desk.store.countOnce(ids[1]))
        #expect(once.message == "This payment counts once")
        #expect(spending(desk) == 96.0 + 12)
        #expect(try await phone.payment(ids[1])?.categorySource == .single)
        #expect(try await phone.payment(ids[1])?.category == "groceries")
    }

    /// Another category, for it alone or with others, a category that goes, and "also the others" don't end it.
    @Test func aChangeOfItsCategoryKeepsIt() async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("hobbies")
        try await phone.choose("household")
        let ids = try await sorted(desk)
        try await desk.give(paypal())
        _ = try await desk.store.countToo(ids[1])
        let source = { try await phone.payment(ids[1]).map { "\($0.category ?? "none") \($0.categorySource)" } }

        let switched = try await desk.store.switchCategory(ids: [ids[1]], to: "Hobbies")
        #expect(switched.followUp == nil, "it teaches nothing")
        #expect(try await source() == "hobbies apart")
        #expect(spending(desk) == 96.0 + 31)
        let selection = try await desk.store.switchCategory(ids: Set(ids), to: "Groceries")
        #expect(selection.changed.bankPayments == 1 && selection.skipped.bankPayments == 2)
        #expect(selection.message == "1 payment moved to Groceries, 2 skipped")
        #expect(try await source() == "groceries apart")

        // "Also the others" from another payment of the shop.
        try await desk.give(bank([("20.10.2025", 7), ("21.10.2025", 8)]))
        let unsorted = try await phone.ledger.payments().filter { [-7, -8].contains($0.amountValue) }
        try #require(unsorted.count == 2)
        let taught = try await desk.store.switchCategory(ids: [unsorted[0].id], to: "Hobbies")
        _ = try await #require(taught.followUp).apply(.all)
        #expect(try await phone.payment(unsorted[1].id)?.category == "hobbies")
        #expect(try await source() == "groceries apart")

        try await phone.unchoose("groceries", moveTo: "household")
        #expect(try await source() == "household apart")
        await desk.store.reloadAfterTransactionChange()
        #expect(try row(ids[1], in: desk).paypalMark == .apart)
    }

    /// Own transfers and taking the category away say that it doesn't count: the purchase does.
    @Test func theseEndIt() async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("hobbies")
        let ids = try await sorted(desk)
        try await desk.give(paypal())
        for id in ids { _ = try await desk.store.countToo(id) }
        #expect(spending(desk) == 192)
        _ = try await desk.store.switchCategory(ids: [ids[0]], to: "Own transfers")
        #expect(try await phone.payment(ids[0])?.categorySource == .single)
        #expect(spending(desk) == 96.0 + 31 + 45)
        _ = try await desk.store.switchCategory(ids: [ids[1]], to: "Hobbies")
        try await phone.unchoose("hobbies", moveTo: nil)
        await desk.store.reloadAfterTransactionChange()
        #expect(try await phone.payment(ids[1])?.categorySource != .apart)
        #expect(spending(desk) == 96.0 + 45)
    }

    @Test func onlyABankPaymentAndOnlyAsItWasShown() async throws {
        let desk = try await Desk(), phone = desk.phone
        let ids = try await sorted(desk)
        try await desk.give(paypal())
        let bought = try await purchases(desk)[0].id
        await #expect(throws: BatchChangeError.invalidSelection) { try await desk.store.countToo(bought) }
        let cash = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 4, date: "2025-09-22", what: "Basar"))
        await desk.store.reloadAfterTransactionChange()
        await #expect(throws: BatchChangeError.invalidSelection) { try await desk.store.countToo(cash.id) }
        let shown = try #require(desk.store.currentLedgerRevision)
        try await phone.ledger.setCategory(ids[2], category: "groceries", extras: ["hobbies"], source: .single)
        await #expect(throws: BatchChangeError.changed) { try await desk.store.countToo(ids[0], expectedRevision: shown) }
        await #expect(throws: BatchChangeError.changed) { try await desk.store.countOnce(ids[0]) }
        #expect(try await phone.ledger.payments().allSatisfy { $0.categorySource != .apart })
    }

    /// A category that came from a receipt can stay; the payment no longer follows the receipt.
    @Test func aPaymentWithItsReceipt() async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("hobbies")
        let first = try await desk.give(bank([("16.09.2025", 20)]))
        let id = try #require(first.results.first?.newIDs.first)
        _ = try await phone.saveReceipt(ReceiptDraft(date: "2025-09-16", shop: "Fiktivladen", total: 20, currency: "EUR", method: .card,
                                                     category: "groceries", categorySource: .manual, rows: [], from: "text"))
        var receipt = try #require(try await phone.receipt(joinedTo: id))
        #expect(try await phone.payment(id)?.categorySource == .receipt)
        try await desk.give(paypal([("15.09.2025", 20)]))
        #expect(spending(desk) == 20)
        _ = try #require(try await desk.store.countToo(id))
        #expect(spending(desk) == 40)
        receipt = try #require(try await phone.receipt(joinedTo: id))
        #expect(receipt.category == "groceries")
        _ = try await phone.sort()
        #expect(try await phone.payment(id)?.categorySource == .apart)
    }

    /// A payment nobody sorted counts nowhere yet: the window asks for its category first.
    @Test func withoutACategoryTheWindowAsks() async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("hobbies")
        let first = try await desk.give(bank())
        let ids = try #require(first.results.first?.newIDs)
        try await desk.give(paypal())
        #expect(try await desk.store.countToo(ids[1]) == nil)
        #expect(spending(desk) == 96)

        let page = desk.store.transactionDetailStore(for: try row(ids[1], in: desk))
        await page.load()
        #expect(!page.changesCategory)
        page.beginRecategorisation()
        #expect(!page.showsRecategorisation, "another category would change nothing")
        let shown = PaymentPage(try #require(page.detail), language: .english)
        #expect(shown.categoryReason == "The purchase in PayPal’s file counts")

        await page.countToo()
        #expect(page.showsRecategorisation && page.countsToo && !page.isSaving)
        #expect(!page.offersAdd && page.offered.map(\.name).contains("Groceries"))
        #expect(!page.offered.map(\.name).contains("Own transfers") && !page.offered.map(\.name).contains("Savings & investing"))
        page.select("Hobbies")
        #expect(page.canSave)
        await page.save()
        #expect(page.saveError == nil && !page.showsRecategorisation)
        #expect(page.detail?.paypalMark == .apart && page.changesCategory)
        #expect(page.paybacks.undo?.message == AppLanguage.current.string("This payment counts too"))
        #expect(spending(desk) == 96.0 + 31)
        let stored = try #require(try await phone.payment(ids[1]))
        #expect(stored.category == "hobbies" && stored.categorySource == .apart)

        await page.countOnce()
        #expect(page.detail?.paypalMark == .purchaseCounts && spending(desk) == 96)
    }

    // MARK: rows and selections

    @Test func whatTheLongPressOffers() async throws {
        let desk = try await Desk()
        let ids = try await sorted(desk)
        try await desk.give(paypal())
        #expect(desk.store.rowActions(for: try row(ids[0], in: desk)).prefix(1) == [.countToo])
        #expect(!desk.store.rowActions(for: try row(ids[0], in: desk)).contains(.changeCategory))
        _ = try await desk.store.countToo(ids[0])
        #expect(desk.store.rowActions(for: try row(ids[0], in: desk)).prefix(2) == [.changeCategory, .countOnce])
        let bought = try await purchases(desk)[0].id
        #expect(!desk.store.rowActions(for: try row(bought, in: desk)).contains(.countToo))
    }

    @Test func aSelectionOfOnlyPairedPaymentsHasNoCategoryToChange() async throws {
        let desk = try await Desk()
        let ids = try await sorted(desk)
        try await desk.give(paypal())
        #expect(!desk.store.selectionSummary(Set(ids)).canSwitch)
        #expect(desk.store.selectionSummary(Set(ids)).canRename)
        let bought = try await purchases(desk)[0].id
        #expect(desk.store.selectionSummary([ids[0], bought]).canSwitch)
    }

    // MARK: money back to the bank

    /// Whichever withdrawals the engine pairs: both rows are a move between the person's own accounts. Whoever knows better
    /// gives the bank's row another category.
    @Test func aWithdrawalIsAMoveOnBothSides() async throws {
        let desk = try await Desk()
        let first = try await desk.give(PhoneTest.vrBank([("17.09.2025", "PayPal Europe", "PayPal Auszahlung", 2_500),
                                                          ("16.09.2025", "Fiktiv Bank", "Fictional withdrawal", -2_500)]))
        let ids = try #require(first.results.first?.newIDs)
        var dashboard = try #require(desk.store.dashboard)
        dashboard.pairs = [PaypalPair(bank: ids[0], withdrawal: ids[1], unambiguous: true)]
        PhoneDashboard.markPaypal(in: &dashboard, payments: try await desk.phone.ledger.payments())
        for id in ids {
            let shown = try #require(dashboard.transactions.first { $0.id == id })
            #expect(shown.paypalMark == .ownTransfer && !shown.followsPair)
            let actions = desk.store.rowActions(for: shown)
            #expect(actions.contains(.changeCategory) && !actions.contains(.countToo) && !actions.contains(.countOnce))
            var detail = try await desk.phone.transactionDetail(id: id)
            detail.paypalMark = shown.paypalMark
            #expect(PaymentPage(detail, language: .english).categoryReason == "A transfer between your own accounts.")
        }
    }

    // MARK: the numbers beside other things

    @Test func theCategorysNumberCountsAPurchaseOnce() async throws {
        let desk = try await Desk(), phone = desk.phone
        let ids = try await sorted(desk)
        #expect(try await phone.paymentCount(in: "groceries") == 3)
        try await desk.give(paypal())
        #expect(try await phone.paymentCount(in: "groceries") == 3)
        #expect(try await phone.categoryCounts()["groceries"] == 3)
        _ = try await desk.store.countToo(ids[0])
        #expect(try await phone.paymentCount(in: "groceries") == 4)
        #expect(try await phone.categoryCounts()["groceries"] == 4)
    }

    // MARK: backups

    @Test func aBackupKeepsBothKinds() async throws {
        let desk = try await Desk(), phone = desk.phone
        let ids = try await sorted(desk)
        try await desk.give(paypal())
        _ = try await desk.store.countToo(ids[1])
        let backup = try await phone.export(), data = try backup.encoded()
        #expect(backup.schema == 16)
        let restored = try await PhoneCountingTests.backend(engine: phone.engine)
        try await restored.restore(data)
        #expect(try await restored.dashboard().total.expense == 96 + 31)
        #expect(try await restored.payment(ids[1])?.categorySource == .apart)
        #expect(try await restored.export().payments == LedgerExport.decode(data).payments)

        let catalog = try #require(phone.catalog)
        var old = backup
        old.schema = 15
        #expect(throws: LedgerError.invalidExport("apart category source before schema 16")) { try old.validate(catalog: catalog) }
        var wrong = backup
        let bought = try #require(wrong.payments.firstIndex { $0.source == "paypal" })
        wrong.payments[bought].category = "groceries"
        wrong.payments[bought].categorySource = .apart
        #expect(throws: LedgerError.invalidExport("apart category source without a bank payment")) { try wrong.validate(catalog: catalog) }
    }

    /// A backup from before: its purchases were never given their payments' categories.
    @Test func anOlderBackupIsSortedOnce() async throws {
        let desk = try await Desk(), phone = desk.phone
        _ = try await sorted(desk)
        try await desk.give(paypal())
        for one in try await purchases(desk) { try await phone.ledger.setCategory(one.id, category: nil, source: .none) }
        var old = try await phone.export()
        old.schema = 15
        let restored = try await PhoneCountingTests.backend(engine: phone.engine)
        try await restored.restore(try old.encoded())
        #expect(try await restored.dashboard().total.expense == 96)
        let bought = try await restored.ledger.payments().filter { $0.source == "paypal" && $0.amountValue < 0 }
        #expect(bought.count == 3 && bought.allSatisfy { $0.category == "groceries" && $0.categorySource == .single })
        #expect(restored.countedTwice.payments.isEmpty && !restored.countedTwice.isDue)
    }

    // MARK: once after the update

    /// The store as an earlier version left it, opened by this one.
    private func updated(_ desk: Desk, defaults: UserDefaults) async throws -> (PhoneBackend, DashboardStore) {
        let phone = PhoneBackend(ledger: desk.phone.ledger, engine: desk.phone.engine, defaults: defaults, engineVersion: { "new" })
        phone.today = { "2025-10-30" }
        try await phone.load()
        let store = DashboardStore(phone: phone, showsCurrency: false)
        await store.reload()
        return (phone, store)
    }

    @Test func theMonthScreenSaysItOnceAfterTheUpdate() async throws {
        let desk = try await Desk()
        let ids = try await sorted(desk, [("16.09.2025", 20), ("19.09.2025", 31)])
        let third = try #require(try await desk.give(bank([("22.09.2025", 45)])).results.first?.newIDs.first)
        try await desk.give(paypal())
        for one in try await purchases(desk) { try await desk.phone.ledger.setCategory(one.id, category: nil, source: .none) }
        let defaults = PhoneTest.defaults()
        defaults.set("old", forKey: PhoneBackend.learnedVersionKey)

        let (phone, store) = try await updated(desk, defaults: defaults)
        #expect(store.dashboard?.total.expense == 96)
        #expect(phone.countedTwice.payments == Set(ids) && !phone.countedTwice.payments.contains(third), "an unsorted one never counted")
        #expect(store.monthRoot().notices == [.countedTwice(2)])
        #expect(store.builtMonthRoot?.root.notices == [.countedTwice(2)], "read once for each dashboard, not at every redraw")
        let notice = MonthRoot.Notice.countedTwice(2)
        #expect(notice.title(language: .english) == "2 payments counted twice" && notice.title(language: .german) == "2 Zahlungen zählten doppelt")
        #expect(notice.line(language: .english) == "Now each counts once. Some past months can show less spending.")
        #expect(notice.line(language: .german) == "Jetzt zählt jede einmal. In manchen Monaten können deine Ausgaben dadurch niedriger sein.")
        #expect(notice.action(language: .english) == "See payments" && notice.action(language: .german) == "Buchungen ansehen")
        #expect(MonthRoot.Notice.countedTwice(1).title(language: .german) == "1 Zahlung zählte doppelt")
        #expect(MonthRoot.Notice.countedTwice(1).line(language: .german).hasPrefix("Jetzt zählt sie einmal."))

        // Still there at the next start, without the one that is no pair any more.
        let (next, later) = try await updated(desk, defaults: defaults)
        #expect(later.monthRoot().notices == [.countedTwice(2)])
        _ = try await later.countToo(ids[0])
        #expect(later.monthRoot().notices == [.countedTwice(1)])
        let list = try #require(next.countedTwice.notice(in: later.dashboard))
        #expect(list.rows(in: try #require(later.dashboard)).map(\.id) == [ids[1]])
        next.countedTwice.settle()
        #expect(later.monthRoot().notices.isEmpty)
        let (_, last) = try await updated(desk, defaults: defaults)
        #expect(last.monthRoot().notices.isEmpty, "seen once")
    }

    /// A payment in dollars pairs with the purchase in euros that PayPal took it for. It was in no total before either.
    @Test func aPaymentInAnotherCurrencyNeverCountedTwice() async throws {
        let desk = try await Desk()
        _ = try await desk.phone.setHomeCurrency(.euro)
        let first = try await desk.give(ImportFile(name: "vr.csv", data: Data("""
            IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung
            ;16.09.2025;16.09.2025;PayPal Europe;Kartenzahlung;Ihr Einkauf bei Fiktivladen;20,00;EUR;S;
            ;19.09.2025;19.09.2025;PayPal Europe;Kartenzahlung;Ihr Einkauf bei Fiktivladen;23,00;USD;S;

            """.utf8)))
        let ids = try #require(first.results.first?.newIDs)
        try #require(ids.count == 2)
        for id in ids { try await desk.phone.ledger.setCategory(id, category: "groceries", source: .single) }
        try await desk.give(ImportFile(name: "paypal.csv", data: Data("""
            Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Zugehöriger Transaktionscode
            15.09.2025,Fiktivladen,Allgemeine Zahlung,EUR,"-20,00","-20,00",FICTIONAL-1,Debit,
            15.09.2025,Fiktivladen,Bankgutschrift auf PayPal-Konto,EUR,"20,00","20,00",FICTIONAL-2,Credit,FICTIONAL-1
            18.09.2025,Fiktivladen,Allgemeine Zahlung,EUR,"-21,00","-21,00",FICTIONAL-3,Debit,
            18.09.2025,Fiktivladen,Bankgutschrift auf PayPal-Konto,USD,"23,00","23,00",FICTIONAL-4,Credit,FICTIONAL-3

            """.utf8)))
        for id in ids { #expect(try row(id, in: desk).paypalMark == .purchaseCounts) }
        #expect(try row(ids[1], in: desk).isForeignCurrency && spending(desk) == 41)
        let defaults = PhoneTest.defaults()
        defaults.set("old", forKey: PhoneBackend.learnedVersionKey)

        let (phone, store) = try await updated(desk, defaults: defaults)
        #expect(phone.countedTwice.payments == [ids[0]])
        #expect(store.monthRoot().notices == [.countedTwice(1)])
    }

    @Test func aNewStoreAndARestoredOneSayNothing() async throws {
        let desk = try await Desk()
        _ = try await sorted(desk)
        try await desk.give(paypal())
        #expect(desk.phone.countedTwice.payments.isEmpty && desk.store.monthRoot().notices.isEmpty)

        let defaults = PhoneTest.defaults()
        defaults.set("old", forKey: PhoneBackend.learnedVersionKey)
        let phone = try await PhoneCountingTests.backend(engine: desk.phone.engine, defaults: defaults)
        #expect(phone.countedTwice.isDue)
        try await phone.restore(try await desk.phone.export().encoded())
        let store = DashboardStore(phone: phone, showsCurrency: false)
        await store.reload()
        #expect(store.dashboard?.total.expense == 96 && store.monthRoot().notices.isEmpty)
    }

    /// The first dashboard after the update has none: pairs that come later never counted twice.
    @Test func anUpdateWithoutPairsIsDone() async throws {
        let desk = try await Desk()
        _ = try await sorted(desk)
        let defaults = PhoneTest.defaults()
        defaults.set("old", forKey: PhoneBackend.learnedVersionKey)
        let (phone, store) = try await updated(desk, defaults: defaults)
        #expect(!phone.countedTwice.isDue)
        _ = try await phone.importFiles([paypal()])
        await store.reload()
        #expect(store.dashboard?.total.expense == 96 && store.monthRoot().notices.isEmpty)
    }
}

/// What a purchase takes over from pairs that could also be other ones.
struct PaypalHandoverTests {
    private func payment(_ id: String, _ day: Int, _ amount: Int, category: String? = nil, tags: [String] = [],
                         source: CategorySource? = nil, from file: String = "bank") -> LedgerPayment {
        LedgerPayment(id: id, account: file, source: file, externalId: id, bookingDate: String(format: "2025-09-%02d", day),
                      amount: "\(amount).00", currency: "EUR", text: "Fictional order", counterparty: "Fiktivladen", category: category,
                      categorySource: source ?? (category == nil ? .none : .single), extraCategories: tags, sequence: 0)
    }

    /// Two equal purchases a day apart, each with its deposit, and the bank's two payments.
    private func store(_ first: String?, _ second: String?, tags: [String] = [], extra: [LedgerPayment] = []) -> [LedgerPayment] {
        [payment("buy1", 1, -20, from: "paypal"), payment("in1", 1, 20, from: "paypal"),
         payment("buy2", 2, -20, from: "paypal"), payment("in2", 2, 20, from: "paypal"),
         payment("bank1", 3, -20, category: first, tags: tags), payment("bank2", 4, -20, category: second, tags: tags + ["other"])] + extra
    }

    private let pairs = [PaypalPair(bank: "bank1", purchase: "buy1", withdrawal: nil, unambiguous: false),
                         PaypalPair(bank: "bank2", purchase: "buy2", withdrawal: nil, unambiguous: false)]

    private func given(_ payments: [LedgerPayment], _ pairs: [PaypalPair]? = nil) -> [String: PaypalHandover.Given] {
        PaypalHandover.given(pairs ?? self.pairs, in: payments, transfers: [CategoryCatalog.ownTransfers])
    }

    @Test func equalPaymentsInOneCategoryPassItOnWithTheirCommonTags() {
        let result = given(store("groceries", "groceries", tags: ["shared"]))
        #expect(result == ["buy1": .init(category: "groceries", tags: ["shared"]), "buy2": .init(category: "groceries", tags: ["shared"])])
    }

    @Test func otherwiseNobodyKnowsWhichIsWhose() {
        #expect(given(store("groceries", "hobbies")).isEmpty, "two categories")
        #expect(given(store("groceries", nil)).isEmpty, "one unsorted")
        #expect(given(store("groceries", "groceries", extra: [payment("bank3", 5, -20, category: "hobbies")])).isEmpty,
                "a third payment, for a purchase that no file has")
        #expect(given(store("groceries", "groceries", extra: [payment("balance", 3, -20, from: "paypal")])).isEmpty,
                "a purchase from the balance beside them")
        #expect(given(store("groceries", "groceries", extra: [payment("in3", 3, 20, from: "paypal")])).isEmpty,
                "a deposit whose payment is missing")
    }

    @Test func paymentsFarApartAreNoRivals() {
        let far = [payment("bank3", 25, -20, category: "hobbies"), payment("balance", 24, -20, from: "paypal")]
        #expect(given(store("groceries", "groceries", extra: far)).count == 2)
        #expect(given(store("groceries", "groceries", extra: [payment("bank3", 5, -21, category: "hobbies")])).count == 2, "another amount")
    }

    /// A store from an earlier version and a backup can hold an amount that no bank books.
    @Test(arguments: ["CHF", "EUR"]) func anAmountTooLargeForCentsIsNoRival(currency: String) {
        let huge = LedgerPayment(id: "huge", account: "bank", source: "bank", externalId: "huge", bookingDate: "2025-09-03",
                                 amount: "-100000000000000000.00", currency: currency, text: "Fictional order", counterparty: "Fictional Isle",
                                 categorySource: .none, extraCategories: [], sequence: 0)
        let rows = [payment("buy1", 1, -5, from: "paypal"), payment("in1", 1, 5, from: "paypal"),
                    payment("buy2", 2, -5, from: "paypal"), payment("in2", 2, 5, from: "paypal"),
                    payment("bank1", 3, -5, category: "groceries"), payment("bank2", 4, -5, category: "groceries"), huge]
        #expect(given(rows).mapValues(\.category) == ["buy1": "groceries", "buy2": "groceries"])
    }

    @Test func anUnambiguousPairNeedsNoOther() {
        let certain = [PaypalPair(bank: "bank1", purchase: "buy1", withdrawal: nil, unambiguous: true),
                       PaypalPair(bank: "bank2", purchase: "buy2", withdrawal: nil, unambiguous: true)]
        let result = given(store("groceries", "hobbies"), certain)
        #expect(result.mapValues(\.category) == ["buy1": "groceries", "buy2": "hobbies"])
    }

    /// A purchase paid in two parts, and a few hundred pairs at once.
    @Test func severalPaymentsForOnePurchaseAndManyPairs() {
        let parts = [payment("buy", 1, -50, from: "paypal"), payment("a", 2, -20, category: "groceries"), payment("b", 2, -30, category: "groceries")]
        let own = ["a", "b"].map { PaypalPair(bank: $0, purchase: "buy", withdrawal: nil, unambiguous: true) }
        #expect(given(parts, own) == ["buy": .init(category: "groceries", tags: [])])
        #expect(given([parts[0], parts[1], payment("b", 2, -30, category: "hobbies")], own).isEmpty)

        var payments: [LedgerPayment] = [], many: [PaypalPair] = []
        for index in 0..<400 {
            let day = index % 20 + 1
            payments += [payment("buy\(index)", day, -9, from: "paypal"), payment("in\(index)", day, 9, from: "paypal"),
                         payment("bank\(index)", day + 1, -9, category: "groceries")]
            many.append(PaypalPair(bank: "bank\(index)", purchase: "buy\(index)", withdrawal: nil, unambiguous: false))
        }
        let clock = ContinuousClock()
        var result: [String: PaypalHandover.Given] = [:]
        let time = clock.measure { result = given(payments, many) }
        #expect(result.count == 400 && time < .seconds(1))
    }
}
