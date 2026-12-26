import Foundation
import Testing
@testable import Aresium

/// Payments left unsorted on purpose, for the tests: made-up names no built-in rule knows, and the calls quick sort makes.
@MainActor
enum LeftUnsorted {
    static let shop = "Fiktiv Laden"
    static let kiosk = "Fiktiv Kiosk"

    static let rows: [(String, String, String, Int)] = [
        ("02.09.2025", shop, "Einkauf September", -1_000),
        ("02.10.2025", shop, "Einkauf Oktober", -2_000),
        ("05.10.2025", kiosk, "Einkauf", -500),
    ]

    static func imported(_ rows: [(String, String, String, Int)] = rows, chosen: [String] = ["groceries", "household"],
                         defaults: UserDefaults? = nil) async throws -> (PhoneBackend, DashboardStore) {
        let phone = try await PhoneCountingTests.backend(chosen: chosen, defaults: defaults)
        _ = try await phone.importFiles([PhoneTest.vrBank(rows)])
        let store = DashboardStore(phone: phone)
        await store.reload()
        try #require(store.error == nil)
        return (phone, store)
    }

    static func ids(_ name: String, in phone: PhoneBackend) async throws -> Set<String> {
        Set(try await phone.ledger.allStoredPayments().filter { $0.counterparty == name }.map(\.id))
    }

    static func payment(_ text: String, in phone: PhoneBackend) async throws -> LedgerPayment {
        try #require(try await phone.ledger.allStoredPayments().first { $0.text.contains(text) }, "\(text)")
    }

    /// Leaves this name's payments unsorted, through the call the button makes.
    @discardableResult
    static func leave(_ name: String, in phone: PhoneBackend, _ store: DashboardStore) async throws -> Set<String> {
        let ids = try await ids(name, in: phone)
        _ = try await store.leaveUnsorted(ids: ids)
        #expect(try await sources(ids, in: phone) == [.left])
        return ids
    }

    static func sources(_ ids: Set<String>, in phone: PhoneBackend) async throws -> Set<CategorySource> {
        let rows = try await phone.ledger.allStoredPayments().filter { ids.contains($0.id) }
        #expect(rows.count == ids.count)
        #expect(rows.allSatisfy { ($0.category == nil) == CategorySource.isUnsorted($0.categorySource) })
        return Set(rows.map(\.categorySource))
    }

    static func name(_ id: String, _ phone: PhoneBackend) async throws -> String {
        try #require(try await phone.categories().name(of: id))
    }
}

/// What keeps "left unsorted" and what ends it, through the real store and engine.
@MainActor
@Suite(.serialized)
struct LeaveUnsortedTests {
    private typealias L = LeftUnsorted

    // MARK: it stays

    enum Change: CaseIterable {
        case newImport, sameFileAgain, newRules, ownName, nameForTheShop, categoryAdded, defaultTicked, categoryRenamed,
             categoryDeleted, anotherNameSorted, importLeftOutAndBack
    }

