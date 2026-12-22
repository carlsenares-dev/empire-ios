import Foundation
import SwiftData
import Testing
@testable import Aresium

@MainActor
enum HomeCurrencyTestData {
    static let account = LedgerAccount(id: "fictional-orchard", name: "Orchard Bank")
    static let day = "2025-10-04"

    static func currency(_ code: String) throws -> HomeCurrency {
        try #require(HomeCurrency.all.first { $0.code == code })
    }

    static func row(_ key: String, _ amount: String, _ currency: String,
                    day: String = HomeCurrencyTestData.day, balance: String? = nil, text: String? = nil) -> BankTxn {
        BankTxn(externalId: key, bookingDate: day, amount: amount, balance: balance, currency: currency,
                description: text ?? "Orchard booking \(key)")
    }

    static func add(_ rows: [BankTxn], to phone: PhoneBackend, as name: String, id: UUID = UUID(),
                    order: Int = 1, home: HomeCurrency = HomeProposal.current,
                    problems: [StatementProblem]? = nil) async throws -> AddedPayments {
        try await phone.ledger.add(BankFile(format: "csv", transactions: rows, statementProblems: problems),
                                   account: account, fileName: name, attemptID: id, home: home,
                                   at: Date(timeIntervalSinceReferenceDate: 700_000_000 + Double(order)))
    }

    static func stored(_ id: String, _ amount: String, _ currency: String, importID: UUID,
                       day: String = HomeCurrencyTestData.day, sequence: Int = 1, category: String? = nil) -> LedgerPayment {
        let key = LedgerPayment.key(account: account.id, source: "bank", externalId: id)
        return LedgerPayment(id: id, account: account.id, source: "bank", externalId: id, bookingDate: day,
                             amount: amount, currency: currency, text: "Orchard booking \(id)", raw: .null,
                             category: category, categorySource: category == nil ? .none : .manual,
                             extraCategories: [], sequence: sequence, importIDs: [importID], keyImports: [key: [importID]])
    }

    static func record(_ id: UUID, count: Int) -> LedgerImport {
        LedgerImport(id: id, account: account.id, fileName: "orchard.csv",
                     importedAt: Date(timeIntervalSinceReferenceDate: 700_000_000),
                     earlier: false, newCount: count, alreadyCount: 0, markedCount: 0)
    }
}

@MainActor
@Suite(.serialized)
struct HomeCurrencyStoreOutsideTests {
    private typealias Fixtures = HomeCurrencyTestData

    @Test func anOlderStoreKeepsItsPaymentsAndLinksWhenHomeChangesAndReturns() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let importID = UUID()
        var expense = Fixtures.stored("market", "-47.25", "EUR", importID: importID, category: "groceries")
        expense.ownName = "Orchard Market"
        var payer = Fixtures.stored("repayment", "20.00", "EUR", importID: importID, day: "2025-10-06", sequence: 2)
        payer.paysBack = [LedgerPayback(payment: expense.id, amount: "12.00")]
        let payments = [expense, payer]
        let account = Fixtures.account
        let record = Fixtures.record(importID, count: payments.count)
        try await Task.detached {
            try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
            let schema = Schema(versionedSchema: LedgerSchemaV10.self)
            let configuration = ModelConfiguration("Aresium", schema: schema, url: storage.storeURL, cloudKitDatabase: .none)
            let context = ModelContext(try ModelContainer(for: schema, configurations: configuration))
            context.insert(LedgerSchemaV10.Account(id: account.id, name: account.name, iban: nil, bank: nil, currency: "EUR"))
            context.insert(LedgerSchemaV10.Chosen(id: "groceries", customName: nil, order: 0))
            context.insert(LedgerSchemaV10.ImportRecord(record))
            for payment in payments { context.insert(LedgerSchemaV10.Payment(payment)) }
            try context.save()
        }.value

