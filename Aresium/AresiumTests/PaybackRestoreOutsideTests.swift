import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.serialized)
struct PaybackRestoreOutsideTests {
    private let firstDay = "2025-10-30"
    private let laterDay = "2025-11-02"
    private let account = LedgerAccount(id: "fictional-refunds", name: "Fictional Bank")

    private func payment(_ id: String, _ amount: String, day: String = "2025-10-10",
                         category: String = "other", currency: String = "EUR",
                         links: [LedgerPayback]? = nil) -> LedgerPayment {
        LedgerPayment(id: id, account: account.id, source: "bank", externalId: "fictional-" + id,
                      bookingDate: day, amount: amount, currency: currency, text: "Fictional booking " + id,
                      counterparty: "Fictional " + id, category: category, categorySource: .manual,
                      extraCategories: [], sequence: 0, paysBack: links)
    }

    private func link(_ target: String, _ amount: String) -> LedgerPayback {
        LedgerPayback(payment: target, amount: amount)
    }

    private func file(_ rows: [LedgerPayment], schema: Int = 10) -> LedgerExport {
        let categories = ["other", "groceries", "salary"].enumerated().map {
            ChosenCategory(id: $0.element, order: $0.offset)
        }
        return LedgerExport(schema: schema, exported: firstDay, accounts: [account], payments: rows,
                            categories: categories, learned: [], layouts: [])
    }

    private var oversubscribedPayments: [LedgerPayment] {
        var groceries = payment("z-groceries", "-30.00", day: "2025-09-29", category: "groceries")
        groceries.extraCategories = ["other"]
        groceries.raw = .object(["Fictional slip": .string("shelf 4")])
        let rows = [
            groceries,
            payment("a-supplies", "-40.00"),
            payment("over-payer", "10.00", category: "salary",
                    links: [link("z-groceries", "7.5"), link("a-supplies", "6.50")]),
            payment("over-purchase", "-10.00", category: "groceries"),
            payment("first-share", "20.00", day: "2025-10-11", links: [link("over-purchase", "6")]),
            payment("second-share", "20.00", day: "2025-10-12", links: [link("over-purchase", "7.00")]),
            payment("active-purchase", "-25.00", day: "2025-09-30", category: "groceries"),
            payment("future-purchase", "-30.00", day: laterDay),
            payment("active-payer", "30.00", links: [link("active-purchase", "8.00"), link("future-purchase", "12.00")]),
            payment("spare-payer", "50.00", category: "salary"),
            payment("spare-purchase", "-30.00", day: "2025-10-13"),
            payment("another-purchase", "-25.00", day: "2025-10-14")
        ]
        // As the app numbers them: payments of one day have no order of their own without it.
        return rows.enumerated().map { index, row in
            var row = row
            row.sequence = index + 1
            return row
        }
    }

    private func oldStore() async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend()
        let rows = oversubscribedPayments
        let unlinked = rows.map { row in
            var row = row
            row.paysBack = nil
            return row
        }
        try await phone.restore(file(unlinked).encoded())
        try await phone.ledger.remember(["fictional pantry": "groceries"])
        // A store that already holds the links is the reference for what a restore should show.
        for row in rows where row.paysBack != nil {
            try await phone.ledger.seedStoredPaybacks(id: row.id, links: #require(row.paysBack))
        }
        try await phone.refresh()
        return phone
    }

    private func exportForSchema(_ schema: Int, from source: PhoneBackend) async throws -> LedgerExport {
        let exported = try await source.export()
        return schema < 11 ? exported.beforeImportHistory(schema: schema)
            : schema < 13 ? exported.beforeHomeCurrency(schema: schema) : schema < 14 ? exported.beforeFileAccounts() : exported
    }

