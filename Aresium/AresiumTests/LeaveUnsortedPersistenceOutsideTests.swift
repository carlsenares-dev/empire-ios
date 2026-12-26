import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.ownHomeCurrency)
struct LeaveUnsortedPersistenceOutsideTests {
    private let shop = "Fiktiv Keramik"

    @Test(arguments: [true, false])
    func repeatedBookingsStayLeftAndOnlyANewBookingGetsACard(overlap: Bool) async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        let row = ("02.10.2025", shop, "Glaze", -2000)
        let file = PhoneTest.vrBank([row], name: "glaze.csv")
        _ = try await phone.importFiles([file])
        let old = try #require(try await phone.ledger.payments().first)
        let store = try await LeaveUnsortedFixture.dashboard(phone)
        _ = try await store.leaveUnsorted(ids: [old.id])

        let repeatFile = overlap ? PhoneTest.vrBank([row, ("09.10.2025", shop, "Kiln shelf", -1300)], name: "kiln.csv") : file
        let result = try #require(try await phone.importFiles([repeatFile]).first)
        #expect(result.already == 1 && result.added == (overlap ? 1 : 0))
        await store.reload()
        let rows = try await phone.ledger.payments()
        #expect(rows.count == (overlap ? 2 : 1))
        #expect(rows.first { $0.id == old.id }?.categorySource == .left)
        #expect(store.quickSortTally.names == (overlap ? 1 : 0))
        #expect(store.quickSortTally.payments == (overlap ? 1 : 0))
        let offer = QuickSortOffer.Moment(pending: true, tally: store.quickSortTally)
        #expect(QuickSortOffer.shows(offer) == overlap)
        if overlap {
            let new = try #require(rows.first { $0.id != old.id })
            #expect(new.category == nil && new.categorySource == CategorySource.none)
            let flow = QuickSortFlow(store: store)
            await flow.prepare()
            let card = try #require(flow.card)
            #expect(card.ids == [new.id] && card.leftIDs == [old.id])
            await flow.leave()
            #expect(flow.card == nil && store.quickSortGroups.isEmpty)
        }
    }

    @Test func renamingAndAnEngineUpgradeKeepAMarkWhenNothingFindsACategory() async throws {
        let defaults = PhoneTest.defaults()
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries", "household"], defaults: defaults)
        _ = try await phone.importFiles([PhoneTest.vrBank([("02.10.2025", shop, "Glaze", -2000)])])
        let id = try #require(try await phone.ledger.payments().first?.id)
        let store = try await LeaveUnsortedFixture.dashboard(phone)
        _ = try await store.leaveUnsorted(ids: [id])
        _ = try await store.rename(ids: [id], to: "Fiktiv Glasur", scope: .payments)
        #expect(try await phone.ledger.allStoredPayment(id)?.ownName == "Fiktiv Glasur")
        #expect(try await phone.ledger.allStoredPayment(id)?.categorySource == .left)
        try await phone.rename("household", to: "Fiktiv Haushalt")
        try await phone.unchoose("household", moveTo: nil)
        #expect(try await phone.ledger.allStoredPayment(id)?.categorySource == .left)

        let version = "fictional-engine-upgrade"
        let rebuilt = PhoneBackend(ledger: phone.ledger, engine: phone.engine, defaults: defaults, engineVersion: { version })
        rebuilt.today = { "2025-10-30" }
        try await rebuilt.load()
        #expect(defaults.string(forKey: PhoneBackend.learnedVersionKey) == version)
        let saved = try #require(try await rebuilt.ledger.allStoredPayment(id))
        #expect(saved.category == nil && saved.categorySource == .left)
        #expect(saved.ownName == "Fiktiv Glasur")
    }

    @Test(arguments: [true, false])
    func findingACategoryEndsTheMarkAndUntickingItMakesThePaymentEligibleAgain(learned: Bool) async throws {
        let phone = try await PhoneCountingTests.backend(chosen: learned ? ["groceries"] : ["household"])
        let name = learned ? shop : "NIMBO Supermarkt GmbH"
        let text = learned ? "Glaze" : "NIMBO Supermarkt"
        _ = try await phone.importFiles([PhoneTest.vrBank([("02.10.2025", name, text, -2000)])])
        let payment = try #require(try await phone.ledger.payments().first)
        try #require(payment.category == nil)
        let store = try await LeaveUnsortedFixture.dashboard(phone)
        _ = try await store.leaveUnsorted(ids: [payment.id])
        if learned {
            let key = try #require(try await phone.engine.merchantKeys([payment.sorting(raw: false)]).first)
            try #require(!key.isEmpty)
            try await phone.ledger.remember([key: "groceries"])
            _ = try await phone.sort()
        } else {
            let before = try await phone.categoryCounts()
            #expect(before["groceries"] == 1)
            try await phone.choose("groceries")
        }
        let sorted = try #require(try await phone.ledger.allStoredPayment(payment.id))
        #expect(sorted.category == "groceries" && sorted.categorySource == (learned ? .learned : .starter))
        await store.reload()
        #expect(store.dashboard?.transactions.first { $0.id == payment.id }?.leftUnsorted == nil)
        try await phone.unchoose("groceries", moveTo: nil)
        await store.reload()
        let unsorted = try #require(try await phone.ledger.allStoredPayment(payment.id))
        #expect(unsorted.category == nil && unsorted.categorySource == .none)
        #expect(Set(store.quickSortGroups.flatMap(\.ids)) == [payment.id])
    }

    @Test func omittingAnImportKeepsTheMarkUntilTheLastCopyIsDeleted() async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        let attempt = ImportAttempt(file: PhoneTest.vrBank([("02.10.2025", shop, "Glaze", -2000)]))
        let imported = try #require(try await phone.importFiles(attempts: [attempt]).first)
        let id = try #require(imported.newIDs.first)
        let store = try await LeaveUnsortedFixture.dashboard(phone)
        _ = try await store.leaveUnsorted(ids: [id])
        try await phone.setImportLeftOut(attempt.id, to: true)
        await store.reload()
        #expect(store.dashboard?.transactions.contains { $0.id == id } == false)
        #expect(try await phone.ledger.allStoredPayment(id)?.categorySource == .left)
        try await phone.setImportLeftOut(attempt.id, to: false)
        await store.reload()
        #expect(store.dashboard?.transactions.first { $0.id == id }?.leftUnsorted == true)
        #expect(store.quickSortGroups.isEmpty)

        try await phone.deleteImport(attempt.id, plan: phone.deletionPlan(attempt.id))
        #expect(try await phone.ledger.allStoredPayments().isEmpty)
        _ = try await phone.importFiles([attempt.file])
        let reimported = try #require(try await phone.ledger.allStoredPayments().first)
        #expect(reimported.category == nil && reimported.categorySource == .none)
    }

    @Test(arguments: [true, false])
    func mergingTwoCopiesKeepsTheMarkOnTheSurvivor(markCopy: Bool) async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        let account = LedgerAccount(id: "fictional-merge", name: "Fictional Merge")
        let first = BankFile(format: "csv", transactions: [
            BankTxn(externalId: "glaze", bookingDate: "2025-10-02", amount: "-20.00", currency: "EUR",
                    description: "Kiln order", counterparty: shop),
        ])
        let second = BankFile(format: "csv", transactions: [
            BankTxn(externalId: "glaze-copy", bookingDate: "2025-10-02", amount: "-20.00", currency: "EUR",
                    description: "Other wording"),
        ])
        let original = try await phone.ledger.add(first, account: account, fileName: "kiln.csv")
        let copy = try await phone.ledger.add(second, account: account, fileName: "kiln-copy.csv", attemptID: UUID())
        try #require(copy.marked == 1)
        let kept = try #require(original.newIDs.first)
        let merged = try #require(copy.newIDs.first)
        let store = try await LeaveUnsortedFixture.dashboard(phone)
        _ = try await store.leaveUnsorted(ids: [markCopy ? merged : kept])
        try await phone.answerImportMark(merged, keeping: kept)
        let rows = try await phone.ledger.allStoredPayments()
        #expect(rows.map(\.id) == [kept])
        #expect(rows.first?.category == nil && rows.first?.categorySource == .left)
        #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 20)
        await store.reload()
        #expect(store.quickSortGroups.isEmpty)
    }

    nonisolated enum CashEdit: CaseIterable, Sendable {
        case addName, changeShop, changeAmount
    }

    @Test(arguments: CashEdit.allCases)
    func editingCashWithoutACategoryKeepsTheMark(edit: CashEdit) async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        var draft = CashEntryDraft(direction: .out, amount: 8, date: "2025-10-02",
                                   what: edit == .addName ? nil : shop, category: nil, paidFrom: nil, currency: "EUR")
        let entry = try await phone.addCashEntry(draft)
        let store = try await LeaveUnsortedFixture.dashboard(phone)
        _ = try await store.leaveUnsorted(ids: [entry.id])
        switch edit {
        case .addName, .changeShop: draft.what = "Fiktiv Porzellan"
        case .changeAmount: draft.amount = 13
        }
        _ = try await phone.updateCashEntry(entry.id, with: draft)
        let saved = try #require(try await phone.ledger.receipts().first { $0.id == entry.id })
        #expect(saved.totalValue == draft.amount && saved.shop == draft.what)
        #expect(saved.category == nil && saved.categorySource == .left)
        draft.category = "groceries"
        _ = try await phone.updateCashEntry(entry.id, with: draft)
        #expect(try await phone.receipt(entry.id)?.categorySource == .manual)
        draft.category = nil
        _ = try await phone.updateCashEntry(entry.id, with: draft)
        #expect(try await phone.receipt(entry.id)?.categorySource == CategorySource.none)
        #expect(try await phone.ledger.learned().isEmpty)
    }

    nonisolated enum Assignment: CaseIterable, Sendable {
        case waiting, left, categorised

        var source: CategorySource {
            switch self {
            case .waiting: .none
            case .left: .left
            case .categorised: .single
            }
        }
    }

    @Test(arguments: Assignment.allCases, Assignment.allCases)
    func aJoinCarriesTheReceiptMarkOrCategoryToAnUncategorisedBankPayment(
        bank: Assignment, receipt: Assignment
    ) async throws {
        let payment = LeaveUnsortedFixture.payment("p1", shop, amount: "-20.00",
            category: bank == .categorised ? "household" : nil, source: bank.source)
        let draft = LeaveUnsortedFixture.receipt(
            category: receipt == .categorised ? "groceries" : nil, source: receipt.source)
        var storedReceipt = draft.receipt(id: "r1")
        storedReceipt.categorySource = receipt.source
        let (phone, store) = try await LeaveUnsortedFixture.setup([payment], receipts: [storedReceipt])
        let saved = try #require(try await phone.receipt("r1"))
        let choice = try await phone.join(receipt: saved, to: payment.id)
        guard case let .joined(_, gaveCategory) = choice else {
            Issue.record("The receipt did not join its bank payment")
            return
        }
        let takesCategory = bank != .categorised && receipt == .categorised
        #expect(gaveCategory == takesCategory)
        let joined = try #require(try await phone.ledger.allStoredPayment(payment.id))
        if bank == .categorised {
            #expect(joined.category == "household" && joined.categorySource == .single)
        } else if takesCategory {
            #expect(joined.category == "groceries" && joined.categorySource == .receipt)
        } else {
            #expect(joined.category == nil)
            #expect(joined.categorySource == (bank == .left || receipt == .left ? .left : .none))
        }
        #expect(try await phone.receipt("r1")?.paymentID == payment.id)
        await store.reload()
        #expect(store.dashboard?.total.expense == 20)
        #expect(store.dashboard?.transactions.contains { $0.id == "r1" } == false)
        #expect(store.dashboard?.transactions.first { $0.id == payment.id }?.leftUnsorted
                == (joined.categorySource == .left ? true : nil))

        try await phone.unjoin(receipt: "r1")
        let partedReceipt = try #require(try await phone.receipt("r1"))
        let partedBank = try #require(try await phone.ledger.allStoredPayment(payment.id))
        #expect(partedReceipt == saved)
        #expect(partedBank.category == payment.category)
        switch (bank, receipt) {
        case (.categorised, _): #expect(partedBank.categorySource == .single)
        case (.left, .waiting): #expect(partedBank.categorySource == .left, "left on its own")
        default: #expect(partedBank.categorySource == .none, "what the receipt has too goes with it")
        }
    }

    @Test func aWaitingReceiptKeepsItsMarkThroughACorrectionAndPassesItToAnImportedBooking() async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        var draft = LeaveUnsortedFixture.receipt(shop: "Fiktiv Glas")
        try #require(try await phone.saveReceipt(draft) == .waiting)
        let receipt = try #require(try await phone.ledger.receipts().first)
        let store = try await LeaveUnsortedFixture.dashboard(phone)
        _ = try await store.leaveUnsorted(ids: [receipt.id])
        draft.shop = shop
        _ = try await phone.updateReceipt(receipt.id, with: draft)
        #expect(try await phone.receipt(receipt.id)?.shop == shop)
        #expect(try await phone.receipt(receipt.id)?.categorySource == .left)
        _ = try await phone.importFiles([PhoneTest.vrBank([("02.10.2025", shop, "Glaze", -2000)])])
        let bank = try #require(try await phone.ledger.allStoredPayments().first)
        #expect(try await phone.receipt(receipt.id)?.paymentID == bank.id)
        #expect(bank.category == nil && bank.categorySource == .left)
        await store.reload()
        #expect(store.quickSortGroups.isEmpty)
        #expect(store.dashboard?.total.expense == 20)
    }

    @Test(arguments: [true, false])
    func keepingAReceiptOrBankPaymentUncategorisedPreservesItsMark(receipt: Bool) async throws {
        let payment = LeaveUnsortedFixture.payment("p1", "Fiktiv Papier")
        let cash = LeaveUnsortedFixture.receipt(method: .cash).receipt(id: "r1")
        let (phone, store) = try await LeaveUnsortedFixture.setup([payment], receipts: [cash])
        let id = receipt ? "r1" : "p1"
        _ = try await store.leaveUnsorted(ids: [id])
        func write(_ category: String?) async throws {
            if receipt {
                try await phone.setReceiptCategory(id, to: category)
            } else {
                try await phone.ledger.setCategory(id, category: category, source: .manual)
            }
        }
        func source() async throws -> CategorySource {
            if receipt { return try #require(try await phone.receipt(id)).categorySource }
            return try #require(try await phone.ledger.allStoredPayment(id)).categorySource
        }
        try await write(nil)
        #expect(try await source() == .left)
        try await write("groceries")
        #expect(try await source() == .manual)
        try await write(nil)
        #expect(try await source() == .none)
    }

    @Test func pairingOwnTransfersEndsTheMarkAndKeepsBothLegsOutOfExpenses() async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        func bank(_ iban: String, other: String, day: String, shop: String, sign: String, file: String) -> ImportFile {
            let header = "IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;IBAN Zahlungsbeteiligter;"
                + "Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"
            let row = "\(iban);\(day);\(day);\(shop);\(other);Überweisung;Fiktiv Posten;500,00;EUR;\(sign);"
            return ImportFile(name: file, data: Data((header + "\n" + row + "\n").utf8))
        }
        let first = "DE68000000000000000006"
        let second = "DE41000000000000000007"
        let out = bank(first, other: second, day: "01.10.2025", shop: "Fiktiv Rücklage", sign: "S", file: "out.csv")
        let incoming = bank(second, other: first, day: "02.10.2025", shop: "Fiktiv Kasse", sign: "H", file: "in.csv")
        _ = try await phone.importFiles([out])
        let payment = try #require(try await phone.ledger.allStoredPayments().first)
        try #require(payment.category == nil && payment.counterpartyIban == second)
        let store = try await LeaveUnsortedFixture.dashboard(phone)
        _ = try await store.leaveUnsorted(ids: [payment.id])
        _ = try await phone.importFiles([incoming])
        let paired = try await phone.ledger.allStoredPayments()
        #expect(paired.count == 2 && paired.contains { $0.id == payment.id })
        #expect(paired.allSatisfy { $0.category == CategoryCatalog.ownTransfers && $0.categorySource == .structural })
        await store.reload()
        #expect(store.dashboard?.total.expense == 0 && store.dashboard?.total.income == 0)
        #expect(store.quickSortGroups.isEmpty)
    }

    @Test(arguments: [true, false])
    func aPaypalBankDebitCanBeLeftWhenItIsShownAsNotSorted(useDashboard: Bool) async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        let paypal = ImportAttempt(file: ImportFile(name: "fictional-paypal.csv", data: Data("""
        Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben
        01.10.2025,Fiktiv Keramik,Allgemeine Zahlung,EUR,"-23,75","-23,75",FICTIONAL-PURCHASE,Debit
        01.10.2025,Fiktiv Keramik,Bankgutschrift auf PayPal-Konto,EUR,"23,75","23,75",FICTIONAL-FUNDING,Credit
        """.utf8)))
        let bank = ImportAttempt(file: PhoneTest.vrBank([
            ("02.10.2025", PaymentServiceNameTests.paypal, "PP.1003.PP . Ihr Einkauf bei Fiktiv Keramik", -2375),
        ]))
        let imports = try await phone.importFiles(attempts: [paypal, bank])
        let id = try #require(imports.last?.newIDs.first)
        try await phone.setImportLeftOut(paypal.id, to: true)
        let store = try await LeaveUnsortedFixture.dashboard(phone)
        #expect(store.dashboard?.transactions.first { $0.id == id }?.categoryName == CategoryName.uncategorised)
        #expect(try await phone.ledger.allStoredPayment(id)?.category == CategoryCatalog.ownTransfers)
        let before = try await LeaveUnsortedFixture.snapshot(phone)
        await #expect(throws: BatchChangeError.changed) { _ = try await phone.leaveUnsorted(ids: [id]) }
        #expect(try await LeaveUnsortedFixture.snapshot(phone) == before)

        let result: BatchChangeResult
        if useDashboard {
            result = try await store.leaveUnsorted(ids: [id])
        } else {
            result = try await phone.leaveUnsorted(ids: [id], shownUnsorted: [id])
            await store.reload()
        }
        #expect(result.changed.bankPayments == 1)
        let left = try #require(try await phone.ledger.allStoredPayment(id))
        #expect(left.category == nil && left.categorySource == .left)
        #expect(store.dashboard?.transactions.first { $0.id == id }?.leftUnsorted == true)
        #expect(store.dashboard?.total.expense == 23.75 && store.quickSortGroups.isEmpty)
        #expect(try await result.undo.perform() == .undone)
        #expect(try await LeaveUnsortedFixture.snapshot(phone) == before)
    }
}
