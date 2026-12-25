import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.serialized)
struct HomeCurrencyBackupOutsideTests {
    private typealias Fixtures = HomeCurrencyTestData

    private func oldBackup(schema: Int) -> LedgerExport {
        let importID = UUID()
        let expense = Fixtures.stored("market", "-38.50", "EUR", importID: importID, category: "groceries")
        var payer = Fixtures.stored("refund", "15.00", "EUR", importID: importID, day: "2025-10-05", sequence: 2)
        payer.paysBack = [LedgerPayback(payment: expense.id, amount: "12.50")]
        let foreign = Fixtures.stored("ticket", "-7.234", "KWD", importID: importID, day: "2025-10-06", sequence: 3)
        var account = Fixtures.account
        if schema == 12 {
            account.typedBalance = TypedBalance(day: "2025-10-07", cents: 10_987)
        }
        return LedgerExport(schema: schema, exported: Fixtures.day, accounts: [account], payments: [expense, payer, foreign],
                            categories: [ChosenCategory(id: "groceries", order: 0)], learned: [], layouts: [],
                            imports: [Fixtures.record(importID, count: 3)])
    }

    @Test(arguments: [11, 12])
    func legacyBackupRestoresOverAnEmptyStoresHome(schema: Int) async throws {
        try await HomeProposal.$region.withValue(Locale.Region("JP")) {
            let phone = try await PhoneCountingTests.backend()
            _ = try await phone.setHomeCurrency(Fixtures.currency("JPY"))
            let input = oldBackup(schema: schema)
            try await phone.restore(input.encoded())
            let current = try await phone.export()
            #expect(current.schema == LedgerExport.currentSchema && current.homeCurrency == "EUR")
            #expect(current.accounts == input.accounts && current.imports == input.imports)
            #expect(current.payments.allSatisfy { $0.homeAtImport == nil })
            #expect(current.payments.count == input.payments.count)
            for payment in input.payments {
                let restored = try #require(current.payments.first { $0.id == payment.id })
                #expect(restored.currency == payment.currency && restored.amount == payment.amount)
                #expect(restored.category == payment.category && restored.paysBack == payment.paysBack)
                #expect(restored.importIDs == payment.importIDs)
            }
            let dashboard = try await phone.dashboard()
            #expect(dashboard.homeCurrency == .euro)
            #expect(dashboard.total.expense == 26 && dashboard.total.income == 2.50)

            let restored = try await PhoneCountingTests.backend(engine: phone.engine)
            try await restored.restore(current.encoded())
            #expect(try await restored.export() == current)
        }
    }

