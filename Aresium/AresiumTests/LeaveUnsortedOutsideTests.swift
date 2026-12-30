import Foundation
import Testing
@testable import Aresium

@MainActor
enum LeaveUnsortedFixture {
    static func payment(_ id: String, _ shop: String, day: String = "2025-10-02", amount: String = "-10.00",
                        text: String = "Fictional purchase",
                        currency: String = "EUR", category: String? = nil, source: CategorySource = .none,
                        own: String? = nil) -> LedgerPayment {
        LedgerPayment(id: id, account: "fictional-ledger", source: "bank", externalId: "booking-" + id,
                      bookingDate: day, amount: amount, currency: currency, text: text,
                      counterparty: shop, category: category, categorySource: source, extraCategories: [],
                      sequence: 0, ownName: own)
    }

    static func backup(_ payments: [LedgerPayment], receipts: [LedgerReceipt] = [],
                       schema: Int = LedgerExport.currentSchema) -> LedgerExport {
        let categories = ["groceries", "household", "cash"].enumerated().map {
            ChosenCategory(id: $0.element, order: $0.offset)
        }
        var export = LedgerExport(schema: schema, exported: "2025-10-30",
            accounts: [LedgerAccount(id: "fictional-ledger", name: "Fictional Ledger")], payments: payments,
            categories: categories, learned: [], layouts: [], receipts: receipts, homeCurrency: schema >= 13 ? "EUR" : nil)
        if schema >= 11 && !payments.isEmpty {
            let record = LedgerImport(id: UUID(), account: "fictional-ledger", fileName: nil,
                importedAt: Date(timeIntervalSince1970: 0), earlier: true, newCount: payments.count,
                alreadyCount: 0, markedCount: 0)
            export.imports = [record]
            for index in export.payments.indices {
                let key = export.payments[index].key
                export.payments[index].importIDs = [record.id]
                export.payments[index].keyImports = [key: [record.id]]
            }
        }
        return export
    }

    static func setup(_ payments: [LedgerPayment], receipts: [LedgerReceipt] = [])
        async throws -> (PhoneBackend, DashboardStore) {
        let phone = try await PhoneCountingTests.backend()
        try await phone.ledger.restore(backup(payments, receipts: receipts), catalog: #require(phone.catalog))
        try await phone.refresh()
        return (phone, try await dashboard(phone))
    }

    static func dashboard(_ phone: PhoneBackend) async throws -> DashboardStore {
        let store = DashboardStore(phone: phone, sums: PaymentSums(defaults: PhoneTest.defaults()))
        await store.reload()
        try #require(store.dashboard != nil && store.error == nil)
        return store
    }

    static func snapshot(_ phone: PhoneBackend) async throws -> LedgerExport {
        try await phone.ledger.export(on: Date(timeIntervalSince1970: 0))
    }

    static func receipt(shop: String = "Fiktiv Keramik", method: ReceiptMethod = .card,
                        category: String? = nil, source: CategorySource = .none) -> ReceiptDraft {
        ReceiptDraft(date: "2025-10-02", shop: shop, total: 20, currency: "EUR", method: method,
                     category: category, categorySource: source, rows: [], from: "text")
    }
}

@MainActor
@Suite(.ownHomeCurrency)
struct LeaveUnsortedOutsideTests {
    @Test(arguments: [true, false])
    func oneLeaveSavesTheWholeCardAndOneUndoRestoresItEvenAtTheEnd(lastCard: Bool) async throws {
        let shop = "Fiktiv Papier"
        var payments = [
            LeaveUnsortedFixture.payment("p1", shop, day: "2025-09-02"),
            LeaveUnsortedFixture.payment("p2", shop, day: "2025-10-02")
        ]
        if !lastCard { payments.append(LeaveUnsortedFixture.payment("p3", "Fiktiv Glas")) }
        let (phone, store) = try await LeaveUnsortedFixture.setup(payments)
        let before = try await LeaveUnsortedFixture.snapshot(phone)
        let observer = await phone.ledger.batchObserver()
        let revision = observer.token.revision
        let flow = QuickSortFlow(store: store)
        await flow.prepare()
        let card = try #require(flow.card)
        try #require(card.ids == ["p1", "p2"])
        let route = DashboardRoute(category: CategoryName.uncategorised, side: .expenses, month: "2025-10")
        #expect(store.offersQuickSort(on: route))
        #expect(flow.canSkip && flow.canLeave)
        await flow.leave()

        #expect(observer.token.revision == revision + 1)
        #expect(flow.outcomes == [.left(payments: 2)])
        #expect(flow.leftPayments == 2 && flow.sortedPayments == 0 && flow.skipped == 0)
        #expect(flow.canUndo && !flow.isBusy)
        #expect(store.offersQuickSort(on: route) == !lastCard, "while anything is to sort")
        #expect(QuickSort.live(card.group, among: store.quickSortGroups, in: store.dashboard) == nil)
        let ids = Set(store.quickSortGroups.flatMap(\.ids))
        #expect(ids == (lastCard ? [] : ["p3"]))
        #expect(flow.card?.ids == (lastCard ? nil : ["p3"]))
        let dashboard = try #require(store.dashboard)
        #expect(QuickSort.groups(in: dashboard) == store.quickSortGroups)
        var expected = before
        for index in expected.payments.indices where card.ids.contains(expected.payments[index].id) {
            expected.payments[index].categorySource = .left
        }
        #expect(try await LeaveUnsortedFixture.snapshot(phone) == expected)
        if lastCard {
            AppLanguage.$scoped.withValue(.english) {
                #expect(flow.summaryTitle == "Nothing sorted")
                #expect(flow.summaryLine.contains("2 left unsorted"))
                #expect(!flow.summaryLine.contains("Everything is sorted."))
            }
        }

        await flow.undo()
        #expect(observer.token.revision == revision + 2)
        #expect(flow.card?.ids == card.ids && flow.outcomes.isEmpty && !flow.canUndo)
        #expect(try await LeaveUnsortedFixture.snapshot(phone) == before)
        await flow.undo()
        #expect(observer.token.revision == revision + 2)
    }

