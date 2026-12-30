import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.serialized)
struct PaypalNoticeTests {
    @MainActor struct Desk {
        let phone: PhoneBackend
        let store: DashboardStore
        let imports: ImportStore
        let timer = ImportTestTimer()

        init(engine: AresiumEngine? = nil) async throws {
            let backend = try await PhoneCountingTests.backend(chosen: ["groceries"], engine: engine)
            phone = backend
            let dashboard = DashboardStore(phone: backend, showsCurrency: false)
            store = dashboard
            imports = ImportStore(dashboard: dashboard, background: PhoneActivity(), bannerScheduler: timer.schedule)
        }

        @discardableResult
        func give(_ files: ImportFile...) async throws -> ImportBanner {
            imports.debugImport(files)
            await imports.importAndWait()
            let banner = try #require(imports.banner)
            try #require(imports.question == nil && banner.success)
            #expect(banner.results.map(\.name) == files.map(\.name))
            return banner
        }

        /// One account, with a different reference for each payment. Return the bank IDs in file order.
        func sorted(_ debits: [(String, Int)]) async throws -> [String] {
            let bank = PhoneTest.vrBank(debits.enumerated().map { index, debit in
                (debit.0, "PayPal Europe", "Fictional order \(index)", -100 * debit.1)
            })
            let result = try await give(bank)
            try #require(result.paypalNotices.isEmpty)
            let ids = try #require(result.results.first?.newIDs)
            try #require(ids.count == debits.count)
            for (index, id) in ids.enumerated() {
                try await phone.ledger.setCategory(id, category: "groceries", source: index.isMultiple(of: 2) ? .manual : .single)
            }
            return ids
        }
    }

    /// A purchase (negative) or a deposit from the bank (positive), in whole units. A deposit names the purchase of its day.
    func paypal(_ rows: [(String, Int)], name: String = "fictional.csv", currency: String = "EUR",
                        shop: String = "Fictional Shop") -> ImportFile {
        var lines = ["Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Zugehöriger Transaktionscode"]
        func code(_ index: Int) -> String { "FICTIONAL-\(currency)-\(rows[index].0)-\(index)" }
        for (index, row) in rows.enumerated() {
            let type = row.1 < 0 ? "Allgemeine Zahlung" : "Bankgutschrift auf PayPal-Konto"
            let amount = "\"\(row.1),00\""
            let side = row.1 < 0 ? "Debit" : "Credit"
            let purchase = row.1 < 0 ? nil : rows.firstIndex { $0.0 == row.0 && $0.1 < 0 }
            lines.append("\(row.0),\(shop),\(type),\(currency),\(amount),\(amount),\(code(index)),\(side),\(purchase.map(code) ?? "")")
        }
        return ImportFile(name: name, data: Data((lines.joined(separator: "\n") + "\n").utf8))
    }

    private func sortedShopDebit(_ desk: Desk, day: String = "16.09.2025") async throws -> String {
        let bank = PhoneTest.vrBank([(day, "PayPal Europe", "Ihr Einkauf bei Fiktivladen", -2000)])
        let first = try await desk.give(bank)
        let id = try #require(first.results.first?.newIDs.first)
        _ = try await desk.phone.switchCategory(id: id, to: "Groceries")
        try #require(try await desk.phone.ledger.learned()["fiktivladen"] == "groceries")
        return id
    }

