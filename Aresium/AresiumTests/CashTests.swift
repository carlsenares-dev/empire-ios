import Foundation
import Testing
@testable import Aresium

@MainActor
struct CashTests {
    // MARK: helpers

    private static let chosen = ["groceries", "cash", "eating-out", "clothes", "salary", "selling-things"]

    private func phone(_ rows: [(String, String, String, Int)] = []) async throws -> PhoneBackend {
        let phone = try await PhoneTest.backend(chosen: Self.chosen)
        if !rows.isEmpty { _ = try await phone.importFiles([PhoneTest.vrBank(rows)]) }
        return phone
    }

    private func withdrawal(_ day: String, cents: Int = -10000) -> (String, String, String, Int) {
        (day, "Geldautomat Fiktivbank", "Bargeldauszahlung", cents)
    }

    private func cashReceipt(_ shop: String, date: String, total: Double, category: String? = "groceries") -> ReceiptDraft {
        ReceiptDraft(date: date, shop: shop, total: total, currency: "EUR", method: .cash, category: category,
                     categorySource: category == nil ? .none : .starter, rows: [shop], from: "text")
    }

    private func entry(_ direction: ReceiptDirection, _ amount: Double, _ date: String, _ what: String?,
                       category: String? = nil, paidFrom: String? = nil) -> CashEntryDraft {
        CashEntryDraft(direction: direction, amount: amount, date: date, what: what, category: category, paidFrom: paidFrom)
    }

    private func dashboard(_ phone: PhoneBackend) async throws -> Dashboard {
        try await phone.dashboard()
    }