        try await HomeProposal.$region.withValue(Locale.Region("GB")) {
            try await HomeCurrency.$screen.withValue(.init()) {
                let ledger = try await Task.detached {
                    try HomeProposal.$region.withValue(Locale.Region("GB")) { try storage.open() }
                }.value
                let phone = PhoneBackend(ledger: ledger, engine: try PhoneTest.engine(), defaults: PhoneTest.defaults())
                phone.today = { "2025-10-30" }
                try await phone.load()
                let store = DashboardStore(phone: phone)
                await store.reload()
                let original = try await phone.export()
                #expect(original.homeCurrency == "EUR")
                #expect(original.imports == [record])
                #expect(Set(original.payments.map(\.id)) == Set(payments.map(\.id)))
                for input in payments {
                    let found = try #require(original.payments.first { $0.id == input.id })
                    #expect(found.amount == input.amount && found.currency == input.currency)
                    #expect(found.category == input.category && found.categorySource == input.categorySource)
                    #expect(found.ownName == input.ownName && found.paysBack == input.paysBack)
                    #expect(found.importIDs == input.importIDs && found.homeAtImport == nil)
                }
                #expect(store.dashboard?.total.expense == 35.25 && store.dashboard?.total.income == 8)

                var sorts = 0
                phone.beforeSort = { sorts += 1 }
                try await store.changeHome(to: Fixtures.currency("GBP"))
                #expect(HomeCurrency.current.code == "GBP")
                #expect(store.dashboard?.total.expense == 0 && store.dashboard?.total.income == 0)
                var inPounds = try await phone.export()
                #expect(inPounds.homeCurrency == "GBP")
                inPounds.homeCurrency = "EUR"
                #expect(inPounds == original)

                try await store.changeHome(to: .euro)
                #expect(sorts == 0)
                #expect(store.dashboard?.total.expense == 35.25 && store.dashboard?.total.income == 8)
                #expect(try await phone.export() == original)
                await phone.ledger.end()
                let reopened = try await PhoneTest.backend(storage: storage)
                #expect(try await reopened.export() == original)
                await reopened.ledger.end()
            }
        }
    }

    @Test(arguments: [false, true])
    func overlappingImportsKeepTheBookingAndItsPayback(deletingFirstImport: Bool) async throws {
        let gbp = try Fixtures.currency("GBP")
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        let first = UUID(), second = UUID()
        let purchase = Fixtures.row("market", "-83.45", "GBP")
        let refund = Fixtures.row("share", "21.30", "GBP", day: "2025-10-05")
        let initial = try await Fixtures.add([purchase, refund], to: phone, as: "first.csv", id: first, home: gbp)
        #expect(initial.firstHome == gbp)
        let rows = try await phone.ledger.payments()
        let debit = try #require(rows.first { $0.externalId == purchase.externalId })
        let credit = try #require(rows.first { $0.externalId == refund.externalId })
        _ = try await phone.switchCategory(id: debit.id, to: "Groceries")
        _ = try await phone.setPayback(from: credit.id, to: debit.id, amount: 20)
        #expect(try await phone.dashboard().total.expense == 63.45)

        _ = try await phone.setHomeCurrency(.euro)
        let wrongCurrency = Fixtures.row("market", "-99.45", "EUR", balance: "800.00")
        let overlap = try await Fixtures.add([wrongCurrency, refund], to: phone, as: "second.csv", id: second, order: 2)
        #expect(overlap.already == 2 && overlap.added == 0)
        #expect(overlap.keptOtherCurrency == 1 && overlap.changedAmount == 0)
        #expect(try await phone.dashboard().total.expense == 0)

        let restored = try await PhoneCountingTests.backend(engine: phone.engine)
        try await restored.restore(try await phone.export().encoded())
        let removed = deletingFirstImport ? first : second
        let retained = deletingFirstImport ? second : first
        let plan = try await restored.deletionPlan(removed)
        #expect(plan.retainedIn.map(\.id) == [retained])
        try await restored.deleteImport(removed, plan: plan)
        let kept = try #require(try await restored.payment(debit.id))
        let keptCredit = try #require(try await restored.payment(credit.id))
        #expect(kept.currency == "GBP" && kept.amount == "-83.45" && kept.homeAtImport == "GBP")
        #expect(kept.category == "groceries" && kept.categorySource == .manual)
        #expect(kept.bankBalance == nil && kept.balanceEvidence?.isEmpty != false)
        #expect(keptCredit.currency == "GBP" && keptCredit.amount == "21.30" && keptCredit.homeAtImport == "GBP")
        #expect(kept.importIDs == [retained] && keptCredit.importIDs == [retained])
        #expect(keptCredit.paysBack == [LedgerPayback(payment: debit.id, amount: "20.00")])
        _ = try await restored.setHomeCurrency(gbp)
        let dashboard = try await restored.dashboard()
        #expect(dashboard.total.expense == 63.45)
        #expect(abs(dashboard.total.income - 1.30) < 0.000001)
    }

    @Test(arguments: [false, true])
    func disagreeingSplitRefusesTheWholeFile(aliasFirst: Bool) async throws {
        let gbp = try Fixtures.currency("GBP")
        let phone = try await PhoneCountingTests.backend()
        let main = Fixtures.row("market-card", "-25.00", "GBP", text: "Orchard market card")
        let alternate = Fixtures.row("market-table", "-25.00", "GBP", text: "Orchard produce order")
        let first = try await Fixtures.add([main], to: phone, as: "card.csv", home: gbp)
        let second = try await Fixtures.add([alternate], to: phone, as: "table.csv", order: 2)
        try #require(second.marked == 1)
        let kept = try #require(first.newIDs.first)
        try await phone.answerImportMark(#require(second.newIDs.first), keeping: kept)
        let before = try await phone.export()
        let conflicting = Fixtures.row("market-table", "-25.00", "EUR", balance: "500.00",
                                   text: "Orchard produce order")
        let rows = aliasFirst ? [conflicting, main] : [main, conflicting]
        let unrelated = Fixtures.row("bus", "-4.00", "GBP", day: "2025-10-08")
        await #expect(throws: LedgerError.importDisagrees) {
            try await Fixtures.add([unrelated] + rows, to: phone, as: "combined.csv", order: 3)
        }
        #expect(try await phone.export() == before)

        let corrected = Fixtures.row("market-table", "-26.00", "GBP", day: "2025-10-07",
                                 text: "Orchard produce order")
        let split = try await Fixtures.add([main, corrected, unrelated], to: phone, as: "corrected.csv", order: 4)
        #expect(split.added == 2 && split.already == 1)
        #expect(try await phone.payment(kept)?.amount == "-25.00")
        #expect(try await phone.dashboard().total.expense == 55)
    }

    @Test func aSplitKeepsTheJointBalanceWithTheBookingItDescribes() async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        let first = UUID(), copy = UUID(), combined = UUID()
        var original = Fixtures.stored("market-card", "-25.00", "EUR", importID: first, category: "groceries")
        original.ownName = "Orchard Produce"
        let alternate = Fixtures.row("market-table", "-27.00", "EUR", day: "2025-10-07")
        let aliasKey = LedgerPayment.key(account: Fixtures.account.id, source: "bank", externalId: alternate.externalId)
        original.importIDs = [first, copy]
        original.keyImports?[aliasKey] = [copy]
        original.balanceEvidence = [ImportBalanceEvidence(cents: 90_125, suppliers: [first, copy])]
        let second = LedgerImport(id: copy, account: Fixtures.account.id, fileName: "table.csv",
                                  importedAt: Date(timeIntervalSinceReferenceDate: 700_000_001),
                                  earlier: false, newCount: 1, alreadyCount: 0, markedCount: 1)
        let old = LedgerExport(schema: 12, exported: Fixtures.day, accounts: [Fixtures.account], payments: [original],
                               categories: [ChosenCategory(id: "groceries", order: 0)], learned: [], layouts: [],
                               imports: [Fixtures.record(first, count: 1), second])
        try await phone.restore(old.encoded())
        let split = try await Fixtures.add([Fixtures.row("market-card", "-25.00", "EUR"), alternate],
                                           to: phone, as: "both.csv", id: combined, order: 2)
        #expect(split.added == 1 && split.already == 1)
        let newID = try #require(split.newIDs.first)
        let backup = try await phone.export()
        let restored = try await PhoneCountingTests.backend(engine: phone.engine)
        try await restored.restore(backup.encoded())

        let kept = try #require(try await restored.payment(original.id))
        let separate = try #require(try await restored.payment(newID))
        #expect(kept.ownName == "Orchard Produce" && kept.category == "groceries")
        #expect(kept.balanceEvidence == [ImportBalanceEvidence(cents: 90_125, suppliers: [first])])
        #expect(separate.amount == "-27.00" && separate.balanceEvidence?.isEmpty != false)
        #expect(try await restored.dashboard().total.expense == 52)
        try await restored.deleteImport(combined, plan: restored.deletionPlan(combined))
        try await restored.deleteImport(copy, plan: restored.deletionPlan(copy))
        #expect(try await restored.payment(original.id)?.balanceEvidence == kept.balanceEvidence)
        #expect(try await restored.dashboard().total.expense == 25)
    }
}
