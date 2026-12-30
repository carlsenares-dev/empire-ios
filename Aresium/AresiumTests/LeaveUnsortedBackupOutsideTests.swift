import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.ownHomeCurrency)
struct LeaveUnsortedBackupOutsideTests {
    @Test func deletingEverythingAndRestoringTheFileBringsAllThreeKindsOfMarksBack() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let defaults = PhoneTest.defaults()
        let store = DashboardStore(sums: PaymentSums(defaults: defaults))
        let holder = PhoneStoreHolder(dashboard: store, defaults: defaults, storage: storage, makeEngine: { try PhoneTest.engine() })
        await holder.start()
        let old = try #require(holder.phone)
        old.today = { "2025-10-30" }
        try await old.choose("groceries")
        let file = PhoneTest.vrBank([
            ("02.10.2025", "Fiktiv Glas", "Glaze", -2000),
            ("04.10.2025", "Fiktiv Holz", "Frame", -1700),
        ])
        _ = try await old.importFiles([file])
        let bank = try #require(try await old.ledger.allStoredPayments().first { $0.amountValue == -20 })
        _ = try await old.saveReceipt(LeaveUnsortedFixture.receipt(method: .cash))
        let receipt = try #require(try await old.ledger.receipts().first)
        let entry = try await old.addCashEntry(CashEntryDraft(direction: .out, amount: 8, date: "2025-10-03",
            what: "Fiktiv Papier", category: nil, paidFrom: nil, currency: "EUR"))
        await store.reload()
        let marked: Set<String> = [bank.id, receipt.id, entry.id]
        _ = try await store.leaveUnsorted(ids: marked)
        let before = try await LeaveUnsortedFixture.snapshot(old)
        let data = try before.encoded()
        let decoded = try LedgerExport.decode(data)
        #expect(LedgerExport.currentSchema == 16 && before.schema == 16)
        #expect(before.payments.filter { $0.categorySource == .left }.map(\.id) == [bank.id])
        #expect(Set(before.receipts.filter { $0.categorySource == .left }.map(\.id)) == [receipt.id, entry.id])

        try await holder.deleteLocalData()
        let reopened = try #require(holder.phone)
        reopened.today = { "2025-10-30" }
        #expect(reopened.summary.isEmpty)
        #expect(try await reopened.ledger.allStoredPayments().isEmpty)
        #expect(try await reopened.ledger.receipts().isEmpty)
        try await reopened.restore(data)
        #expect(reopened.restoreRefreshProblem == nil)
        let restored = try await LeaveUnsortedFixture.snapshot(reopened)
        #expect(restored.payments == decoded.payments && restored.receipts == decoded.receipts)
        #expect(restored.imports == before.imports && restored.categories == before.categories)
        #expect(restored.learned == before.learned && restored.accounts == before.accounts)
        await store.reload()
        let dashboard = try #require(store.dashboard)
        #expect(Set(dashboard.transactions.filter { $0.leftUnsorted == true }.map(\.id)) == marked)
        #expect(dashboard.total.expense == 65 && store.quickSortTally.payments == 1)
    }

    nonisolated enum Kind: CaseIterable, Sendable {
        case bank, receipt, cashEntry
    }

    @Test(arguments: Kind.allCases, [13, 14, 15, 16])
    func backupsRejectTheMarkInOldSchemasAndRejectAMarkWithACategory(kind: Kind, schema: Int) async throws {
        let phone = try await PhoneCountingTests.backend()
        let category = schema >= 15 ? "groceries" : nil
        var payments: [LedgerPayment] = []
        var receipts: [LedgerReceipt] = []
        switch kind {
        case .bank:
            payments = [LeaveUnsortedFixture.payment("p1", "Fiktiv Glas", category: category, source: .left)]
        case .receipt, .cashEntry:
            var receipt = LeaveUnsortedFixture.receipt(method: .cash, category: category).receipt(id: "r1")
            receipt.categorySource = .left
            receipt.kind = kind == .cashEntry ? .manual : .receipt
            receipts = [receipt]
        }
        let invalid = LeaveUnsortedFixture.backup(payments, receipts: receipts, schema: schema)
        let catalog = try #require(phone.catalog)
        let before = try await LeaveUnsortedFixture.snapshot(phone)
        do {
            try invalid.validate(catalog: catalog)
            Issue.record("Validation accepted an incompatible category source")
        } catch LedgerError.invalidExport(_) {
            // The file was rejected as invalid.
        }
        do {
            try await phone.restore(invalid.encoded())
            Issue.record("Restore accepted an incompatible category source")
        } catch LedgerError.invalidExport(_) {
            // The store stays empty.
        }
        #expect(try await LeaveUnsortedFixture.snapshot(phone) == before)
    }

    @Test(arguments: Array(1...14))
    func olderBackupsKeepCategorisedPaymentsAndOrdinaryUnsortedPayments(schema: Int) async throws {
        let phone = try await PhoneCountingTests.backend()
        let rows = [
            LeaveUnsortedFixture.payment("p1", "Fiktiv Papier", category: "groceries", source: .manual),
            LeaveUnsortedFixture.payment("p2", "Fiktiv Porzellan", amount: "-18.00"),
        ]
        let backup = LeaveUnsortedFixture.backup(rows, schema: schema)
        let bytes = try backup.encoded()
        let decoded = try LedgerExport.decode(bytes)
        #expect(decoded.schema == schema && decoded.payments == backup.payments)
        try await phone.restore(bytes)
        let actual = try await phone.ledger.allStoredPayments()
        #expect(actual.count == rows.count)
        for row in rows {
            let saved = try #require(actual.first { $0.id == row.id })
            #expect(saved.category == row.category && saved.categorySource == row.categorySource)
            #expect(saved.amount == row.amount)
        }
        let store = try await LeaveUnsortedFixture.dashboard(phone)
        #expect(Set(store.quickSortGroups.flatMap(\.ids)) == ["p2"])
        #expect(store.dashboard?.total.expense == 28)
    }
}