    @Test(arguments: Change.allCases) func whatLeavesItUnsortedKeepsIt(_ change: Change) async throws {
        let defaults = PhoneTest.defaults()
        let (phone, store) = try await L.imported(defaults: defaults)
        let left = try await L.leave(L.shop, in: phone, store)
        let first = try #require(left.sorted().first)
        switch change {
        case .newImport:
            _ = try await phone.importFiles([PhoneTest.vrBank([("20.10.2025", L.shop, "Einkauf neu", -300)], name: "next.csv")])
            let newcomer = try await L.payment("Einkauf neu", in: phone)
            #expect(newcomer.category == nil && newcomer.categorySource == .none, "only the payments on the card were left")
            await store.reload()
            #expect(store.quickSortGroups.contains { $0.ids == [newcomer.id] }, "the next one comes up again")
        case .sameFileAgain:
            #expect(try await phone.importFiles([PhoneTest.vrBank(L.rows)]).first?.added == 0)
        case .newRules:
            let updated = PhoneBackend(ledger: phone.ledger, engine: phone.engine, defaults: defaults,
                                       engineVersion: { "new-bundle" })
            updated.today = phone.today
            try await updated.load()
            #expect(defaults.string(forKey: PhoneBackend.learnedVersionKey) == "new-bundle", "sorted again")
        case .ownName:
            _ = try await phone.rename(id: first, name: "Fiktiver Hofladen", scope: .payment)
        case .nameForTheShop:
            _ = try await store.rename(ids: [first], to: "Fiktiver Hofladen", scope: .shops)
        case .categoryAdded:
            _ = try await phone.useCategory(named: "Fiktives", side: .spend)
        case .defaultTicked:
            try await phone.choose("clothes")
        case .categoryRenamed:
            try await phone.rename("household", to: "Rund ums Haus")
        case .categoryDeleted:
            let kiosk = try #require(try await L.ids(L.kiosk, in: phone).first)
            _ = try await phone.switchCategory(id: kiosk, to: try await L.name("household", phone))
            try await phone.unchoose("household", moveTo: nil)
            #expect(try await L.sources([kiosk], in: phone) == [.none], "a category taken away leaves nothing behind")
        case .anotherNameSorted:
            _ = try await store.switchCategory(ids: try await L.ids(L.kiosk, in: phone), to: try await L.name("household", phone),
                                               learnImmediately: true)
        case .importLeftOutAndBack:
            let file = try #require(try await phone.export().imports.first)
            try await phone.setImportLeftOut(file.id, to: true)
            #expect(try await L.sources(left, in: phone) == [.left])
            try await phone.setImportLeftOut(file.id, to: false)
        }
        try await phone.sort()
        #expect(try await L.sources(left, in: phone) == [.left])
        await store.reload()
        #expect(store.quickSortGroups.allSatisfy { $0.ids.isDisjoint(with: left) }, "it doesn't come up again")
    }

    // MARK: it ends with a category

    enum Ending: CaseIterable { case byHand, inASelection, withTheOthersOfItsShop, learnedRule }