    @Test func aSingleLeaveMarksBankPaymentsAndBothKindsOfCashWithoutTeaching() async throws {
        let bank = LeaveUnsortedFixture.payment("p1", "Fiktiv Seife")
        let receipt = LeaveUnsortedFixture.receipt(method: .cash).receipt(id: "r1")
        let entry = CashEntryDraft(direction: .out, amount: 8, date: "2025-10-03", what: "Fiktiv Zinn",
                                   category: nil, paidFrom: nil, currency: "EUR").receipt(id: "e1")
        let (phone, store) = try await LeaveUnsortedFixture.setup([bank], receipts: [receipt, entry])
        let before = try await LeaveUnsortedFixture.snapshot(phone)
        let result = try await AppLanguage.$scoped.withValue(.english) {
            try await store.leaveUnsorted(ids: ["p1", "r1", "e1"])
        }
        #expect(result.changed == BatchCounts(bankPayments: 1, receipts: 1, cashEntries: 1))
        AppLanguage.$scoped.withValue(.english) {
            #expect(result.message == "3 left unsorted")
        }
        #expect(result.followUp == nil)
        #expect(try await phone.ledger.allStoredPayment("p1")?.categorySource == .left)
        let saved = try await phone.ledger.receipts()
        #expect(saved.count == 2 && saved.allSatisfy { $0.category == nil && $0.categorySource == .left })
        #expect(try await phone.ledger.learned().isEmpty)
        #expect(store.quickSortTally.payments == 0)
        #expect(try await result.undo.perform() == .undone)
        #expect(try await LeaveUnsortedFixture.snapshot(phone) == before)
        #expect(try await result.undo.perform() == .unavailable)
    }

    nonisolated enum UnavailableRow: CaseIterable, Sendable {
        case staleRevision, alreadySorted, missing
    }

    @Test func undoingLeaveAfterAnotherSaveKeepsTheNewerDataAndTheMark() async throws {
        let (phone, store) = try await LeaveUnsortedFixture.setup([
            LeaveUnsortedFixture.payment("p1", "Fiktiv Blech"),
            LeaveUnsortedFixture.payment("p2", "Fiktiv Holz"),
        ])
        let result = try await store.leaveUnsorted(ids: ["p1"])
        try await phone.ledger.setCategory("p2", category: "household", source: .manual)
        let saved = try await LeaveUnsortedFixture.snapshot(phone)
        let observer = await phone.ledger.batchObserver()
        let revision = observer.token
        #expect(try await result.undo.perform() == .unavailable)
        #expect(observer.token == revision && saved.payments.first { $0.id == "p1" }?.categorySource == .left)
        #expect(try await LeaveUnsortedFixture.snapshot(phone) == saved)
    }