    @Test func movingTheBankDebitLeavesThePurchaseAndTheShopsRuleAlone() async throws {
        let desk = try await Desk()
        let phone = desk.phone
        let id = try await sortedShopDebit(desk)
        let file = try await desk.give(paypal([("15.09.2025", -20)], shop: "Fiktivladen"))
        #expect(file.paypalNotices.first?.ids == [id])
        let purchaseID = try #require(file.results.first?.newIDs.first)
        let purchase = try #require(try await phone.payment(purchaseID))
        #expect(purchase.category == "groceries" && purchase.categorySource == .learned)
        let before = try await phone.ledger.batchSnapshot()
        #expect(desk.store.dashboard?.byMonth["2025-09"]?.expense == 40)

        let result = try await phone.switchCategory(id: id, to: "Own transfers")
        #expect(result.followUp == nil)
        let debit = try #require(try await phone.payment(id))
        #expect(debit.category == CategoryCatalog.ownTransfers && debit.categorySource == .single)
        #expect(try await phone.payment(purchaseID) == purchase)
        #expect(try await phone.ledger.batchSnapshot().learned == before.learned)
        #expect(try await phone.dashboard().byMonth["2025-09"]?.expense == 20)
        let undo = try #require(result.undo)
        #expect(try await undo.perform() == .undone)
        #expect(try await phone.ledger.batchSnapshot() == before)

        _ = try await phone.switchCategory(id: id, to: "Own transfers")
        let next = try await desk.give(paypal([("20.09.2025", -13)], name: "later.csv", shop: "Fiktivladen"))
        let nextID = try #require(next.results.first?.newIDs.first)
        let bought = try #require(try await phone.payment(nextID))
        #expect(bought.category == "groceries" && bought.categorySource == .learned)
        #expect(desk.store.dashboard?.byMonth["2025-09"]?.expense == 33)
    }

    @Test(arguments: [CategoryFollowUpAnswer.all, .newPayments])
    func mixedSelectionOnlyAsksAndLearnsForTheOtherShop(answer: CategoryFollowUpAnswer) async throws {
        let desk = try await Desk()
        let bank = PhoneTest.vrBank([("16.09.2025", "PayPal Europe", "Ihr Einkauf bei Fiktivladen", -2000),
                                     ("17.09.2025", "Quarzo UAB", "Order one", -1100),
                                     ("18.09.2025", "Quarzo UAB", "Order two", -1500)])
        let first = try await desk.give(bank)
        let ids = try #require(first.results.first?.newIDs)
        try #require(ids.count == 3)
        try await desk.phone.ledger.setCategory(ids[0], category: "groceries", source: .single)
        let file = try await desk.give(paypal([("15.09.2025", -20)], shop: "Fiktivladen"))
        let purchaseID = try #require(file.results.first?.newIDs.first)
        let purchase = try await desk.phone.payment(purchaseID)
        try await desk.phone.ledger.setCategory(ids[2], category: "groceries", source: .starter)
        await desk.store.reloadAfterTransactionChange()
        let before = try await desk.phone.ledger.batchSnapshot()
        let result = try await desk.store.switchCategory(ids: [ids[0], ids[1]], to: "Own transfers")
        let question = try #require(result.followUp)
        #expect(question.ids == [ids[2]])
        #expect(question.wording.selectedCount == 1)
        _ = try await question.apply(answer)
        #expect(try await desk.phone.payment(ids[0])?.categorySource == .single)
        #expect(try await desk.phone.payment(ids[1])?.categorySource == .manual)
        #expect(try await desk.phone.payment(ids[2])?.categorySource == (answer == .all ? .learned : .starter))
        #expect(try await desk.phone.payment(purchaseID) == purchase)
        let rules = try await desk.phone.ledger.learned()
        #expect(rules == ["quarzo uab": CategoryCatalog.ownTransfers])
        #expect(desk.store.dashboard?.total.expense == (answer == .all ? 20 : 35))
        #expect(try await result.undo.perform() == .undone)
        #expect(try await desk.phone.ledger.batchSnapshot() == before)
    }

    @Test func coveredWithoutAMatchOrQuestionNeverTeachesEvenInQuickSort() async throws {
        let desk = try await Desk()
        let bank = PhoneTest.vrBank([("18.09.2025", "PayPal Europe", "Ihr Einkauf bei Fiktivladen", -2000)])
        let first = try await desk.give(bank)
        let id = try #require(first.results.first?.newIDs.first)
        try await desk.phone.ledger.setCategory(id, category: "groceries", source: .manual)
        let file = try await desk.give(paypal([("15.09.2025", -60)]))
        #expect(file.paypalNotices.isEmpty)
        let result = try await desk.phone.switchCategory(ids: [id], to: "Own transfers", learnImmediately: true)
        #expect(result.followUp == nil)
        #expect(try await desk.phone.payment(id)?.categorySource == .single)
        #expect(try await desk.phone.ledger.learned().isEmpty)
    }