    private func page(_ phone: PhoneBackend) async throws -> CashPage {
        CashPage(cash: try #require(try await phone.cash()))
    }

    // MARK: hand entries

    /// Spent and received entries are kept as receipts of kind manual: cash, their direction, no rows, never a bank
    /// payment, not even when a bank payment of the same amount and day comes in.
    @Test func paidFromListsTheLastThreeMonthsFirst() {
        func source(_ id: String, _ date: String) -> CashSource {
            CashSource(CashMovement(id: id, date: date, amount: 100, kind: .withdrawal, place: "Geldautomat Fiktivbank",
                                    category: "Cash withdrawals", paidFrom: nil, coveredBy: [], left: 100))
        }
        let sources = [source("oct", "2025-10-18"), source("aug", "2025-08-01"), source("jul", "2025-07-18"),
                       source("mar", "2025-03-18")]
        let groups = CashPage.split(sources, before: "2025-10-28", selected: nil)
        #expect(groups.recent.map(\.id) == ["oct", "aug"])                // 10 and 88 days back
        #expect(groups.older.map(\.id) == ["jul", "mar"])                 // 102 and 224 days back: behind "Show older"
        // A chosen older source stays in sight.
        #expect(CashPage.split(sources, before: "2025-10-28", selected: "mar").recent.map(\.id) == ["oct", "aug", "mar"])
    }

    /// A withdrawal the bank's text doesn't name, put under Cash withdrawals by hand: a later one, sorted by the taught
    /// name, pays for cash entries too when its line reads the same. The bank's own fee doesn't.
    @Test func aWithdrawalSortedByATaughtNamePaysForCash() async throws {
        let bank = "Fiktivbank Nebelwerth", line = "Auszahlung girocard Nebelwerth"
        let phone = try await phone([("02.05.2025", bank, line, -5000)])
        let first = try #require(try await phone.ledger.payments().first)
        try await phone.ledger.setCategory(first.id, category: "cash", source: .manual)
        let key = try #require(try await phone.engine.merchantKeys([first.sorting(raw: false)]).first)
        try await phone.ledger.remember([key: "cash"])
        _ = try await phone.importFiles([PhoneTest.vrBank([("02.10.2025", bank, line, -10000),
                                                           ("03.10.2025", bank, "Entgelt Kontoführung", -700)], name: "later.csv")])
        let later = try await phone.ledger.payments().filter { $0.id != first.id }
        try #require(later.count == 2 && later.allSatisfy { $0.category == "cash" && $0.categorySource == .learned })

        _ = try await phone.addCashEntry(entry(.out, 12, "2025-10-06", "Flohmarkt", category: "clothes"))
        #expect(try await phone.cashSources(onOrBefore: "2025-10-06").map(\.date) == ["2025-10-02", "2025-05-02"])
        #expect(try await dashboard(phone).byMonth["2025-10"]?.expense == 107, "the 12 came out of the 100")
    }

    @Test func handEntriesKeepTheirFieldsAndNeverJoined() async throws {
        let phone = try await phone()
        let spent = try await phone.addCashEntry(entry(.out, 12, "2025-10-06", " Flohmarkt ", category: "clothes"))
        let gift = try await phone.addCashEntry(entry(.in, 50, "2025-10-03", "Basar", category: "selling-things"))

        let storedSpent = try #require(try await phone.receipt(spent.id))
        #expect(storedSpent.kind == .manual && storedSpent.method == .cash && storedSpent.direction == .out)
        #expect(storedSpent.shop == "Flohmarkt" && storedSpent.total == "12.00" && storedSpent.currency == "EUR")
        #expect(storedSpent.rows.isEmpty && storedSpent.paymentID == nil && storedSpent.categorySource == .manual)
        let storedGift = try #require(try await phone.receipt(gift.id))
        #expect(storedGift.direction == .in && storedGift.kind == .manual && storedGift.paidFrom == nil)

        // A bank payment of the same amount and day changes nothing: entries are never matched or joined.
        _ = try await phone.importFiles([PhoneTest.vrBank([("06.10.2025", "Flohmarkt", "Kartenzahlung", -1200)])])
        #expect(try await phone.receipt(spent.id)?.paymentID == nil)
        #expect(phone.receiptQuestions.isEmpty)

        // Counted: the spent one in its category, the received one as income in its category.
        let dashboard = try await dashboard(phone)
        let spentRow = try #require(dashboard.transactions.first { $0.receiptId == spent.id })
        #expect(spentRow.amount == -12 && spentRow.categoryName == "Clothes")
        let giftRow = try #require(dashboard.transactions.first { $0.receiptId == gift.id })
        #expect(giftRow.amount == 50 && giftRow.incomeBuckets == ["Selling things"])
        #expect(dashboard.byMonth["2025-10"]?.income == 50)
        #expect(ReceiptRowWording.line(giftRow, language: .english) == "Cash received")
        #expect(ReceiptRowWording.line(spentRow, movement: dashboard.cash?.movements.first { $0.id == spent.id },
                                       language: .english) == "Cash, entered by hand")
    }

    /// The engine never gets a payment for a hand entry (it would drop it as joined), even if one were stored.
    @Test func aHandEntryNeverCarriesAPaymentToTheEngine() {
        var stored = entry(.out, 12, "2025-10-06", "Flohmarkt").receipt(id: "e1")
        stored.paymentID = "p1"
        let source = PhoneDashboard.source(stored, named: [:])
        #expect(source.paymentId == nil && source.kind == .manual && source.direction == .out)
        // Received cash is paid from nothing; card money neither.
        var received = entry(.in, 50, "2025-10-03", nil).receipt(id: "e2")
        received.paidFrom = "w1"
        #expect(PhoneDashboard.source(received, named: [:]).paidFrom == nil)
    }

    /// Add cash's window: spending categories for spent, income ones for received (one's own in both, Not sorted
    /// last); switching drops a category that does not fit and Paid from for received; Save keeps it, Edit updates it.
    @Test func theAddCashWindow() async throws {
        let phone = try await phone([withdrawal("02.10.2025")])
        let custom = try await phone.addCustom(named: "Fictional hobby", side: .spend)
        let window = CashEntryModel(phone: phone, today: try #require(ReceiptDay.date("2025-10-06")), language: .english)
        await window.load()
        let spendIDs = window.choices.map(\.id)
        #expect(spendIDs.contains("eating-out") && spendIDs.contains("cash") && spendIDs.contains(custom))
        #expect(!spendIDs.contains("salary") && spendIDs.last == .some(nil))
        #expect(window.missing == "Type the amount." && !window.canSave)
        #expect(window.hint == nil)                             // nothing typed yet: the greyed Save says it
        window.amountText = "abc"
        #expect(window.hint == "Type the amount." && !window.canSave)
        window.amountText = ""
        #expect(window.sources?.map(\.kind) == [.withdrawal] && window.paidFromName == "Automatic")

        window.category = "eating-out"
        window.paidFrom = try #require(window.sources?.first?.id)
        #expect(window.paidFromName == "Withdrawal of 2\u{a0}Oct")
        window.direction = .in
        #expect(window.category == nil && window.paidFrom == nil, "eating out is no income; received is paid from nothing")
        #expect(window.choices.map(\.id).contains("salary") && !window.choices.map(\.id).contains(custom))
        window.category = "selling-things"
        window.amountText = "50"
        window.what = "Basar"
        let saved = try #require(await window.save())
        #expect(saved.direction == .in && saved.category == "selling-things" && saved.total == "50.00")

        let edit = CashEntryModel(editing: saved, phone: phone, language: .english)
        await edit.load()
        #expect(edit.amountText == "50.00" && edit.what == "Basar" && edit.direction == .in)
        edit.amountText = "60,00"
        let updated = try #require(await edit.save())
        #expect(updated.id == saved.id && updated.created == saved.created)
        #expect(try await phone.receipt(saved.id)?.total == "60.00")
    }

    // MARK: Paid from

    @Test func editingOnlyTheDescriptionKeepsASourceThatMovedLater() async throws {
        let phone = try await phone()
        let gift = try await phone.addCashEntry(entry(.in, 50, "2025-10-03", "Fictional fair"))
        let spent = try await phone.addCashEntry(entry(.out, 12, "2025-10-05", "Fictional stall", paidFrom: gift.id))
        try await phone.updateCashEntry(gift.id, with: entry(.in, 50, "2025-10-08", "Fictional fair"))

        let edit = CashEntryModel(editing: try #require(try await phone.receipt(spent.id)), phone: phone)
        await edit.load()
        #expect(!edit.hasChanges && edit.paidFrom == gift.id)
        edit.what = "Fictional market"
        let saved = try #require(await edit.save())
        #expect(saved.shop == "Fictional market" && saved.paidFrom == gift.id)
        #expect(try await phone.receipt(spent.id)?.paidFrom == gift.id)
    }

    @Test func movingBeforeAKnownSourceResetsAddAndEdit() async throws {
        let phone = try await phone([withdrawal("05.10.2025")])
        let gift = try await phone.addCashEntry(entry(.in, 50, "2025-10-05", "Fictional fair"))
        let same = try #require(ReceiptDay.date("2025-10-05"))
        let before = try #require(ReceiptDay.date("2025-10-04"))
        let add = CashEntryModel(phone: phone, today: same)
        add.amountText = "12"
        await add.load()
        add.paidFrom = try #require(add.sources?.first { $0.kind == .withdrawal }?.id)
        add.date = before
        #expect(add.paidFrom == nil)
        let added = try #require(await add.save())
        #expect(added.paidFrom == nil)
        let spent = try await phone.addCashEntry(entry(.out, 10, "2025-10-06", "Fictional stall", paidFrom: gift.id))
        let edit = CashEntryModel(editing: spent, phone: phone)
        edit.date = before
        #expect(edit.draft()?.paidFrom == gift.id)
        edit.date = same
        await edit.load()
        #expect(edit.paidFrom == gift.id)
        edit.date = before
        await edit.loadSources()
        #expect(edit.paidFrom == nil)
        let saved = try #require(await edit.save())
        #expect(try await phone.receipt(saved.id)?.paidFrom == nil)
    }

    /// Paid from is kept and passed to the engine: the spending takes from that source, the withdrawal stays untouched;
    /// set back to automatic, the latest source before it pays.
    @Test func paidFromIsSavedAndPassed() async throws {
        let phone = try await phone([withdrawal("05.10.2025")])
        let gift = try await phone.addCashEntry(entry(.in, 50, "2025-10-03", "Basar", category: "selling-things"))
        let spent = try await phone.addCashEntry(entry(.out, 20, "2025-10-06", "Flohmarkt", category: "clothes",
                                                       paidFrom: gift.id))
        #expect(try await phone.receipt(spent.id)?.paidFrom == gift.id)
        let input = PhoneDashboard.input(payments: try await phone.ledger.payments(), list: try await phone.categories(),
                                         today: "2025-10-27", receipts: try await phone.receipts())
        #expect(input.receipts?.first { $0.id == spent.id }?.paidFrom == gift.id)

        var page = try await page(phone)
        let withdrawalID = try #require(page.cash.movements.first { $0.kind == .withdrawal }?.id)
        #expect(page.movement(spent.id)?.paidFrom == [gift.id])
        #expect(page.movement(gift.id)?.left == 30 && page.movement(withdrawalID)?.left == 100)
        #expect(CashWording.paidFrom(try #require(page.movement(spent.id)), in: page, language: .english)
                == "From the cash received on 3\u{a0}Oct")

        try await phone.setPaidFrom(spent.id, to: withdrawalID)
        page = try await self.page(phone)
        #expect(page.movement(spent.id)?.paidFrom == [withdrawalID] && page.movement(withdrawalID)?.left == 80)
        try await phone.setPaidFrom(spent.id, to: nil)
        #expect(try await phone.receipt(spent.id)?.paidFrom == nil)
        page = try await self.page(phone)
        #expect(page.movement(spent.id)?.paidFrom == [withdrawalID], "automatic: the latest source before it")

        // A card receipt has no Paid from.
        _ = try await phone.saveReceipt(ReceiptDraft(date: "2025-10-07", shop: "Fictional", total: 5, currency: "EUR",
                                                     method: .card, categorySource: .none, rows: [], from: "text"))
        let card = try #require(try await phone.receipts().first { $0.method == .card })
        try await phone.setPaidFrom(card.id, to: withdrawalID)
        #expect(try await phone.receipt(card.id)?.paidFrom == nil)
    }

    /// Deleting a gift: what was paid from it goes back to automatic, and the engine takes it from the withdrawal
    /// before it; the gift is gone from the page.
    @Test func deletingAGift() async throws {
        let phone = try await phone([withdrawal("02.10.2025")])
        let gift = try await phone.addCashEntry(entry(.in, 50, "2025-10-03", "Basar"))
        let spent = try await phone.addCashEntry(entry(.out, 20, "2025-10-06", "Flohmarkt", paidFrom: gift.id))
        #expect(try await page(phone).movement(spent.id)?.paidFrom == [gift.id])

        try await phone.deleteReceipt(gift.id)
        #expect(try await phone.receipt(spent.id)?.paidFrom == nil)
        let page = try await page(phone)
        #expect(page.movement(gift.id) == nil)
        let withdrawal = try #require(page.cash.movements.first { $0.kind == .withdrawal })
        #expect(page.movement(spent.id)?.paidFrom == [withdrawal.id] && withdrawal.left == 80)
        // The withdrawal's category shows the part taken as accounted for, now by the entry.
        let covered = try #require(try await dashboard(phone).transactions.first { $0.coveredBy != nil })
        #expect(covered.coveredBy == [spent.id] && covered.amount == 20)
        #expect(ReceiptRowWording.title(covered, language: .english) == "Accounted for")
        #expect(ReceiptRowWording.line(covered, language: .german) == "Dort gezählt, wo es ausgegeben wurde")
    }

    // MARK: the Cash page

    /// Two months: September a withdrawal and a cash receipt; October a gift, a withdrawal, an entry paid from the gift
    /// and a receipt the withdrawal pays. The page's numbers and movements are the engine's.
    @Test func theCashPageOverTwoMonths() async throws {
        let phone = try await phone([withdrawal("02.09.2025"), withdrawal("05.10.2025")])
        let september = try await phone.saveReceipt(cashReceipt("Fictional Market", date: "2025-09-05", total: 30))
        #expect(september == .cash)
        let gift = try await phone.addCashEntry(entry(.in, 50, "2025-10-03", "Basar", category: "selling-things"))
        let flea = try await phone.addCashEntry(entry(.out, 20, "2025-10-06", "Flohmarkt", category: "clothes",
                                                      paidFrom: gift.id))
        _ = try await phone.saveReceipt(cashReceipt("Cafe Fiktiva", date: "2025-10-08", total: 25, category: "eating-out"))

        let dashboard = try await dashboard(phone)
        let page = CashPage(cash: try #require(dashboard.cash))
        #expect(page.monthKeys == ["2025-10", "2025-09"])
        #expect(page.month("2025-09") == CashMonth(withdrawn: 100, received: 0, spent: 30, unaccounted: 70))
        #expect(CashMonth(withdrawn: 100, received: 0, spent: 30, unaccounted: 70).showsBreakdown)
        #expect(!CashMonth(withdrawn: 100, received: 0, spent: 0, unaccounted: 100).showsBreakdown,
                "only withdrawn: the three figures would restate the big one")
        #expect(CashMonth(withdrawn: 100, received: 0, spent: 0, unaccounted: 40).showsBreakdown,
                "a later month's receipt covers part of the withdrawal: the figure is not the withdrawn amount")
        #expect(CashMonth(withdrawn: 100, received: 0, spent: 0, unaccounted: 0).showsBreakdown,
                "a later month's receipts cover all of it")
        #expect(page.month("2025-10") == CashMonth(withdrawn: 100, received: 50, spent: 45, unaccounted: 75))
        #expect(page.month("2025-08") == .none)

        let october = page.movements(in: "2025-10")
        #expect(october.map(\.kind) == [.receipt, .manual, .withdrawal, .received], "newest first")
        #expect(october.map(\.amount) == [-25, -20, 100, 50], "from the wallet's side")
        #expect(october.first { $0.kind == .received }?.left == 30)
        #expect(october.first { $0.kind == .withdrawal }?.left == 75)
        let cafe = try #require(october.first)
        #expect(CashWording.paidFrom(cafe, in: page, language: .english) == "From the withdrawal of 5\u{a0}Oct")
        #expect(CashWording.paidFrom(cafe, in: page, language: .german) == "Aus der Abhebung vom 5.\u{a0}Okt.")
        #expect(page.movement(flea.id)?.category == "Clothes")
        // Withdrawals are marked on the dashboard; the page counts in no total (the gift is income once, as such).
        #expect(dashboard.transactions.filter { $0.cashWithdrawal == true }.count == 2)
        #expect(dashboard.byMonth["2025-10"]?.income == 50)

        // Paid from's choices on the 6th: the sources on or before it, newest first.
        #expect(page.sources(onOrBefore: "2025-10-06").map(\.kind) == [.withdrawal, .received, .withdrawal])
        #expect(page.sources(onOrBefore: "2025-10-04", besides: gift.id).map(\.date) == ["2025-09-02"])
    }

    /// The Overview's line is the engine's sum of every month in whole cents: €0.10 and €0.20 are €0.30, not a bit more.
    @Test func theOverviewsCashIsTheEnginesSum() async throws {
        let phone = try await phone([withdrawal("02.08.2025", cents: -1_037), withdrawal("02.09.2025", cents: -2_024),
                                     withdrawal("02.10.2025", cents: -3_062)])
        for (amount, day) in [(10.27, "2025-08-03"), (20.04, "2025-09-03"), (30.62, "2025-10-03")] {
            _ = try await phone.addCashEntry(entry(.out, amount, day, "Flohmarkt", category: "clothes"))
        }
        let store = DashboardStore(phone: phone)
        await store.reload()
        let cash = try #require(store.dashboard?.cash)
        #expect(cash.months.mapValues(\.unaccounted) == ["2025-08": 0.1, "2025-09": 0.2, "2025-10": 0])
        #expect(store.cashUnaccounted(.overview) == 0.3)
        #expect(store.cashUnaccounted(.month("2025-09")) == 0.2 && store.cashUnaccounted(.month("2025-07")) == 0)
        #expect(CashRowWording.line(unaccounted: store.cashUnaccounted(.overview), language: .english) == "€0.30 without receipts")
    }

    @Test func withoutCashNothingIsUnaccounted() async throws {
        let phone = try await phone([("02.10.2025", "Fiktiv Laden", "Einkauf", -1_000)])
        let store = DashboardStore(phone: phone)
        await store.reload()
        #expect(store.dashboard?.transactions.count == 1 && !store.hasCash)
        #expect(store.cashUnaccounted(.overview) == 0 && store.cashUnaccounted(.month("2025-10")) == 0)
    }

    @Test func theCashWordsInBothLanguages() {
        func nbsp(_ text: String) -> String { text.replacingOccurrences(of: "\u{00A0}", with: " ") }
        #expect(CashWording.kind(.withdrawal, language: .english) == "Withdrawal")
        #expect(CashWording.line(.withdrawal, category: "Cash withdrawals", language: .english) == "Withdrawal",
                "a withdrawal's kind and category say the same: one word")
        #expect(CashWording.line(.manual, category: "Clothes", language: .english) == "Clothes")
        #expect(CashWording.kind(.received, language: .german) == "Erhalten")
        #expect(CashWording.kind(.manual, language: .german) == "Eintrag")
        #expect(CashWording.unaccounted(.english) == "Withdrawals without a receipt or cash entry.")
        #expect(CashWording.unaccounted(.german) == "Abhebungen ohne Beleg oder Bargeldeintrag.")
        #expect(nbsp(CashWording.left(30, language: .german)) == "30,00 € übrig")
        #expect(CashWording.left(30, language: .english) == "€30.00 left")
        #expect(CashRowWording.line(unaccounted: 75, language: .english) == "€75.00 without receipts")
        #expect(nbsp(CashRowWording.line(unaccounted: 75, language: .german)) == "75,00 € ohne Belege")
        #expect(CashRowWording.line(unaccounted: 0, language: .english) == "Withdrawals, cash received and spent")
        #expect(CashRowWording.monthLine(CashMonth(withdrawn: 100, received: 0, spent: 30, unaccounted: 70),
                                         language: .english) == "Withdrawn €100.00, spent €30.00, €70.00 without receipts")
        let empty = CashPage(cash: CashView(months: [:], unaccounted: 0, movements: []))
        let alone = CashMovement(id: "r", date: "2025-10-08", amount: -5, kind: .receipt, place: "", category: "Uncategorised",
                                 paidFrom: [], coveredBy: nil, left: nil)
        #expect(CashWording.paidFrom(alone, in: empty, language: .english) == "From cash not recorded here")
        #expect(CashWording.title(alone, language: .english) == "Receipt")
        #expect(CashWording.choice(nil, language: .german) == "Automatisch")
    }

    // MARK: names

    /// "Cash" / "Bargeld" is the page, so one's own category may not take it (in either language, any case); the
    /// withdrawals' category is named by the engine.
    @Test func theNameCheckRefusesCash() async throws {
        let phone = try await phone()
        for language in [AppLanguage.english, .german] {
            let list = try await phone.categories(language: language)
            for name in ["Cash", "bargeld", "BARGELD", "Cash withdrawals", "Abhebungen"] {
                #expect(throws: LedgerError.nameTaken) { try list.checkedName(name) }
            }
            #expect(try list.checkedName("Cash box") == "Cash box")
        }
        await #expect(throws: LedgerError.nameTaken) { try await phone.addCustom(named: "Bargeld", side: .spend) }
        let list = try await phone.categories(language: .german)
        #expect(list.name(of: "cash") == "Abhebungen")
        #expect(try await phone.categories(language: .english).name(of: "cash") == "Cash withdrawals")
    }

    // MARK: only cash

    /// Cash entered by hand into a store without bank payments is data: the dashboard shows (not "No data yet") and
    /// builds from the entry alone, with the Cash page.
    @Test func onlyCashShowsTheDashboard() async throws {
        let phone = try await phone()
        let records = { phone.summary.payments + phone.summary.receipts }
        #expect(MainScreen.choose(tour: nil, storeShown: true, phoneRecords: records()) == .firstScreen)
        _ = try await phone.addCashEntry(entry(.out, 6.5, "2025-10-20", "Eis", category: "eating-out"))
        #expect(MainScreen.choose(tour: nil, storeShown: true, phoneRecords: records()) == .dashboard)
        let dashboard = try await dashboard(phone)
        #expect(dashboard.byMonth["2025-10"]?.expense == 6.5)
        #expect(dashboard.cash?.movements.map(\.kind) == [.manual])
        #expect(dashboard.cash?.movements.first?.paidFrom == [])
    }
}