    @Test(arguments: [11, 12])
    func anOldBackupWithANewCurrencyFieldChangesNothing(schema: Int) async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await phone.setHomeCurrency(Fixtures.currency("JPY"))
        let before = try await phone.export()
        var old = oldBackup(schema: schema)
        old.receipts = [LedgerReceipt(id: "orchard-cash", date: Fixtures.day, time: nil, shop: "Orchard",
                                      total: "8.00", currency: "EUR", euroAmount: nil, method: .cash,
                                      category: nil, categorySource: .none, rows: [], from: "text",
                                      paymentID: nil, created: Date(timeIntervalSinceReferenceDate: 700_000_000))]
        let data = try old.encoded()
        let control = try await PhoneCountingTests.backend(engine: phone.engine)
        try await control.restore(data)
        let original = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["homeCurrency", "homeAtImport", "balanceBreaks", "homeAmountCurrency"] {
            var invalid = original
            switch key {
            case "homeAtImport", "balanceBreaks", "homeAmountCurrency":
                let collections = ["homeAtImport": "payments", "balanceBreaks": "imports", "homeAmountCurrency": "receipts"]
                let collection = try #require(collections[key])
                var rows = try #require(original[collection] as? [[String: Any]])
                rows[0][key] = NSNull()
                invalid[collection] = rows
            default:
                invalid[key] = NSNull()
            }
            let bytes = try JSONSerialization.data(withJSONObject: invalid)
            await #expect(throws: LedgerError.self, "\(key) in schema \(schema)") {
                try await phone.restore(bytes)
            }
            #expect(try await phone.export() == before)
        }
    }

    @Test func aPoundBackupRestoresIntoAnotherStore() async throws {
        let gbp = try Fixtures.currency("GBP")
        let source = try await PhoneCountingTests.backend()
        _ = try await Fixtures.add([Fixtures.row("train", "-36.80", "GBP")], to: source, as: "train.csv", home: gbp)
        let backup = try await source.export()
        let target = try await PhoneCountingTests.backend(engine: source.engine)
        try await target.restore(backup.encoded())
        #expect(try await target.export() == backup)
        #expect(try await target.dashboard().total.expense == 36.80)
    }

    @Test func aBackupKeepsTypedCurrencyAmountsAndStatementBreaks() async throws {
        let gbp = try Fixtures.currency("GBP")
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        let importID = UUID()
        let firstDay = "2025-10-01", lastDay = "2025-10-03"
        let statementProblem = StatementProblem(reason: "unreadable booking", firstDay: firstDay, lastDay: lastDay,
                                                currencies: ["GBP"])
        _ = try await Fixtures.add([
            Fixtures.row("market", "-18.00", "GBP"),
            Fixtures.row("euro-fare", "-3.00", "EUR", day: "2025-10-05"),
            Fixtures.row("ticket", "-7.234", "KWD", day: "2025-10-06")
        ], to: phone, as: "statement.csv", id: importID, home: gbp, problems: [statementProblem])
        let balance = TypedBalance(day: "2025-10-07", cents: 15_437, currency: "GBP")
        let token = await phone.ledger.batchObserver().token
        _ = try await phone.ledger.setTypedBalance(balance, accountID: Fixtures.account.id, today: "2025-10-30", matching: token)
        let receipt = LedgerReceipt(id: "cash-market", date: "2025-10-08", time: nil, shop: "Orchard Stalls",
                                    total: "14.80", currency: "CHF", euroAmount: "8.75", method: .cash,
                                    category: "groceries", categorySource: .manual, rows: [], from: "text",
                                    paymentID: nil, created: Date(timeIntervalSinceReferenceDate: 700_000_001),
                                    homeAmountCurrency: "GBP")
        try await phone.ledger.addReceipt(receipt)

        let backup = try await phone.export()
        #expect(backup.homeCurrency == "GBP" && backup.accounts.first?.typedBalance == balance)
        #expect(backup.receipts.first?.homeAmountCurrency == "GBP")
        #expect(backup.imports.first?.balanceBreaks == [CurrencyBreak(currency: "GBP", firstDay: firstDay, lastDay: Fixtures.day)],
                "The GBP window spans its problem dates and GBP bookings.")
        let restored = try await PhoneCountingTests.backend(engine: phone.engine)
        try await restored.restore(backup.encoded())
        #expect(try await restored.export() == backup)
        #expect(try await restored.dashboard().total.expense == 26.75)
        #expect(try await restored.dashboard().typedBalanceAccounts == [Fixtures.account.id])
        _ = try await restored.setHomeCurrency(.euro)
        #expect(try await restored.dashboard().total.expense == 3)
        #expect(try await restored.dashboard().typedBalanceAccounts.isEmpty)
        _ = try await restored.setHomeCurrency(gbp)
        #expect(try await restored.dashboard().total.expense == 26.75)
        #expect(try await restored.export() == backup)

        try await restored.deleteImport(importID, plan: restored.deletionPlan(importID))
        let remaining = try await restored.export()
        #expect(remaining.payments.isEmpty && remaining.receipts.first?.homeAmountCurrency == "GBP")
        #expect(try await restored.dashboard().total.expense == 8.75)
    }
}