    /// The debit is moved before PayPal's file has its days. The purchase comes later and must count.
    @Test func aDebitOutsideThePaypalFileTeachesNothingEither() async throws {
        let desk = try await Desk()
        let id = try await sortedShopDebit(desk, day: "19.10.2025")
        try await desk.give(paypal([("15.09.2025", -20)], shop: "Fiktivladen"))
        let result = try await desk.phone.switchCategory(id: id, to: "Own transfers")
        #expect(result.followUp == nil)
        #expect(try await desk.phone.payment(id)?.categorySource == .single)
        #expect(try await desk.phone.ledger.learned()["fiktivladen"] == "groceries")
        let later = try await desk.give(paypal([("18.10.2025", -20)], name: "later.csv", shop: "Fiktivladen"))
        let purchaseID = try #require(later.results.first?.newIDs.first)
        let purchase = try #require(try await desk.phone.payment(purchaseID))
        #expect(purchase.category == "groceries")
        #expect(later.paypalNotices.isEmpty)
        #expect(desk.store.dashboard?.byMonth["2025-10"]?.expense == 20)
    }

    @Test func savingsStillAsksButPromotingAnExistingTransferTagChangesOnlyTheDebit() async throws {
        let desk = try await Desk()
        let id = try await sortedShopDebit(desk)
        try await desk.give(paypal([("15.09.2025", -20)], shop: "Fiktivladen"))
        let savings = try await desk.phone.switchCategory(id: id, to: "Savings & investing")
        #expect(savings.followUp?.count == 1)
        let undo = try #require(savings.undo)
        #expect(try await undo.perform() == .undone)
        try await desk.phone.ledger.setCategory(id, category: nil, extras: [CategoryCatalog.ownTransfers], source: .none)
        await desk.store.reloadAfterTransactionChange()
        let edit = try await desk.store.addCategory(ids: [id], name: "Own transfers")
        #expect(edit.followUp == nil)
        let debit = try #require(try await desk.phone.payment(id))
        #expect(debit.category == CategoryCatalog.ownTransfers && debit.categorySource == .single)
        #expect(try await desk.phone.ledger.learned()["fiktivladen"] == "groceries")
    }

    @Test func anIncompleteCoverageAnswerStillLetsThePersonMoveTheDebitAlone() async throws {
        let desk = try await Desk()
        let id = try await sortedShopDebit(desk)
        try await desk.give(paypal([("15.09.2025", -20)], shop: "Fiktivladen"))
        let missing = try AresiumEngine(script: "globalThis.AresiumEngine = { paypalTopUps: () => [] };")
        let catalog = try #require(desk.phone.catalog)
        let result = try await desk.phone.ledger.changeBatch(ids: [id], action: .switchCategory("Own transfers"),
                                                             engine: missing, catalog: catalog)
        #expect(result.followUp == nil)
        let debit = try #require(try await desk.phone.payment(id))
        #expect(debit.category == CategoryCatalog.ownTransfers && debit.categorySource == .single)
        #expect(try await desk.phone.ledger.learned()["fiktivladen"] == "groceries")
    }

    @Test func sharedBankAccountOnlyOneOfTheEqualDebitsUsesThePurchaseAndItsFunding() async throws {
        let desk = try await Desk()
        // The second user of the shared account paid the same amount a day later and made another purchase.
        let ids = try await desk.sorted([("16.09.2025", 20), ("17.09.2025", 20), ("18.09.2025", 31)])
        let file = paypal([("15.09.2025", -20), ("15.09.2025", 20)])
        let result = try await desk.give(file)
        let notice = try #require(result.paypalNotices.first)
        #expect(result.paypalNotices.map(\.kind) == [.pairs])
        #expect(notice.ids.count == 1 && notice.ids.isSubset(of: [ids[0], ids[1]]))
        #expect(notice.message(language: .english) == "You paid for 1 purchase with PayPal. It is in your bank’s file too, so it counts once. Your categories stay.")
        #expect(notice.message(language: .german) == "1 Einkauf hast du mit PayPal bezahlt. Er steht auch in der Datei deiner Bank, deshalb zählt er nur einmal. Deine Kategorien bleiben.")
        desk.timer.advance(by: .seconds(30))
        #expect(desk.imports.banner?.id == result.id)
        #expect(desk.store.dashboard?.total.expense == 71)
        let purchaseID = try #require(result.results.first?.newIDs.first)
        #expect(try await desk.phone.payment(purchaseID)?.category == "groceries", "the purchase takes the payment's category over")
        #expect(try await desk.phone.payment(ids[0])?.categorySource == .manual)
        #expect(try await desk.phone.payment(ids[1])?.categorySource == .single)

        desk.imports.close()
        let again = try await desk.give(file)
        #expect(again.results.first?.added == 0 && again.paypalNotices.isEmpty)
        let later = try await desk.give(paypal([("18.09.2025", -31)], name: "second.csv"))
        #expect(later.paypalNotices.first?.ids == [ids[2]])
    }