    private func restored(_ backup: LedgerExport, engine: AresiumEngine? = nil) async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend(engine: engine)
        phone.today = { firstDay }
        try await phone.restore(backup.encoded())
        return phone
    }

    @Test(arguments: Array(7...13))
    func restoresBothKindsOfOverageInEverySchema(schema: Int) async throws {
        let source = try await oldStore()
        let backup = try await exportForSchema(schema, from: source)
        let phone = try await restored(backup, engine: source.engine)

        #expect(try await phone.ledger.payment("over-payer")?.paysBack ==
                [link("z-groceries", "7.5"), link("a-supplies", "6.50")])
        #expect(try await phone.ledger.payment("first-share")?.paysBack == [link("over-purchase", "6")])
        #expect(try await phone.ledger.payment("second-share")?.paysBack == [link("over-purchase", "7.00")])
    }

    @Test(arguments: Array(7...13))
    func preservesPaymentFieldsAndOtherBackupData(schema: Int) async throws {
        let source = try await oldStore()
        let backup = try await exportForSchema(schema, from: source)
        let phone = try await restored(backup, engine: source.engine)
        let exported = try await phone.export()
        // Earlier schemas recorded neither import membership nor the home currency. Compare the fields their backups carry.
        var comparable = schema < 11 ? exported.beforeImportHistory(schema: schema)
            : schema < 13 ? exported.beforeHomeCurrency(schema: schema) : schema < 14 ? exported.beforeFileAccounts() : exported
        comparable.exported = backup.exported
        #expect(comparable == backup)
    }

    @Test(arguments: [7, 12, 13], [true, false])
    func oldAndRestoredStoresShowTheSameNumbersAsDaysAdvance(schema: Int, subtractPaybacks: Bool) async throws {
        let source = try await oldStore()
        let phone = try await restored(try await exportForSchema(schema, from: source), engine: source.engine)
        for backend in [source, phone] {
            backend.setOwnNames(false)
            backend.setSubtractPaybacks(subtractPaybacks)
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        for day in [firstDay, laterDay] {
            source.today = { day }
            phone.today = { day }
            try await source.refresh()
            try await phone.refresh()
            let before = try await source.dashboard(language: .english)
            let after = try await phone.dashboard(language: .english)
            #expect(try encoder.encode(after.total) == encoder.encode(before.total), "Totals and categories on \(day)")
            #expect(try encoder.encode(after.byMonth) == encoder.encode(before.byMonth), "Months on \(day)")
            #expect(try encoder.encode(after.transactions) == encoder.encode(before.transactions), "Payments on \(day)")
            #expect(after.paybacksIgnored == before.paybacksIgnored, "Ignored links on \(day)")
            #expect(after.suspendedPaybacks == before.suspendedPaybacks, "Suspended links on \(day)")

            let active = try #require(after.transactions.first { $0.id == "active-payer" })
            if day == firstDay {
                #expect(after.suspendedPaybacks == [SuspendedPayback(from: "active-payer", to: "future-purchase")])
                #expect(active.paysBack?.map(\.payment) == ["active-purchase"])
            } else {
                #expect(after.suspendedPaybacks == [])
                #expect(Set(active.paysBack?.map(\.payment) ?? []) == ["active-purchase", "future-purchase"])
            }
        }
    }

    @Test func aReexportFromAnOlderBackupRestoresTheSameStore() async throws {
        let source = try await oldStore()
        let legacy = try await source.export().beforeImportHistory(schema: 7)
        let first = try await restored(legacy, engine: source.engine)
        let exported = try await first.export()
        let second = try await restored(exported, engine: source.engine)
        var reexported = try await second.export()
        reexported.exported = exported.exported
        #expect(reexported == exported)
    }

    enum LinkFault: CaseIterable {
        case zero, negative, nonnumeric, thirdDecimal, missingTarget, repeatedTarget
        case moneyOutPayer, moneyInTarget, foreignPayer, foreignTarget
        case savingsPayer, savingsTarget, ownTransferPayer, ownTransferTarget

        var amount: String {
            switch self {
            case .zero: "0.00"
            case .negative: "-1.00"
            case .nonnumeric: "no amount"
            case .thirdDecimal: "1.001"
            default: "5.00"
            }
        }

        func category(payer: Bool) -> String {
            switch (self, payer) {
            case (.savingsPayer, true), (.savingsTarget, false): CategoryCatalog.savings
            case (.ownTransferPayer, true), (.ownTransferTarget, false): CategoryCatalog.ownTransfers
            default: "other"
            }
        }
    }

    @Test(arguments: LinkFault.allCases)
    func aBadLinkRejectsTheWholeBackup(fault: LinkFault) async throws {
        let rows = [
            payment("unrelated-purchase", "-10.00"),
            payment("unrelated-payer", "10.00", links: [link("unrelated-purchase", "4.00")]),
            payment("purchase", fault == .moneyInTarget ? "25.00" : "-25.00",
                    category: fault.category(payer: false), currency: fault == .foreignTarget ? "USD" : "EUR"),
            payment("payer", fault == .moneyOutPayer ? "-20.00" : "20.00",
                    category: fault.category(payer: true), currency: fault == .foreignPayer ? "USD" : "EUR")
        ]
        let source = try await PhoneCountingTests.backend()
        try await source.ledger.restore(file(rows), catalog: #require(source.catalog))
        let control = try await source.export()
        var damaged = control
        let payer = try #require(damaged.payments.firstIndex { $0.id == "payer" })
        let bad = link(fault == .missingTarget ? "absent-purchase" : "purchase", fault.amount)
        damaged.payments[payer].paysBack = fault == .repeatedTarget ? [bad, link("purchase", "3.00")] : [bad]

        let phone = try await PhoneCountingTests.backend(engine: source.engine)
        try await expectRejected(damaged, by: phone)
        let unrelated = try #require(damaged.payments.firstIndex { $0.id == "unrelated-payer" })
        damaged.payments[unrelated].paysBack = [link("unrelated-purchase", "11.00")]
        try await expectRejected(damaged, by: phone)
        try await phone.restore(control.encoded())
        #expect(try await phone.ledger.payments().count == rows.count)
    }

    @Test(arguments: Array(1...6))
    func aSchemaWithoutPaybackLinksRejectsABackupThatContainsOne(schema: Int) async throws {
        let rows = [payment("purchase", "-25.00"), payment("payer", "20.00")]
        let control = file(rows, schema: schema)
        var damaged = control
        damaged.payments[1].paysBack = [link("purchase", "5.00")]

        let phone = try await PhoneCountingTests.backend()
        try await expectRejected(damaged, by: phone)
        try await phone.restore(control.encoded())
        #expect(try await phone.ledger.payments().count == rows.count)
    }

    private func expectRejected(_ backup: LedgerExport, by phone: PhoneBackend) async throws {
        let data = try backup.encoded()
        do {
            try await phone.restore(data)
            Issue.record("A backup with an invalid payback link restored")
        } catch LedgerError.invalidExport {
        } catch {
            Issue.record("Expected an invalid export error, got \(error)")
        }
        #expect(try await phone.ledger.summary().isEmpty)
        #expect(try await phone.ledger.payments().isEmpty)
        #expect(try await phone.ledger.importRecords().isEmpty)
    }

    @Test func singleWritesRespectBothLimitsAndRemovingALinkFreesItsAmount() async throws {
        let phone = try await restored(file(oversubscribedPayments))
        let before = try await phone.export()
        await #expect(throws: PaybackError.self) {
            _ = try await phone.setPayback(from: "over-payer", to: "spare-purchase", amount: 0.01)
        }
        await #expect(throws: PaybackError.self) {
            _ = try await phone.setPayback(from: "spare-payer", to: "over-purchase", amount: 0.01)
        }
        #expect(try await phone.export().payments == before.payments)

        _ = try await phone.removePayback(from: "over-payer", to: "a-supplies")
        #expect(try await phone.ledger.payment("over-payer")?.paysBack == [link("z-groceries", "7.5")])
        #expect(try await phone.paybackState(for: "over-payer")?.rest == 2.50)
        await #expect(throws: PaybackError.payerLimit) {
            _ = try await phone.setPayback(from: "over-payer", to: "spare-purchase", amount: 2.51)
        }
        _ = try await phone.setPayback(from: "over-payer", to: "spare-purchase", amount: 2.50)
        #expect(try await phone.paybackState(for: "over-payer")?.rest == 0)
    }

    @Test(arguments: [true, false])
    func batchWritesAllocateOnlyFreeAmounts(selectingPayers: Bool) async throws {
        let phone = try await restored(file(oversubscribedPayments))
        let before = try await phone.export()
        let group = try #require(try await phone.paybackGroup(ids: selectingPayers
            ? ["over-payer", "spare-payer"] : ["over-purchase", "spare-purchase", "another-purchase"]))
        let result = try await phone.setPaybacks(group: group, others: selectingPayers
            ? ["spare-purchase", "another-purchase"] : ["spare-payer"])
        #expect(result.linked == 50 && result.stillOpen == 5 && result.staysIncome == 0)
        #expect(try await phone.ledger.payment("spare-payer")?.paysBack ==
                [link("spare-purchase", "30.00"), link("another-purchase", "20.00")])
        let after = try await phone.export()
        let existing = ["over-payer", "first-share", "second-share"]
        #expect(after.payments.filter { existing.contains($0.id) } == before.payments.filter { existing.contains($0.id) })
    }

    // The second case holds the largest amount one link can have, often enough that each end's sum passes Int64.max cents.
    @Test(arguments: zip(["0.01", "90071992547409.91"], [128, 1_100]))
    func manyLinksAtBothEndsCanBeRestoredAndDisplayed(amount: String, count: Int) async throws {
        let indices = 0..<count
        let outgoing = indices.map { link("purchase-\($0)", amount) }
        let purchases = indices.map { payment("purchase-\($0)", "-0.01") }
        let payers = indices.map { payment("payer-\($0)", "0.01", links: [link("busy-purchase", amount)]) }
        let rows = purchases + payers + [
            payment("busy-payer", "0.01", links: outgoing + [link("busy-purchase", amount)]),
            payment("busy-purchase", "-0.01"),
            payment("free-payer", "5.00"),
            payment("free-purchase", "-8.00")
        ]
        let phone = try await restored(file(rows))
        let backup = try await phone.export()
        #expect(backup.payments.count == rows.count)
        #expect(backup.payments.first { $0.id == "busy-payer" }?.paysBack == outgoing + [link("busy-purchase", amount)])
        #expect(backup.payments.filter { $0.paysBack?.contains(link("busy-purchase", amount)) == true }.count == indices.count + 1)

        let dashboard = try await phone.dashboard()
        #expect(dashboard.total.expense.isFinite && dashboard.total.expense >= 8)
        #expect(dashboard.total.income.isFinite && dashboard.total.income >= 5)
        for id in ["busy-payer", "busy-purchase"] {
            let detail = try await phone.transactionDetail(id: id)
            let state = try await phone.paybackState(for: id)
            let content = PaybackSectionContent(detail: detail, state: state, language: .english)
            let counted: Double? = detail.countedAmount
            #expect(counted?.isFinite == true)
            #expect(state?.rest == 0)
            #expect(content.links.allSatisfy { entry in
                let linked: Double? = entry.linkedAmount
                return linked.map { $0.isFinite && $0 > 0 } == true
            })
        }

        let store = DashboardStore(phone: phone)
        await store.reload()
        let group = try #require(try await store.paybackGroup(ids: ["busy-purchase", "free-purchase"]))
        #expect(group.totalRest == 8)
        let plan = try await store.paybackPlan(group: group, others: ["free-payer"])
        #expect(plan.stillOpen == 3 && plan.staysIncome == 0)
        let summary = PaybackPlanSummary(plan: plan,
            transactions: Dictionary(uniqueKeysWithValues: dashboard.transactions.map { ($0.id, $0) }),
            now: try #require(ReceiptDay.date(firstDay)), language: .english)
        #expect(summary.rows.map(\.amount) == [5])
        #expect(summary.left == "€3.00 still open.")
    }
}

private extension PhoneLedger {
    func seedStoredPaybacks(id: String, links: [LedgerPayback]) throws {
        let payment = try #require(try storedPayment(id))
        payment.paysBack = links
        try saveChanges()
    }
}
