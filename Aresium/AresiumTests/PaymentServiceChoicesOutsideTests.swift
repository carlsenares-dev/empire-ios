import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.ownHomeCurrency)
struct PaymentServiceChoicesOutsideTests {
    @Test(arguments: [false, true])
    func aLearnedReceiptExclusionNeedsTheSameBankSpelling(sameSpelling: Bool) async throws {
        let phone = try await PhoneTest.backend(chosen: ["hobbies"])
        let receiptShop = "Vellum Amber Atelier"
        let bankShop = sameSpelling ? receiptShop : "Vellum Copper Atelier"
        _ = try await phone.importFiles([PhoneTest.vrBank([
            ("08.10.2025", bankShop, "Bookbinding supplies", -2350),
            ("09.10.2025", "Aspen Wickery", "Candle", -1650),
        ])])
        let bank = try await payment(-23.50, at: phone)
        try #require(bank.category == nil)
        let rule = ["vellum amber atelier": CategoryCatalog.savings]
        try await phone.ledger.remember(rule)
        let preset = try await phone.learnedCategory(forShop: receiptShop)
        try #require(preset == CategoryCatalog.savings)

        _ = try await phone.saveReceipt(ReceiptDraft(date: "2025-10-08", shop: receiptShop, total: 23.50,
            currency: "EUR", method: .card, category: preset, categorySource: .learned, rows: [], from: "text"))
        let receipt = try #require(try await phone.receipts().first)
        if receipt.paymentID == nil { _ = try await phone.join(receipt: receipt, to: bank.id) }
        #expect(try await phone.receipt(receipt.id)?.paymentID == bank.id)
        #expect(try await phone.receipt(receipt.id)?.category == CategoryCatalog.savings)
        #expect(try await phone.payment(bank.id)?.category == (sameSpelling ? CategoryCatalog.savings : nil))
        let expectedSource: CategorySource = sameSpelling ? .receipt : .none
        #expect(try await phone.payment(bank.id)?.categorySource == expectedSource)
        #expect(try await phone.ledger.learned() == rule)
        #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == (sameSpelling ? 16.50 : 40))
    }

    /// A payment follows its receipt's category as long as the receipt gave it.
    @Test func editingAReceiptJoinedToAServiceChangesOnlyItsPurchase() async throws {
        let phone = try await PhoneTest.backend(chosen: ["hobbies"])
        _ = try await phone.importFiles([PhoneTest.vrBank([
            ("08.10.2025", "SumUp", "Counter purchase", -2425),
            ("09.10.2025", "SumUp", "Counter purchase", -3675),
        ])])
        let joined = try await payment(-24.25, at: phone)
        let other = try await payment(-36.75, at: phone)
        try #require(joined.category == nil && other.category == nil)
        var draft = ReceiptDraft(date: "2025-10-08", shop: "Cinder Thimble Studio", total: 24.25,
            currency: "EUR", method: .card, category: "hobbies", categorySource: .manual, rows: [], from: "text")
        _ = try await phone.saveReceipt(draft)
        let receipt = try #require(try await phone.receipts().first)
        if receipt.paymentID == nil { _ = try await phone.join(receipt: receipt, to: joined.id) }
        try #require(try await phone.receipt(receipt.id)?.paymentID == joined.id)
        try #require(try await phone.payment(joined.id)?.category == "hobbies")
        draft.category = CategoryCatalog.ownTransfers
        _ = try await phone.updateReceipt(receipt.id, with: draft)
        #expect(try await phone.payment(joined.id)?.category == CategoryCatalog.ownTransfers)
        #expect(try await phone.payment(joined.id)?.categorySource == .receipt)
        #expect(try await phone.payment(other.id) == other)
        #expect(try await phone.ledger.learned() == ["cinder thimble studio": CategoryCatalog.ownTransfers])
        #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 36.75)

        try await phone.deleteReceipt(receipt.id)
        #expect(try await phone.payment(joined.id)?.category == nil)
        #expect(try await phone.payment(other.id) == other)
        #expect(try await phone.ledger.learned()["sumup"] == nil)
        #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 61)
    }

    @Test func aServiceExtraKeepsTheRuleAndPromotingItEndsTheRule() async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let phone = try await PhoneTest.backend(chosen: ["household", "hobbies"])
            let rules = ["sumup": "household", "klarna": "hobbies"]
            try await phone.ledger.remember(rules)
            _ = try await phone.importFiles([PhoneTest.vrBank([
                ("01.10.2025", "SumUp", "Model parts", -1100),
                ("02.10.2025", "SumUp", "Packing paper", -1900),
                ("03.10.2025", "Klarna", "Clay tools", -2300),
            ])])
            let selected = try await payment(-11, at: phone)
            let other = try await payment(-19, at: phone)
            try #require(selected.category == "household" && selected.categorySource == .learned)
            let same = try await phone.switchCategory(id: selected.id, to: "Household")
            #expect(same.followUp == nil)
            #expect(try await phone.ledger.learned() == rules)