    @Test(arguments: Ending.allCases) func aCategoryEndsIt(_ ending: Ending) async throws {
        let (phone, store) = try await L.imported()
        let household = try await L.name("household", phone)
        var left = try await L.leave(L.shop, in: phone, store)
        switch ending {
        case .byHand:
            left = [try #require(left.first)]
            _ = try await phone.switchCategory(id: try #require(left.first), to: household)
        case .inASelection:
            _ = try await store.switchCategory(ids: left, to: household, span: .allMonths, learnImmediately: true)
        case .withTheOthersOfItsShop:
            let one = try #require(left.first)
            let answered = try await store.switchCategory(ids: [one], to: household)
            let question = try #require(answered.followUp, "the shop's other payment is asked about as before")
            #expect(question.unsortedCount == 1)
            _ = try await question.apply()
        case .learnedRule:
            _ = try await phone.importFiles([PhoneTest.vrBank([("20.10.2025", L.shop, "Einkauf neu", -300)], name: "next.csv")])
            await store.reload()
            let newcomer = try await L.payment("Einkauf neu", in: phone)
            _ = try await store.switchCategory(ids: [newcomer.id], to: household, learnImmediately: true)
            #expect(try await L.sources(left, in: phone) == [.left])
            _ = try await phone.importFiles([PhoneTest.vrBank([("21.10.2025", L.kiosk, "Einkauf spät", -100)], name: "later.csv")])
        }
        let sorted = try await phone.ledger.allStoredPayments().filter { left.contains($0.id) }
        #expect(sorted.allSatisfy { $0.category == "household" && !CategorySource.isUnsorted($0.categorySource) })
        // Taking the category away again leaves it to sort, not left unsorted.
        try await phone.unchoose("household", moveTo: nil)
        #expect(try await L.sources(left, in: phone) == [.none])
        await store.reload()
        #expect(store.quickSortGroups.contains { !$0.ids.isDisjoint(with: left) }, "it comes up again")
    }

    @Test func aCategoryTickedLaterEndsIt() async throws {
        let (phone, store) = try await L.imported([("02.10.2025", "FLORIN Supermarkt", "FLORIN Supermarkt", -2_000)], chosen: ["household"])
        let left = try await L.leave("FLORIN Supermarkt", in: phone, store)
        try await phone.choose("groceries")
        #expect(try await L.sources(left, in: phone) == [.starter])
        #expect(try await phone.ledger.payments().first?.category == "groceries")
        try await phone.unchoose("groceries", moveTo: nil)
        #expect(try await L.sources(left, in: phone) == [.none])
    }

    /// The bank's lines of PayPal purchases become own transfers once PayPal's own file is there.
    private static let paypalFile = ImportFile(name: "fictional-paypal.csv", data: Data("""
    Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben
    01.09.2025,Fiktiv Stream,Allgemeine Zahlung,EUR,"-9,99","-9,99",FICTIONAL-SUB-9,Debit
    01.09.2025,Fiktiv Stream,Bankgutschrift auf PayPal-Konto,EUR,"9,99","9,99",FICTIONAL-FUND-9,Credit
    01.10.2025,Fiktiv Stream,Allgemeine Zahlung,EUR,"-9,99","-9,99",FICTIONAL-SUB-10,Debit
    01.10.2025,Fiktiv Stream,Bankgutschrift auf PayPal-Konto,EUR,"9,99","9,99",FICTIONAL-FUND-10,Credit
    """.utf8))
    private static let paypalLines = [
        ("02.09.2025", "PayPal Europe S.a.r.l. et Cie S.C.A", "PP.1002.PP . Ihr Einkauf bei Fiktiv Stream", -999),
        ("02.10.2025", "PayPal Europe S.a.r.l. et Cie S.C.A", "PP.1003.PP . Ihr Einkauf bei Fiktiv Stream", -999),
    ]

    @Test func anOwnTransferEndsIt() async throws {
        let (phone, store) = try await L.imported(Self.paypalLines)
        let left = try await L.leave(Self.paypalLines[0].1, in: phone, store)
        _ = try await phone.importFiles([Self.paypalFile])
        #expect(try await L.sources(left, in: phone) == [.structural])
        #expect(try await phone.ledger.allStoredPayments().filter { left.contains($0.id) }
            .allSatisfy { $0.category == CategoryCatalog.ownTransfers })
    }

    /// PayPal's file left out: its bank lines show as Not sorted though stored as own transfers, and can be left so.
    @Test func paypalLinesShownUnsortedCanBeLeft() async throws {
        let (phone, store) = try await L.imported(Self.paypalLines)
        _ = try await phone.importFiles([Self.paypalFile])
        let ids = try await L.ids(Self.paypalLines[0].1, in: phone)
        let file = try #require(try await phone.export().imports.first { $0.fileName == Self.paypalFile.name })
        try await phone.setImportLeftOut(file.id, to: true)
        await store.reload()
        let before = try await phone.export()
        #expect(before.payments.filter { ids.contains($0.id) }.allSatisfy { $0.categorySource == .structural })
        await #expect(throws: BatchChangeError.changed) { try await phone.leaveUnsorted(ids: ids) }
        #expect(try await phone.export() == before)

        let result = try await store.leaveUnsorted(ids: ids)
        #expect(result.changed.total == 2)
        #expect(try await L.sources(ids, in: phone) == [.left])
        #expect(store.quickSortGroups.allSatisfy { $0.ids.isDisjoint(with: ids) })
        #expect(try await result.undo.perform() == .undone)
        #expect(try await phone.export() == before)

        _ = try await store.leaveUnsorted(ids: ids)
        try await phone.sort()
        #expect(try await L.sources(ids, in: phone) == [.left])
        try await phone.setImportLeftOut(file.id, to: false)
        try await phone.sort()
        #expect(try await L.sources(ids, in: phone) == [.structural], "own transfers again")
    }

    // MARK: receipts and cash

    private func draft(_ category: String? = nil, total: Double = 27.65, method: ReceiptMethod = .card,
                       date: String = "2025-10-26") -> ReceiptDraft {
        ReceiptDraft(date: date, shop: "Fiktiv Glas", total: total, currency: "EUR", method: method,
                     category: category, categorySource: category == nil ? .none : .starter, rows: [], from: "text")
    }
    private let booking = ("27.10.2025", "Fiktiv Glas", "Kartenzahlung", -2_765)

    private func receipt(_ phone: PhoneBackend) async throws -> LedgerReceipt { try #require(try await phone.ledger.receipts().first) }

    @Test func aLeftReceiptBringsItToItsPayment() async throws {
        let (phone, store) = try await L.imported()
        _ = try await phone.saveReceipt(draft())
        await store.reload()
        let waiting = try await receipt(phone)
        let result = try await store.leaveUnsorted(ids: [waiting.id])
        #expect(result.changed == BatchCounts(receipts: 1))
        #expect(try await receipt(phone).categorySource == .left)
        _ = try await phone.importFiles([PhoneTest.vrBank([booking], name: "booking.csv")])
        let joined = try await receipt(phone)
        let payment = try #require(joined.paymentID)
        #expect(try await L.sources([payment], in: phone) == [.left], "the payment stands for the receipt now")
        await store.reload()
        #expect(store.quickSortGroups.allSatisfy { !$0.ids.contains(payment) })
        try await phone.unjoin(receipt: joined.id)
        #expect(try await L.sources([payment], in: phone) == [.none], "nobody left the payment itself")
        #expect(try await receipt(phone).categorySource == .left)
        await store.reload()
        #expect(store.quickSortGroups.contains { $0.ids == [payment] }, "it comes up again")
        #expect(store.quickSortGroups.allSatisfy { !$0.ids.contains(joined.id) }, "the receipt doesn't")
    }

    enum Parting: CaseIterable { case unjoined, receiptDeleted, amountCorrected, dateCorrected }

    /// Whichever way a receipt and its payment part: the mark goes with the receipt that has it, and a payment left on its
    /// own keeps it.
    @Test(arguments: Parting.allCases, [true, false]) func partingTakesOnlyTheReceiptsMark(_ parting: Parting, receiptLeft: Bool) async throws {
        let (phone, store) = try await L.imported(receiptLeft ? L.rows : [booking])
        if receiptLeft {
            _ = try await phone.saveReceipt(draft())
            await store.reload()
            _ = try await store.leaveUnsorted(ids: [try await receipt(phone).id])
            _ = try await phone.importFiles([PhoneTest.vrBank([booking], name: "booking.csv")])
        } else {
            try await L.leave(booking.1, in: phone, store)
            _ = try await phone.saveReceipt(draft())
        }
        let joined = try await receipt(phone), payment = try #require(joined.paymentID)
        #expect(joined.categorySource == (receiptLeft ? .left : .none))
        #expect(try await L.sources([payment], in: phone) == [.left])
        switch parting {
        case .unjoined: try await phone.unjoin(receipt: joined.id)
        case .receiptDeleted: try await phone.deleteReceipt(joined.id)
        case .amountCorrected: _ = try await phone.updateReceipt(joined.id, with: draft(total: 31.20))
        case .dateCorrected: _ = try await phone.updateReceipt(joined.id, with: draft(date: "2025-08-01"))
        }
        #expect(try await L.sources([payment], in: phone) == [receiptLeft ? .none : .left])
        let parted = try await phone.ledger.receipts()
        #expect(parted.count == (parting == .receiptDeleted ? 0 : 1))
        #expect(parted.allSatisfy { $0.paymentID == nil && $0.categorySource == joined.categorySource }, "the receipt keeps its own")
        await store.reload()
        #expect(store.quickSortGroups.contains { $0.ids == [payment] } == receiptLeft)
    }

    /// A left receipt gets a category, whichever way, and its payment no longer has the mark that came with the receipt: not
    /// while they are joined, and not once they part. The bank's name is another one, so nothing learned sorts the payment.
    @Test(arguments: Giving.allCases, Parting.allCases)
    func aLeftReceiptsCategoryEndsItForItsPayment(_ giving: Giving, _ parting: Parting) async throws {
        typealias F = LeaveUnsortedFixture
        let shop = "Fiktiv Glas"
        var waiting = F.receipt(shop: shop).receipt(id: "r1")
        waiting.categorySource = .left
        let (phone, store) = try await F.setup([F.payment("p1", "Fiktiv Keramik", amount: "-20.00")], receipts: [waiting])
        _ = try await phone.join(receipt: try #require(try await phone.receipt("r1")), to: "p1")
        try #require(try await phone.receipt("r1")?.paymentID == "p1")
        try #require(try await L.sources(["p1"], in: phone) == [.left])

        var edited = F.receipt(shop: shop, category: "household", source: .manual)
        switch giving {
        case .onItsPage: try await phone.setReceiptCategory("r1", to: "household")
        case .inItsEditWindow: _ = try await phone.updateReceipt("r1", with: edited)
        case .inASelection: _ = try await phone.switchCategory(ids: ["r1"], to: try await L.name("household", phone))
        }
        #expect(try await phone.receipt("r1")?.category == "household")
        #expect(try await phone.receipt("r1")?.paymentID == "p1")
        #expect(try await L.sources(["p1"], in: phone) == [.none], "at once")

        switch parting {
        case .unjoined: try await phone.unjoin(receipt: "r1")
        case .receiptDeleted: try await phone.deleteReceipt("r1")
        case .amountCorrected:
            edited.total = 31.20
            _ = try await phone.updateReceipt("r1", with: edited)
        case .dateCorrected:
            edited.date = "2025-08-01"
            _ = try await phone.updateReceipt("r1", with: edited)
        }
        #expect(try await phone.receipt("r1")?.paymentID == nil)
        #expect(try await L.sources(["p1"], in: phone) == [.none])
        await store.reload()
        #expect(store.quickSortGroups.contains { $0.ids == ["p1"] }, "it comes up again")
    }

    enum Giving: CaseIterable { case onItsPage, inItsEditWindow, inASelection }

    /// A category that a joined receipt gets later, one that wasn't left itself, stays the receipt's own: the payment, left on
    /// its own or never left, is as before until the next sort, which treats both alike.
    @Test(arguments: [true, false]) func aReceiptsLaterCategoryTreatsALeftPaymentAsAnyOther(onItsPage: Bool) async throws {
        var ends: [String?] = []
        for leaves in [true, false] {
            let (phone, store) = try await L.imported([booking])
            let ids = try await L.ids(booking.1, in: phone)
            if leaves { try await L.leave(booking.1, in: phone, store) }
            _ = try await phone.saveReceipt(draft())
            let joined = try await receipt(phone)
            try #require(joined.paymentID == ids.first)
            if onItsPage { try await phone.setReceiptCategory(joined.id, to: "household") }
            else { _ = try await phone.updateReceipt(joined.id, with: draft("household")) }
            #expect(try await receipt(phone).category == "household")
            #expect(try await L.sources(ids, in: phone) == [leaves ? .left : .none])
            try await phone.sort()
            ends.append(try await phone.ledger.allStoredPayments().first?.category)
        }
        #expect(ends.count == 2 && ends.first == ends.last)
    }

    @Test(arguments: [nil, "household"]) func aReceiptJoinsALeftPayment(category: String?) async throws {
        let (phone, store) = try await L.imported([booking])
        let left = try await L.leave(booking.1, in: phone, store)
        _ = try await phone.saveReceipt(draft(category))
        let joined = try await receipt(phone)
        try #require(joined.paymentID == left.first)
        #expect(try await L.sources(left, in: phone) == [category == nil ? .left : .receipt])
        try await phone.unjoin(receipt: joined.id)
        #expect(try await L.sources(left, in: phone) == [category == nil ? .left : .none])
    }

    @Test func aReceiptKeepsItWhileItHasNoCategory() async throws {
        let (phone, store) = try await L.imported()
        _ = try await phone.saveReceipt(draft(method: .cash))
        await store.reload()
        let id = try await receipt(phone).id
        _ = try await store.leaveUnsorted(ids: [id])
        _ = try await phone.updateReceipt(id, with: draft(total: 31.20, method: .cash))
        let corrected = try await receipt(phone)
        #expect(corrected.total == "31.20" && corrected.categorySource == .left, "another amount")
        try await phone.setReceiptCategory(id, to: nil)
        #expect(try await receipt(phone).categorySource == .left)
        try await phone.setReceiptCategory(id, to: "household")
        #expect(try await receipt(phone).categorySource == .manual)
        try await phone.setReceiptCategory(id, to: nil)
        #expect(try await receipt(phone).categorySource == .none, "taken away: to sort again")
    }

    @Test func aCashEntryKeepsItWhileItHasNoCategory() async throws {
        let (phone, store) = try await L.imported()
        func entry(_ amount: Double, _ what: String, _ category: String? = nil) -> CashEntryDraft {
            CashEntryDraft(direction: .out, amount: amount, date: "2025-10-12", what: what, category: category)
        }
        let id = try await phone.addCashEntry(entry(5, "Basar")).id
        await store.reload()
        #expect(try await store.leaveUnsorted(ids: [id]).changed == BatchCounts(cashEntries: 1))
        #expect(try await phone.updateCashEntry(id, with: entry(7, "Flohmarkt")).categorySource == .left)
        let kept = try await receipt(phone)
        #expect(kept.shop == "Flohmarkt" && kept.total == "7.00" && kept.categorySource == .left)
        #expect(try await phone.updateCashEntry(id, with: entry(7, "Flohmarkt", "household")).categorySource == .manual)
        #expect(try await phone.updateCashEntry(id, with: entry(7, "Flohmarkt")).categorySource == .none)
        #expect(try await receipt(phone).categorySource == .none)
    }

    // MARK: imports and backups

    enum Copies: CaseIterable { case copyLeft, keptLeft, keptSorted }

    @Test(arguments: Copies.allCases) func mergingTwoCopies(_ copies: Copies) async throws {
        typealias F = HomeCurrencyTestData
        let phone = try await PhoneCountingTests.backend(chosen: ["household"])
        let first = try await F.add([F.row("market-card", "-25.00", "EUR", text: "Orchard market card")], to: phone,
                                    as: "card.csv", home: .euro)
        let second = try await F.add([F.row("market-table", "-25.00", "EUR", text: "Orchard produce order")], to: phone,
                                     as: "table.csv", order: 2, home: .euro)
        try #require(second.marked == 1)
        let kept = try #require(first.newIDs.first), copy = try #require(second.newIDs.first)
        try await phone.refresh()
        _ = try await phone.leaveUnsorted(ids: [copies == .keptLeft ? kept : copy])
        if copies == .keptSorted { _ = try await phone.switchCategory(id: kept, to: try await L.name("household", phone)) }
        try await phone.answerImportMark(copy, keeping: kept)
        let payments = try await phone.ledger.allStoredPayments()
        #expect(payments.map(\.id) == [kept])
        #expect((payments.first?.categorySource == .left) == (copies != .keptSorted))
        #expect(payments.first?.category == (copies == .keptSorted ? "household" : nil))
    }

    @Test func deletingTheImportForgetsIt() async throws {
        let (phone, store) = try await L.imported()
        try await L.leave(L.shop, in: phone, store)
        let file = try #require(try await phone.export().imports.first)
        try await phone.deleteImport(file.id, plan: try await phone.deletionPlan(file.id))
        _ = try await phone.importFiles([PhoneTest.vrBank(L.rows)])
        #expect(try await L.sources(L.ids(L.shop, in: phone), in: phone) == [.none])
    }

    @Test func aBackupKeepsIt() async throws {
        let (phone, store) = try await L.imported()
        let left = try await L.leave(L.shop, in: phone, store)
        let cash = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 5, date: "2025-10-12", what: "Basar"))
        await store.reload()
        _ = try await store.leaveUnsorted(ids: [cash.id])
        let backup = try await phone.export()
        #expect(backup.schema == 15)
        let restored = try await PhoneCountingTests.backend(engine: phone.engine)
        let data = try backup.encoded()
        try await restored.restore(data)
        #expect(try await L.sources(left, in: restored) == [.left])
        #expect(try await receipt(restored).categorySource == .left)
        let again = try await restored.export()
        let file = try LedgerExport.decode(data)        // it keeps whole seconds
        #expect(again.payments == file.payments && again.receipts == file.receipts)
    }

    @Test func anOlderBackupHasNone() async throws {
        let (phone, store) = try await L.imported()
        var old = try await phone.export()
        old.schema = 14
        let restored = try await PhoneCountingTests.backend(engine: phone.engine)
        try await restored.restore(try old.encoded())
        #expect(try await restored.ledger.payments() == phone.ledger.payments(), "read as before")

        let catalog = try #require(phone.catalog)
        let refused = LedgerError.invalidExport("left category source before schema 15")
        try await L.leave(L.shop, in: phone, store)
        var payments = try await phone.export()
        try payments.validate(catalog: catalog)
        payments.schema = 14
        #expect(throws: refused) { try payments.validate(catalog: catalog) }

        _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 5, date: "2025-10-12", what: "Basar"))
        var receipts = old
        receipts.receipts = try await phone.ledger.receipts()
        receipts.receipts[0].categorySource = .left
        #expect(throws: refused) { try receipts.validate(catalog: catalog) }
        receipts.schema = 15
        try receipts.validate(catalog: catalog)
        receipts.receipts[0].category = "household"
        #expect(throws: LedgerError.invalidExport("receipt category source")) { try receipts.validate(catalog: catalog) }
    }

    // MARK: one save, one undo

    @Test func leavingIsOneSaveWithOneUndo() async throws {
        let (phone, store) = try await L.imported()
        let before = try await phone.export(), ids = try await L.ids(L.shop, in: phone)
        let total = try #require(store.dashboard?.total.expense), unsorted = phone.summary.unsorted
        let observer = await phone.ledger.batchObserver(), revision = observer.value
        let result = try await store.leaveUnsorted(ids: ids)
        #expect(observer.value == revision + 1 && result.message == "2 left unsorted" && result.followUp == nil)
        #expect(BatchWording.result(.leaveUnsorted, count: 2, category: nil, skipped: BatchCounts(), language: .german)
                == "2 bewusst nicht sortiert")
        #expect(store.dashboard?.total.expense == total && phone.summary.unsorted == unsorted, "nothing is hidden")
        #expect(store.dashboard?.transactions.filter { $0.leftUnsorted == true }.count == 2)
        #expect(try await phone.ledger.learned().isEmpty)
        #expect(try await result.undo.perform() == .undone)
        #expect(try await phone.export() == before)
        #expect(try await result.undo.perform() == .unavailable, "once")
    }

    @Test func leavingRefusesWhatChanged() async throws {
        let (phone, store) = try await L.imported()
        let ids = try await L.ids(L.shop, in: phone), kiosk = try await L.ids(L.kiosk, in: phone)
        let household = try await L.name("household", phone)
        // The dashboard shown is older than the ledger.
        _ = try await phone.switchCategory(id: try #require(ids.first), to: household)
        let before = try await phone.export()
        await #expect(throws: BatchChangeError.changed) { try await store.leaveUnsorted(ids: ids) }
        await #expect(throws: BatchChangeError.changed) { try await store.leaveUnsorted(ids: kiosk) }
        await store.reload()
        // One of them has a category now.
        await #expect(throws: BatchChangeError.changed) { try await store.leaveUnsorted(ids: ids) }
        await #expect(throws: BatchChangeError.changed) { try await phone.leaveUnsorted(ids: ids) }
        await #expect(throws: BatchChangeError.changed) { try await store.leaveUnsorted(ids: ["not-there"]) }
        #expect(try await phone.export() == before)
        _ = try await store.leaveUnsorted(ids: kiosk)
        #expect(try await L.sources(kiosk, in: phone) == [.left])
    }

    // MARK: sorted along

    @Test func aSortTakesTheLeftOnesAlongInOneSave() async throws {
        let (phone, store) = try await L.imported(L.rows + [("09.10.2025", L.shop, "Retoure", 700),
                                                            ("20.10.2025", L.shop, "Einkauf neu", -300)])
        let old = [try await L.payment("Einkauf September", in: phone).id, try await L.payment("Einkauf Oktober", in: phone).id]
        let refund = try await L.payment("Retoure", in: phone).id, card = try await L.payment("Einkauf neu", in: phone).id
        let kiosk = try #require(try await L.ids(L.kiosk, in: phone).first)
        _ = try await store.leaveUnsorted(ids: Set(old))
        _ = try await store.leaveUnsorted(ids: [refund])
        let before = try await phone.export()
        let observer = await phone.ledger.batchObserver(), revision = observer.value
        // The refund is on the other side and the kiosk's payment was never left: neither goes along.
        let result = try await store.switchCategory(ids: [card], bringing: Set(old + [refund, kiosk, "not-there"]),
                                                    to: try await L.name("household", phone), span: .allMonths,
                                                    learnImmediately: true)
        #expect(observer.value == revision + 1 && result.changed.total == 3)
        #expect(result.followUp?.ids == [refund], "the other side's, which quick sort doesn't take")
        #expect(try await L.sources([card], in: phone) == [.manual])
        #expect(try await L.sources(Set(old), in: phone) == [.single], "sorted by hand, and they teach nothing")
        #expect(try await L.sources([refund], in: phone) == [.left])
        #expect(try await L.sources([kiosk], in: phone) == [.none])
        #expect(try await phone.ledger.learned().values.allSatisfy { $0 == "household" })
        #expect(try await phone.ledger.learned().isEmpty == false)
        #expect(try await result.undo.perform() == .undone)
        #expect(try await phone.export() == before)
    }

    /// A payment with money paid back never goes into a category outside the totals by itself; it stays left.
    @Test func aLinkedOneStaysOutOfTheTransfers() async throws {
        let (phone, store) = try await L.imported(L.rows + [("09.10.2025", "Erika Beispiel", "Anteil", 700),
                                                            ("20.10.2025", L.shop, "Einkauf neu", -300)])
        let linked = try await L.payment("Einkauf Oktober", in: phone).id, free = try await L.payment("Einkauf September", in: phone).id
        let card = try await L.payment("Einkauf neu", in: phone).id
        _ = try await phone.setPayback(from: try await L.payment("Anteil", in: phone).id, to: linked, amount: 7)
        await store.reload()
        _ = try await store.leaveUnsorted(ids: [linked, free])
        _ = try await store.switchCategory(ids: [card], bringing: [linked, free], to: try await L.name(CategoryCatalog.savings, phone),
                                           span: .allMonths, learnImmediately: true)
        #expect(try await L.sources([linked], in: phone) == [.left])
        #expect(try await L.sources([free], in: phone) == [.single])
        #expect(try await L.payment("Anteil", in: phone).paysBack?.map(\.payment) == [linked], "the link stays")
    }

    // MARK: the rule

    @Test func theSourceToStore() {
        for source in CategorySource.allCases {
            if !CategorySource.isUnsorted(source) {
                #expect(CategorySource.stored(source, with: "household", after: "left") == source)
            }
            #expect(CategorySource.stored(source, with: nil, after: "left") == .left)
            for previous in CategorySource.allCases where previous != .left {
                #expect(CategorySource.stored(source, with: nil, after: previous.rawValue) == .none)
            }
            #expect(CategorySource.isUnsorted(source) == [.left, .none].contains(source))
        }
        #expect(!CategorySource.keeps("left"), "sorting may give it a category")
    }
}