    @Test(arguments: UnavailableRow.allCases)
    func anUnavailableRowRefusesTheEntireLeaveWithoutASave(reason: UnavailableRow) async throws {
        let (phone, store) = try await LeaveUnsortedFixture.setup([
            LeaveUnsortedFixture.payment("p1", "Fiktiv Blech"),
            LeaveUnsortedFixture.payment("p2", "Fiktiv Blech"),
        ])
        let observer = await phone.ledger.batchObserver()
        let oldRevision = try #require(store.currentLedgerRevision)
        var ids: Set<String> = ["p1", "p2"]
        switch reason {
        case .staleRevision:
            try await phone.ledger.setCategory("p2", category: "household", source: .manual)
            try await phone.ledger.setCategory("p2", category: nil, source: .none)
        case .alreadySorted:
            try await phone.ledger.setCategory("p2", category: "household", source: .manual)
        case .missing:
            ids = ["p1", "absent"]
        }
        let before = try await LeaveUnsortedFixture.snapshot(phone)
        let revision = observer.token
        if reason == .staleRevision {
            #expect(oldRevision != revision)
            await #expect(throws: BatchChangeError.changed) {
                _ = try await store.leaveUnsorted(ids: ids, expectedRevision: oldRevision)
            }
        } else {
            await store.reload()
            await #expect(throws: BatchChangeError.changed) { _ = try await store.leaveUnsorted(ids: ids) }
        }
        #expect(observer.token == revision)
        #expect(try await LeaveUnsortedFixture.snapshot(phone) == before)
    }