    @Test func firstAndLastDaysWithoutFundingAndCorrectionFromTheList() async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted([("15.09.2025", 18), ("20.09.2025", 22)])
        let result = try await desk.give(paypal([("15.09.2025", -18), ("20.09.2025", -22)]))
        let notice = try #require(result.paypalNotices.first)
        #expect(notice.ids == Set(ids))
        #expect(notice.message(language: .english) == "2 payments may count twice: from your bank’s file and from PayPal’s.")
        #expect(notice.message(language: .german) == "2 Buchungen zählen vielleicht doppelt: aus der Datei deiner Bank und aus der von PayPal.")
        let dashboard = try #require(desk.store.dashboard)
        #expect(dashboard.total.expense == 80)
        let rows = notice.rows(in: dashboard)
        #expect(rows.map(\.id) == [ids[1], ids[0]])
        let row = try #require(rows.first)
        let editor = desk.store.transactionDetailStore(for: row.transaction)
        await editor.load()
        editor.beginRecategorisation()
        editor.select("Own transfers")
        await editor.save()
        #expect(editor.saveError == nil)
        #expect(desk.store.dashboard?.total.expense == 58)
        #expect(desk.imports.visiblePaypalNotices(result).first?.ids == [ids[0]])
    }

    @Test func paypalFirstAndFreshBankLinesDoNotGiveANotice() async throws {
        let desk = try await Desk()
        let bank = PhoneTest.vrBank([("16.09.2025", "PayPal Europe", "Fictional order", -1800)])
        let first = try await desk.give(paypal([("15.09.2025", -18)]))
        let second = try await desk.give(bank)
        #expect(first.paypalNotices.isEmpty && second.paypalNotices.isEmpty)
        #expect(desk.store.dashboard?.total.expense == 18)
        let id = try #require(second.results.first?.newIDs.first)
        try await desk.phone.ledger.setCategory(id, category: "groceries", source: .single)
        let repeated = try await desk.give(bank)
        #expect(repeated.paypalNotices.isEmpty)
        #expect(desk.store.dashboard?.total.expense == 36)
    }

    @Test func aBankFileCanBringBackAnAlreadySortedLine() async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted([("16.09.2025", 18)])
        let bank = try #require(try await desk.phone.ledger.importRecords().first)
        try await desk.phone.setImportLeftOut(bank.id, to: true)
        let first = try await desk.give(paypal([("15.09.2025", -18)]))
        #expect(first.paypalNotices.isEmpty)
        let second = try await desk.give(PhoneTest.vrBank([("16.09.2025", "PayPal Europe", "Fictional order 0", -1800)]))
        #expect(second.results.first?.added == 0)
        #expect(second.paypalNotices.first?.ids == Set(ids))
    }

    @Test func aLeftOutPaypalFileCannotSupplyAnEqualPurchaseInsideAnotherSpan() async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted([("16.09.2025", 18)])
        let file = paypal([("15.09.2025", -18)])
        let first = try await desk.give(file)
        let importID = try #require(first.results.first?.attemptID)
        desk.imports.close()
        try await desk.phone.setImportLeftOut(importID, to: true)
        let other = try await desk.give(paypal([("14.09.2025", -10), ("17.09.2025", -22)], name: "other.csv"))
        #expect(other.paypalNotices.isEmpty)
        let restored = try await desk.give(file)
        #expect(restored.paypalNotices.first?.ids == Set(ids))
    }

    @Test func moneyInAnOrdinaryShopAndAutomaticCategoriesAreNotNamed() async throws {
        let desk = try await Desk()
        let bank = PhoneTest.vrBank([("15.09.2025", "PayPal Europe", "Fictional credit", 1100),
                                     ("15.09.2025", "Fictional Books", "Fictional order", -1200),
                                     ("15.09.2025", "PayPal Europe", "Fictional order", -1300),
                                     ("15.09.2025", "PayPal Europe", "Fictional subscription", -1400)])
        let first = try await desk.give(bank)
        let ids = try #require(first.results.first?.newIDs)
        try #require(ids.count == 4)
        let sources: [CategorySource] = [.manual, .single, .learned, .receipt]
        for (id, source) in zip(ids, sources) {
            try await desk.phone.ledger.setCategory(id, category: "groceries", source: source)
        }
        let result = try await desk.give(paypal((11...14).map { ("15.09.2025", -$0) }))
        // The one with a receipt's category counts, as the purchase does.
        #expect(result.paypalNotices == [PaypalNotice(kind: .mayCountTwice, ids: [ids[3]])])
    }

    /// The engine says it of a bank credit too: the person sorted it as income, and PayPal's file has the withdrawal.
    @Test func moneyFromPaypalSortedAsIncomeMayCountTwice() async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("selling-things")
        let first = try await desk.give(PhoneTest.vrBank([("15.09.2025", "PayPal Europe", "PayPal Auszahlung", 2500),
                                                          ("16.09.2025", "PayPal Europe", "Fictional order", -1200),
                                                          ("17.09.2025", "PayPal Europe", "PayPal Auszahlung", 3000)]))
        let ids = try #require(first.results.first?.newIDs)
        try await phone.ledger.setCategory(ids[0], category: "selling-things", source: .single)
        try await phone.ledger.setCategory(ids[1], category: "groceries", source: .single)
        try await phone.ledger.setCategory(ids[2], category: CategoryCatalog.ownTransfers, source: .single)
        await desk.store.reloadAfterTransactionChange()

        func named(_ marked: Set<String>, apart: Bool = false, topUp: Bool? = nil) throws -> (notice: PaypalNotice?, rows: [TransactionRow]) {
            var dashboard = try #require(desk.store.dashboard)
            for index in dashboard.transactions.indices where marked.contains(dashboard.transactions[index].id) {
                dashboard.transactions[index].paypalMatched = true
                dashboard.transactions[index].paypalTopUp = topUp
                if apart { dashboard.transactions[index].paypalMark = .apart }
            }
            let notices = PaypalNotice.alone(in: dashboard, decided: [])
            #expect(notices.count <= 1 && notices.allSatisfy { $0.kind == .mayCountTwice && $0.waits })
            return (notices.first, notices.first?.rows(in: dashboard) ?? [])
        }
        let onlyPurchases = "If a purchase already counts in PayPal’s file, open the bank payment and change its category to Own transfers."
        let moneyIn = " Money that came from PayPal belongs in Own transfers if the sale is in PayPal’s file."

        // The third one is in Own transfers: it counts nowhere, so it can't count twice.
        let both = try named(Set(ids))
        #expect(both.notice?.ids == [ids[0], ids[1]] && both.rows.map(\.id) == [ids[1], ids[0]])
        #expect(both.notice?.message(language: .english) == "2 payments may count twice: from your bank’s file and from PayPal’s.")
        #expect(both.notice?.guidance(for: both.rows, language: .english) == onlyPurchases + moneyIn)
        #expect(both.notice?.guidance(for: both.rows, language: .german).hasSuffix(
            " Geld, das von PayPal kam, gehört in „Eigene Umbuchungen“, wenn der Verkauf in der PayPal-Datei steht.") == true)
        let credit = try named([ids[0]])
        #expect(credit.notice?.ids == [ids[0]] && credit.notice?.guidance(for: credit.rows, language: .english) == onlyPurchases + moneyIn)
        let debit = try named([ids[1]])
        #expect(debit.notice?.ids == [ids[1]] && debit.notice?.guidance(for: debit.rows, language: .english) == onlyPurchases)

        // One the person lets count is decided, and one with a repayment or a cash entry counts nowhere anyway.
        #expect(try named(Set(ids), apart: true).notice == nil && named(Set(ids), topUp: true).notice == nil)

        // As the guidance says: for this payment alone, and then it isn't named any more.
        let moved = try await desk.store.switchCategory(ids: [ids[0]], to: "Own transfers")
        #expect(moved.followUp == nil && moved.changed.bankPayments == 1)
        #expect(try await phone.ledger.learned().isEmpty)
        #expect(try named(Set(ids)).notice?.ids == [ids[1]])
    }

    /// The same through the files: the income stays as the person sorted it until they put it into Own transfers.
    @Test func aWithdrawalSortedAsIncomeStaysAndIsNamed() async throws {
        let desk = try await Desk(), phone = desk.phone
        try await phone.choose("selling-things")
        let first = try await desk.give(PhoneTest.vrBank([("17.09.2025", "PayPal Europe", "PayPal Auszahlung", 2500)]))
        let id = try #require(first.results.first?.newIDs.first)
        try await phone.ledger.setCategory(id, category: "selling-things", source: .single)
        await desk.store.reloadAfterTransactionChange()
        let file = ImportFile(name: "sale.csv", data: Data("""
            Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Zugehöriger Transaktionscode
            14.09.2025,Fictional Buyer,Allgemeine Zahlung,EUR,"25,00","25,00",FICTIONAL-SALE,Credit,
            16.09.2025,,Von Nutzer eingeleitete Abbuchung,EUR,"-25,00","-25,00",FICTIONAL-OUT,Debit,

            """.utf8))
        let result = try await desk.give(file)
        #expect(result.paypalNotices == [PaypalNotice(kind: .mayCountTwice, ids: [id])])
        func row() throws -> Transaction { try #require(desk.store.dashboard?.transactions.first { $0.id == id }) }
        #expect(try row().categoryName == "Selling things" && row().incomeBuckets == ["Selling things"] && row().paypalMark == nil)
        #expect(try desk.store.rowActions(for: row()).contains(.changeCategory))

        _ = try await desk.store.switchCategory(ids: [id], to: "Own transfers")
        #expect(try row().incomeBuckets.isEmpty)
        #expect(desk.imports.banner?.paypalNotices.isEmpty == true)
    }

    @Test func theMissingMonthIsCoveredByOneZipButNotByTwoSeparateFiles() async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted([("15.02.2025", 35), ("16.02.2025", 44)])
        let first = paypal([("31.01.2025", -35)], name: "first.csv")
        let last = paypal([("15.03.2025", -55)], name: "last.csv")
        let separate = try await desk.give(first, last)
        #expect(separate.paypalNotices.isEmpty)
        let zip = ImportFile.zip([(first.name, first.data), (last.name, last.data)])
        let together = try await desk.give(zip)
        #expect(together.results.first?.added == 0)
        #expect(together.paypalNotices.first?.ids == [ids[0]])
        desk.imports.close()
        let repeated = try await desk.give(zip)
        #expect(repeated.paypalNotices.isEmpty)
    }

    @Test func instalmentsAndPartialBalanceAreNotWholePurchasesButFundingCanMatch() async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted([("15.07.2025", 30), ("15.08.2025", 30), ("15.09.2025", 30),
                                         ("16.09.2025", 50), ("17.09.2025", 60)])
        let result = try await desk.give(paypal([("15.07.2025", -90), ("16.09.2025", -80),
                                                 ("17.09.2025", -95), ("17.09.2025", 60)]))
        #expect(result.paypalNotices.map(\.kind) == [.pairs] && result.paypalNotices.first?.ids == [ids[4]])
    }

    @Test func theDateLimitsCurrencyAndTodayStillApplyInsideCoverage() async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted([("15.09.2025", 11), ("15.09.2025", 12), ("15.09.2025", 13),
                                         ("15.09.2025", 14), ("15.09.2025", 15), ("31.10.2025", 16)])
        // The first pair of purchases is 46 and 45 days before. The next pair is three and four days after.
        let euros = paypal([("31.07.2025", -11), ("01.08.2025", -12), ("18.09.2025", -13),
                            ("19.09.2025", -14), ("30.10.2025", -16)])
        let other = paypal([("15.09.2025", -15)], name: "other.csv", currency: "USD")
        let result = try await desk.give(euros, other)
        #expect(result.paypalNotices.first?.ids == [ids[1], ids[2]])
    }

    @Test func anOpenNoticeCombinesImportsAndSurvivesCashReceiptAndRetryUntilClose() async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted([("15.09.2025", 11), ("20.09.2025", 12)])
        let file = paypal([("15.09.2025", -11)])
        let first = try await desk.give(file)
        #expect(first.paypalNotices.first?.ids == [ids[0]])
        let again = try await desk.give(file)
        #expect(again.paypalNotices.first?.ids == [ids[0]])
        let second = try await desk.give(paypal([("20.09.2025", -12)], name: "later.csv"))
        #expect(second.paypalNotices.count == 1)
        #expect(second.paypalNotices.first?.ids == Set(ids))

        try await desk.phone.addCashEntry(CashEntryDraft(direction: .out, amount: 4, date: "2025-09-22", what: "Fictional stall"))
        desk.imports.show("Saved: cash spent.", success: true)
        await desk.store.reloadAfterTransactionChange()
        desk.timer.advance(by: .seconds(30))
        #expect(desk.imports.banner?.paypalNotices.first?.ids == Set(ids))
        desk.imports.showReceiptResult("Fictional receipt")
        #expect(desk.imports.banner?.paypalNotices.first?.ids == Set(ids))

        desk.phone.beforeRefresh = { throw CancellationError() }
        desk.imports.debugImport([paypal([("22.09.2025", -15)], name: "third.csv")])
        await desk.imports.importAndWait()
        desk.phone.beforeRefresh = nil
        try #require(desk.imports.canRetry)
        #expect(desk.imports.banner?.paypalNotices.first?.ids == Set(ids))
        await desk.imports.importAndWait()
        #expect(desk.imports.banner?.success == true)
        #expect(desk.imports.banner?.paypalNotices.first?.ids == Set(ids))
        desk.imports.close()
        #expect(desk.imports.banner == nil)
        let closed = try await desk.give(file)
        #expect(closed.paypalNotices.isEmpty)
    }

    @Test func onlyStillCountingPaymentsCarryOverAndTheLastCorrectionReleasesTheResult() async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted([("15.09.2025", 11), ("20.09.2025", 12)])
        try await desk.give(paypal([("15.09.2025", -11), ("20.09.2025", -12)]))
        _ = try await desk.store.switchCategory(ids: [ids[0]], to: "Own transfers")
        desk.imports.show("Saved: cash spent.", success: true)
        desk.timer.advance(by: .seconds(30))
        #expect(desk.imports.banner?.paypalNotices.first?.ids == [ids[1]])
        let last = try await desk.store.switchCategory(ids: [ids[1]], to: "Own transfers")
        #expect(desk.imports.banner?.paypalNotices.isEmpty == true)
        #expect(try await last.undo.perform() == .undone)
        desk.timer.advance(by: .seconds(30))
        #expect(desk.imports.banner?.paypalNotices.first?.ids == [ids[1]])
        _ = try await desk.store.switchCategory(ids: [ids[1]], to: "Own transfers")
        desk.timer.advance(by: .seconds(30))
        #expect(desk.imports.banner == nil)
    }

    @Test func removingThePaypalImportKeepsTheCountingDebitButDeletingTheStoreClearsIt() async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted([("15.09.2025", 11)])
        let file = try await desk.give(paypal([("15.09.2025", -11)]))
        let id = try #require(file.results.first?.attemptID)
        let plan = try await desk.phone.deletionPlan(id)
        try await desk.phone.deleteImport(id, plan: plan)
        await desk.store.reloadAfterTransactionChange()
        #expect(desk.imports.banner?.paypalNotices.first?.ids == Set(ids))
        let receipt = ReceiptDraft(date: "2025-09-15", shop: "Fictional Shop", total: 11, currency: "EUR", method: .card,
                                   categorySource: .none, rows: [], from: "text").receipt()
        try await desk.phone.ledger.addReceipt(receipt)
        _ = try await desk.phone.join(receipt: receipt, to: ids[0])
        #expect(try await desk.phone.receipt(joinedTo: ids[0])?.id == receipt.id)
        await desk.store.reloadAfterTransactionChange()
        desk.imports.showReceiptResult("Fictional receipt")
        #expect(desk.imports.banner?.paypalNotices.first?.ids == Set(ids))
        desk.imports.openPaypalNotice = desk.imports.banner?.paypalNotices.first
        desk.imports.storeDeleted()
        #expect(desk.imports.openPaypalNotice == nil)
        desk.imports.show("Saved: cash spent.", success: true)
        #expect(desk.imports.banner?.paypalNotices.isEmpty == true)
    }

    @Test(arguments: [false, true])
    func oneResultAcrossAFileQuestionKeepsTheOriginalComparison(closeFirst: Bool) async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted([("15.09.2025", 11), ("20.09.2025", 12)])
        try await desk.phone.saveLayout(ImportQuestionTests.german)
        desk.imports.debugImport([paypal([("15.09.2025", -11)]), ImportQuestionTests.open,
                                  paypal([("20.09.2025", -12)], name: "later.csv")])
        await desk.imports.importAndWait()
        #expect(desk.imports.banner?.paypalNotices.first?.ids == [ids[0]])
        if closeFirst { desk.imports.close() }
        try await desk.imports.confirmCurrency()
        let expected = closeFirst ? Set([ids[1]]) : Set(ids)
        #expect(desk.imports.banner?.paypalNotices.first?.ids == expected)
    }

    @Test func retryAfterSavingComparesWithTheLedgerBeforeTheSave() async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted([("15.09.2025", 11)])
        let file = paypal([("15.09.2025", -11)])
        desk.phone.beforeRefresh = { throw CancellationError() }
        desk.imports.debugImport([file])
        await desk.imports.importAndWait()
        desk.phone.beforeRefresh = nil
        try #require(desk.imports.canRetry)
        await desk.imports.importAndWait()
        #expect(desk.imports.banner?.results.first?.replayedAttempt == true)
        #expect(desk.imports.banner?.paypalNotices.first?.ids == Set(ids))
        desk.imports.close()
        let next = try await desk.give(file)
        #expect(next.paypalNotices.isEmpty)
    }

    @Test func transferCategoriesStayOutAndReceiptsAndRepaymentsDoNot() async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted((11...15).map { ("15.09.2025", $0) })
        let phone = desk.phone
        try await phone.ledger.setCategory(ids[0], category: CategoryCatalog.savings, source: .manual)
        try await phone.ledger.setCategory(ids[1], category: CategoryCatalog.ownTransfers, source: .single)
        let receipt = ReceiptDraft(date: "2025-09-15", shop: "Fictional Shop", total: 13, currency: "EUR", method: .card,
                                   categorySource: .none, rows: [], from: "text").receipt()
        try await phone.ledger.addReceipt(receipt)
        _ = try await phone.join(receipt: receipt, to: ids[2])
        let credit = try await desk.give(PhoneTest.vrBank([("16.09.2025", "Fictional Friend", "Share", 500)]))
        let payer = try #require(credit.results.first?.newIDs.first)
        _ = try await phone.setPayback(from: payer, to: ids[3], amount: 5)
        phone.setSubtractPaybacks(false)
        let result = try await desk.give(paypal((11...15).map { ("15.09.2025", -$0) }))
        #expect(result.paypalNotices == [PaypalNotice(kind: .mayCountTwice, ids: [ids[2], ids[3], ids[4]])])
        #expect(try await phone.receipt(joinedTo: ids[2])?.id == receipt.id)
        #expect(try await phone.payment(payer)?.paysBack?.first?.payment == ids[3])
    }
}