extension CashTests {
    @Test func omittedWithdrawalRemainsAPreferenceAndCannotBeChosenAgain() async throws {
        let phone = try await phone([withdrawal("01.10.2025")])
        let record = try #require(try await phone.ledger.importRecords().first)
        let source = try #require(try await phone.cashSources(onOrBefore: "2025-10-04").first?.id)
        let draft = entry(.out, 20, "2025-10-04", "Fictional purchase", paidFrom: source)
        let saved = try await phone.addCashEntry(draft)
        #expect(try await page(phone).movement(saved.id)?.paidFrom == [source])
        try await phone.setImportLeftOut(record.id, to: true)
        #expect(try await phone.cashSources(onOrBefore: "2025-10-04").isEmpty)
        await #expect(throws: LedgerError.notFound) { try await phone.addCashEntry(draft) }
        let edited = entry(.out, 21, "2025-10-04", "Fictional purchase edited", paidFrom: source)
        _ = try await phone.updateCashEntry(saved.id, with: edited)
        #expect(try await phone.receipt(saved.id)?.paidFrom == source)
        #expect(try await page(phone).movement(saved.id)?.paidFrom?.contains(source) != true)
        #expect(try await dashboard(phone).total.expense == 21)
        try await phone.setImportLeftOut(record.id, to: false)
        #expect(try await page(phone).movement(saved.id)?.paidFrom == [source])
    }
}