            let extra = try await phone.saveTags(id: selected.id, categories: ["Hobbies"], dropCurrent: false)
            #expect(extra.followUp == nil)
            #expect(try await phone.payment(selected.id)?.extraCategories == ["hobbies"])
            #expect(try await phone.payment(other.id) == other)
            #expect(try await phone.ledger.learned() == rules)

            let promoted = try await phone.saveTags(id: selected.id, categories: ["Hobbies"], dropCurrent: true)
            #expect(promoted.followUp == nil)
            #expect(try await phone.payment(selected.id)?.category == "hobbies")
            #expect(try await phone.payment(selected.id)?.categorySource == .single)
            #expect(try await phone.payment(selected.id)?.extraCategories == [])
            #expect(try await phone.payment(other.id) == other)
            #expect(try await phone.ledger.learned() == ["klarna": "hobbies"])
        }
    }

    @Test func aMixedShopRenameNamesOnlyTheSelectedServicePayment() async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let phone = try await PhoneTest.backend()
            phone.setOwnNames(true)
            _ = try await phone.importFiles([PhoneTest.vrBank([
                ("01.10.2025", "SumUp", "Clay", -1100),
                ("02.10.2025", "SumUp", "Glaze", -1900),
                ("03.10.2025", "SUMUP *THISTLE WHITTLERY", "Handle", -2300),
                ("04.10.2025", "Thistle Whittlery", "Peg", -3100),
                ("05.10.2025", "SUMUP *ASHTREE WHITTLERY", "Dowel", -3700),
            ])])
            let service = try await payment(-11, at: phone)
            let sibling = try await payment(-19, at: phone)
            let descriptor = try await payment(-23, at: phone)
            let plainShop = try await payment(-31, at: phone)
            let otherShop = try await payment(-37, at: phone)
            #expect(try await phone.renameInfo(id: service.id).canRenameShop == false)
            #expect(try await phone.renameInfo(id: descriptor.id).canRenameShop)
            await #expect(throws: LedgerError.notFound) {
                _ = try await phone.rename(id: service.id, name: "Woodwork", scope: .shop)
            }

            let store = DashboardStore(phone: phone)
            await store.reload()
            let before = try await phone.ledger.export(on: .distantPast)
            let rename = try await store.rename(ids: [service.id, descriptor.id], to: "Woodwork", scope: .shops)
            #expect(try await phone.payment(service.id)?.ownName == "Woodwork")
            let renamed = try await phone.dashboard().transactions.filter { $0.place == "Woodwork" }
            #expect(Set(renamed.map(\.id)) == [service.id, descriptor.id, plainShop.id])
            #expect(try await phone.payment(sibling.id) == sibling)
            #expect(try await phone.payment(otherShop.id) == otherShop)
            #expect(try await phone.ledger.paymentNames().count == 1)
            #expect(try await rename.undo.perform() == .undone)
            #expect(try await phone.ledger.export(on: .distantPast) == before)
        }
    }

    @Test func quickSortSeparatesPaymentsWithTheSameOwnNameAndRestoresTheEndedRule() async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let phone = try await PhoneTest.backend(chosen: ["hobbies", "household"])
            phone.setOwnNames(true)
            _ = try await phone.importFiles([PhoneTest.vrBank([
                ("01.10.2025", "Stripe Payments Europe", "Wire spools", -1600),
                ("02.10.2025", "Stripe Payments Europe", "Paper clips", -2100),
                ("03.10.2025", "Cinder Stationery", "Envelopes", -2800),
            ])])
            let stripe = try await payment(-16, at: phone)
            let sibling = try await payment(-21, at: phone)
            let ordinary = try await payment(-28, at: phone)
            for row in [stripe, sibling, ordinary] {
                _ = try await phone.rename(id: row.id, name: "Desk drawer", scope: .payment)
            }
            let key = try #require(try await phone.engine.merchantKeys([stripe.sorting(raw: false)]).first)
            // The old rule can remain even when these payments have never been sorted.
            try await phone.ledger.remember([key: "household"])
            let store = DashboardStore(phone: phone)
            await store.reload()
            let groups = store.quickSortGroups
            #expect(Set(groups.flatMap(\.ids)) == [stripe.id, sibling.id, ordinary.id])
            #expect(groups.count == 3)
            let group = try #require(groups.first { $0.ids == [stripe.id] })
            let flow = QuickSortFlow(store: store, groups: [group])
            await flow.prepare()
            let card = try #require(flow.card)
            let before = try await phone.ledger.export(on: .distantPast)
            await card.sort("Savings & investing")
            #expect(card.saveError == nil && flow.sortedPayments == 1)
            #expect(try await phone.payment(stripe.id)?.categorySource == .single)
            #expect(try await phone.payment(sibling.id)?.category == nil)
            #expect(try await phone.payment(ordinary.id)?.category == nil)
            #expect(try await phone.ledger.learned().isEmpty)
            #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 49)
            await flow.undo()
            #expect(flow.problem == nil)
            #expect(try await phone.ledger.export(on: .distantPast) == before)
            #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 65)
        }
    }

    @Test func aBatchWithCashAndAReceiptTeachesOnlyTheOrdinaryShopsAndUndoesAsOne() async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let phone = try await PhoneTest.backend(chosen: ["household", "hobbies"])
            try await phone.ledger.remember(["sumup": "household"])
            _ = try await phone.importFiles([PhoneTest.vrBank([
                ("01.10.2025", "SumUp", "Clay", -1100),
                ("02.10.2025", "SumUp", "Glaze", -1900),
                ("03.10.2025", "SUMUP *THISTLE WHITTLERY", "Handle", -2300),
                ("04.10.2025", "Thistle Whittlery", "Peg", -3100),
            ])])
            let service = try await payment(-11, at: phone)
            let sibling = try await payment(-19, at: phone)
            let descriptor = try await payment(-23, at: phone)
            let ordinary = try await payment(-31, at: phone)
            _ = try await phone.saveReceipt(ReceiptDraft(date: "2025-10-06", shop: "Cinder Stationery",
                total: 5, currency: "EUR", method: .cash, category: nil, categorySource: .none, rows: [], from: "text"))
            let receipt = try #require(try await phone.receipts().first)
            let entry = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 7, date: "2025-10-07",
                                                                  what: "Juniper Pocket", category: "household"))
            try await phone.ledger.setCategory(descriptor.id, category: "household", source: .starter)
            _ = try await phone.saveTags(id: descriptor.id, categories: ["Hobbies"], dropCurrent: false)
            try #require(try await phone.payment(descriptor.id)?.extraCategories == ["hobbies"])
            let before = try await phone.ledger.export(on: .distantPast)
            let store = DashboardStore(phone: phone)
            await store.reload()
            let result = try await store.switchCategory(ids: [service.id, descriptor.id, receipt.id, entry.id], to: "Hobbies")
            #expect(result.changed == BatchCounts(bankPayments: 2, receipts: 1, cashEntries: 1))
            let question = try #require(result.followUp)
            #expect(question.count == 1 && question.unsortedCount == 1)
            #expect(try await question.apply().changed.bankPayments == 1)

            #expect(try await phone.payment(service.id)?.categorySource == .single)
            #expect(try await phone.payment(sibling.id) == sibling)
            #expect(try await phone.payment(descriptor.id)?.category == "hobbies")
            #expect(try await phone.payment(descriptor.id)?.extraCategories == [])
            #expect(try await phone.payment(ordinary.id)?.category == "hobbies")
            #expect(try await phone.receipt(receipt.id)?.category == "hobbies")
            #expect(try await phone.receipt(entry.id)?.category == "hobbies")
            let rules = try await phone.ledger.learned()
            #expect(rules["sumup"] == nil && rules["juniper pocket"] == nil)
            #expect(rules["thistle whittlery"] == "hobbies" && rules["cinder stationery"] == "hobbies")
            #expect(try await result.undo.perform() == .undone)
            #expect(try await phone.ledger.export(on: .distantPast) == before)
        }
    }

    @Test func aCountedQuickSortChoiceLeavesTheForeignCurrencyPaymentAlone() async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let phone = try await PhoneTest.backend(chosen: ["hobbies", "household"])
            let shop = "Cinder Stationery"
            _ = try await phone.importFiles([PhoneTest.vrBank([
                ("02.10.2025", shop, "Binder", -1400),
                ("04.10.2025", shop, "Cards", -2300),
            ], name: "stationery.csv")])
            _ = try await phone.importFiles([HomeCurrencyStatementTest.vr("stationery-abroad.csv", [
                ("03", shop, "Pocket folder", "19,00", "GBP"),
            ])])
            let local = try await payment(-14, at: phone)
            let offCard = try await payment(-19, at: phone)
            let onCard = try await payment(-23, at: phone)
            try #require(offCard.currency == "GBP" && offCard.category == nil)
            let store = DashboardStore(phone: phone)
            await store.reload()
            let flow = QuickSortFlow(store: store)
            await flow.prepare()
            let card = try #require(flow.card)
            #expect(card.ids == [local.id, onCard.id])
            let before = try await phone.ledger.export(on: .distantPast)
            await card.sort("Hobbies")
            #expect(card.saveError == nil && flow.sortedPayments == 2)
            #expect(try await phone.payment(local.id)?.category == "hobbies")
            #expect(try await phone.payment(onCard.id)?.category == "hobbies")
            #expect(try await phone.payment(offCard.id) == offCard)
            #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 37)
            await flow.undo()
            #expect(try await phone.ledger.export(on: .distantPast) == before)
        }
    }

    private func payment(_ amount: Double, at phone: PhoneBackend) async throws -> LedgerPayment {
        try #require(try await phone.ledger.payments().first { $0.amountValue == amount })
    }
}