    @Test func oneSwitchTakesOnlyDisclosedOlderPaymentsAndLearnsOnlyFromTheCard() async throws {
        let shown = "Fiktiv Atelier"
        let (phone, store) = try await LeaveUnsortedFixture.setup([
            LeaveUnsortedFixture.payment("new", "Fiktiv Emailladen", own: shown),
            LeaveUnsortedFixture.payment("old", "Fiktiv Pinselwerk", day: "2025-09-05", source: .left, own: shown),
            LeaveUnsortedFixture.payment("refund", "Fiktiv Pinselwerk", amount: "5.00", source: .left, own: shown),
            LeaveUnsortedFixture.payment("foreign", "Fiktiv Holzwerk", currency: "USD", source: .left, own: shown),
            LeaveUnsortedFixture.payment("other", "Fiktiv Wolle", source: .left),
        ])
        let before = try await LeaveUnsortedFixture.snapshot(phone)
        let active = try #require(before.payments.first { $0.id == "new" })
        let older = try #require(before.payments.first { $0.id == "old" })
        let activeKey = try #require(try await phone.engine.merchantKeys([active.sorting(raw: false)]).first)
        let olderKey = try #require(try await phone.engine.merchantKeys([older.sorting(raw: false)]).first)
        try #require(!activeKey.isEmpty && !olderKey.isEmpty && activeKey != olderKey)
        let observer = await phone.ledger.batchObserver()
        let revision = observer.token.revision
        let flow = QuickSortFlow(store: store)
        let card = try #require(flow.card)
        #expect(card.ids == ["new"] && card.leftIDs == ["old"])
        let dashboard = try #require(store.dashboard)
        #expect(QuickSort.left(with: card.group, in: dashboard) == ["old"])
        let groceries = try #require(try await phone.categories().name(of: "groceries"))
        await card.sort(groceries)

        #expect(card.saveError == nil)
        #expect(observer.token.revision == revision + 1)
        #expect(flow.outcomes == [.sorted(payments: 2)] && flow.canUndo)
        let after = try await LeaveUnsortedFixture.snapshot(phone)
        #expect(after.payments.first { $0.id == "old" }?.categorySource == .single)
        #expect(after.payments.first { $0.id == "old" }?.category == "groceries")
        #expect(after.payments.first { $0.id == "new" }?.category == "groceries")
        #expect(after.payments.filter { !["new", "old"].contains($0.id) }
                == before.payments.filter { !["new", "old"].contains($0.id) })
        #expect(try await phone.ledger.learned() == [activeKey: "groceries"])
        await flow.undo()
        #expect(observer.token.revision == revision + 2)
        #expect(try await LeaveUnsortedFixture.snapshot(phone) == before)
        #expect(flow.card?.leftIDs == ["old"] && !flow.canUndo)
    }

    @Test func aBarePaymentServiceNeverBringsAnOlderPaymentAlong() async throws {
        let (_, store) = try await LeaveUnsortedFixture.setup([
            LeaveUnsortedFixture.payment("new", PaymentServiceNameTests.paypal),
            LeaveUnsortedFixture.payment("old", PaymentServiceNameTests.paypal, day: "2025-09-02", source: .left),
        ])
        try #require(store.quickSortGroups.count == 1)
        let card = try #require(QuickSortFlow(store: store).card)
        #expect(card.group.isAlone)
        #expect(card.ids == ["new"] && card.leftIDs.isEmpty)
    }

    @Test func aSwitchOnlyBringsPaymentsStillMarkedLeftOnItsSide() async throws {
        let shop = "Fiktiv Kachel"
        let (phone, store) = try await LeaveUnsortedFixture.setup([
            LeaveUnsortedFixture.payment("new", shop),
            LeaveUnsortedFixture.payment("older", shop, day: "2025-09-04", source: .left),
            LeaveUnsortedFixture.payment("sorted", shop, category: "household", source: .single),
            LeaveUnsortedFixture.payment("unmarked", shop),
            LeaveUnsortedFixture.payment("refund", shop, amount: "5.00", source: .left),
        ])
        let before = try await LeaveUnsortedFixture.snapshot(phone)
        let groceries = try #require(try await phone.categories().name(of: "groceries"))
        let result = try await store.switchCategory(ids: ["new"],
            bringing: ["older", "sorted", "unmarked", "refund", "missing"], to: groceries, span: .allMonths)
        #expect(result.changed.bankPayments == 2)
        #expect(try await phone.ledger.allStoredPayment("older")?.category == "groceries")
        #expect(try await phone.ledger.allStoredPayment("older")?.categorySource == .single)
        let after = try await LeaveUnsortedFixture.snapshot(phone)
        let untouched: Set<String> = ["sorted", "unmarked", "refund"]
        #expect(after.payments.filter { untouched.contains($0.id) } == before.payments.filter { untouched.contains($0.id) })
        #expect(try await result.undo.perform() == .undone)
        #expect(try await LeaveUnsortedFixture.snapshot(phone) == before)
    }

    @Test func aLinkedOlderPaymentStaysLeftWhenTheCardMovesToOwnTransfers() async throws {
        let (phone, store) = try await LeaveUnsortedFixture.setup([
            LeaveUnsortedFixture.payment("new", "Fiktiv Ton"),
            LeaveUnsortedFixture.payment("old", "Fiktiv Ton", day: "2025-09-05", source: .left),
            LeaveUnsortedFixture.payment("refund", "Fiktiv Glas", amount: "5.00"),
        ])
        _ = try await phone.setPayback(from: "refund", to: "old", amount: 5)
        await store.reload()
        let before = try await LeaveUnsortedFixture.snapshot(phone)
        let payer = try #require(before.payments.first { $0.id == "refund" })
        try #require(payer.paysBack?.first?.payment == "old")
        let transfers = try #require(try await phone.categories().name(of: CategoryCatalog.ownTransfers))
        let result = try await store.switchCategory(ids: ["new"], bringing: ["old"], to: transfers,
                                                    span: .allMonths, learnImmediately: true)
        #expect(result.changed.bankPayments == 1)
        #expect(try await phone.ledger.allStoredPayment("new")?.category == CategoryCatalog.ownTransfers)
        #expect(try await phone.ledger.allStoredPayment("old") == before.payments.first { $0.id == "old" })
        #expect(try await phone.ledger.allStoredPayment("refund") == payer)
        #expect(try await result.undo.perform() == .undone)
        #expect(try await LeaveUnsortedFixture.snapshot(phone) == before)
    }
}
