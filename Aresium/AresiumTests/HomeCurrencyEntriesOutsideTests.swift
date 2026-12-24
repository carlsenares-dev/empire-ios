import Foundation
import Testing
@testable import Aresium

@MainActor @Suite(.ownHomeCurrency)
struct HomeCurrencyEntriesOutsideTests {
    @Test func aReceiptKeepsItsBankLinkAndAFormerCostSurvivesRenamingAndRestore() async throws {
        let pounds = try #require(HomeCurrency("GBP"))
        let yen = try #require(HomeCurrency("JPY"))
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let bank = HomeCurrencyStatementTest.vr("brushes.csv", [
            ("12", "Robin Bristle Works", "Brush order", "23,75", "GBP"),
        ])
        try #require(try await phone.importMadeUp([bank]).first?.added == 1)
        let payment = try #require(try await phone.ledger.payments().first)
        let purchase = ReceiptDraft(date: "2025-10-12", shop: "Robin Bristle Works", total: 23.75,
                                    currency: "GBP", method: .card, category: "groceries",
                                    categorySource: .starter, rows: [], from: "text")
        _ = try await phone.saveReceipt(purchase)
        let linked = try #require(try await phone.receipt(joinedTo: payment.id))

        let cash = ReceiptDraft(date: "2025-10-13", shop: "Orchid Woodcraft", total: 14.5,
                                currency: "CHF", euroAmount: 11.2, method: .cash, category: "groceries",
                                categorySource: .starter, rows: [], from: "text", homeAmountCurrency: "GBP")
        try #require(try await phone.saveReceipt(cash) == .cash)
        let cost = try #require(try await phone.receipts().first { $0.method == .cash })
        let dashboard = DashboardStore(phone: phone)
        await dashboard.reload()
        #expect(dashboard.dashboard?.total.expense == 34.95)
        try await dashboard.changeHome(to: yen)

        let cardEditor = ReceiptCheckModel(editing: linked, phone: phone, home: yen, language: .english)
        await cardEditor.load()
        cardEditor.shop = "Robin Brush Works"
        try #require(await cardEditor.save() != nil)
        let renamed = try #require(try await phone.receipt(linked.id))
        #expect(renamed.total == linked.total && renamed.currency == "GBP")
        #expect(renamed.paymentID == payment.id)

        let costEditor = ReceiptCheckModel(editing: cost, phone: phone, home: yen, language: .english)
        await costEditor.load()
        #expect(costEditor.homeAmountCurrency == "GBP")
        costEditor.shop = "Orchid Toy Shop"
        try #require(await costEditor.save() != nil)
        let savedCost = try #require(try await phone.receipt(cost.id))
        #expect(savedCost.total == cost.total && savedCost.currency == "CHF")
        #expect(savedCost.euroAmount == cost.euroAmount && savedCost.costCurrency == "GBP")
        #expect(try await phone.dashboard().total.expense == 0)

        let restored = try await PhoneTest.backend()
        try await restored.restore(try await phone.export().encoded())
        let restoredCard = try #require(try await restored.receipt(linked.id))
        let restoredCost = try #require(try await restored.receipt(cost.id))
        #expect(atWholeCreationSeconds(restoredCard) == atWholeCreationSeconds(renamed))
        #expect(atWholeCreationSeconds(restoredCost) == atWholeCreationSeconds(savedCost))
        let after = DashboardStore(phone: restored)
        await after.reload()
        #expect(after.home == yen)
        try await after.changeHome(to: pounds)
        #expect(after.dashboard?.total.expense == 34.95)
        try await restored.unjoin(receipt: linked.id)
        let unlinked = try #require(try await restored.receipt(linked.id))
        #expect(unlinked.paymentID == nil && unlinked.total == linked.total && unlinked.currency == "GBP")
        _ = try await restored.join(receipt: unlinked, to: payment.id)
        #expect(try await restored.receipt(linked.id)?.paymentID == payment.id)
        #expect(try await restored.dashboard().total.expense == 34.95)
    }

    @Test func aCashSourceAndAnExactBalanceStayInPoundsWhileYenEntriesAreAdded() async throws {
        let pounds = try #require(HomeCurrency("GBP"))
        let yen = try #require(HomeCurrency("JPY"))
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let accountNumber = "DE95000000000000000005"
        let poundFile = HomeCurrencyStatementTest.vr("stencils.csv", [
            ("03", "Clover Stencils", "Stencil", "8,25", "GBP"),
        ], iban: accountNumber)
        let yenFile = HomeCurrencyStatementTest.vr("glaze.csv", [
            ("05", "Wren Glazes", "Glaze", "925", "JPY"),
        ], iban: accountNumber)
        _ = try await phone.importFiles([poundFile, yenFile])
        let account = try #require(try await phone.export().accounts.first)
        #expect(try await phone.export().accounts.count == 1)
        let day = try #require(ReceiptDay.date("2025-10-27"))
        let dashboard = DashboardStore(phone: phone)
        await dashboard.reload()
        let balance = TypedBalance(day: "2025-10-15", cents: 9_007_199_254_740_991, currency: "GBP")
        try await dashboard.setTypedBalance(balance, accountID: account.id,
                                            matching: try #require(dashboard.currentLedgerRevision))

        let source = try await phone.addCashEntry(CashEntryDraft(direction: .in, amount: 25, date: "2025-10-16",
            what: "Poppy Fair proceeds", category: nil, paidFrom: nil, currency: "GBP"))
        let spent = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 6.25, date: "2025-10-17",
            what: "Ribbon", category: "groceries", paidFrom: source.id, currency: "GBP", storedTotal: "6.250"))
        try await dashboard.changeHome(to: yen)

        let cash = CashEntryModel(editing: spent, phone: phone, home: yen, language: .english)
        await cash.load()
        #expect(cash.currency == "GBP" && !cash.offersPaidFrom)
        cash.what = "Silk Ribbon"
        let renamed = try #require(await cash.save())
        #expect(renamed.total == spent.total && renamed.currency == "GBP" && renamed.paidFrom == source.id)

        let newCash = CashEntryModel(phone: phone, home: yen, today: day, language: .english)
        await newCash.load()
        newCash.category = "groceries"
        newCash.amountText = "120.50"
        #expect(!newCash.canSave)
        newCash.amountText = "120"
        let yenCash = try #require(await newCash.save())
        #expect(yenCash.totalValue == 120 && yenCash.currency == "JPY")
        #expect(try await phone.dashboard().total.expense == 1045)

        await dashboard.reloadAfterTransactionChange()
        let enter = TypedBalanceModel(accountID: account.id, name: account.name, store: dashboard,
                                      purpose: .enter(day: "2025-10-26"), now: { day }, language: .english)
        await enter.load()
        #expect(enter.currency == "JPY" && enter.replaces == balance)
        enter.amountText = "3000"
        #expect(await enter.save() == false)
        #expect(try await phone.ledger.account(account.id)?.typedBalance == balance)

        let edit = TypedBalanceModel(accountID: account.id, name: account.name, store: dashboard,
                                     purpose: .edit, now: { day }, language: .english)
        await edit.load()
        #expect(edit.currency == "GBP")
        edit.date = try #require(ReceiptDay.date("2025-10-19"))
        try #require(await edit.save())
        let moved = TypedBalance(day: "2025-10-19", cents: balance.cents, currency: "GBP")
        #expect(try await phone.ledger.account(account.id)?.typedBalance == moved)

        let restored = try await PhoneTest.backend()
        try await restored.restore(try await phone.export().encoded())
        let restoredPoundCash = try #require(try await restored.receipt(renamed.id))
        let restoredYenCash = try #require(try await restored.receipt(yenCash.id))
        #expect(atWholeCreationSeconds(restoredPoundCash) == atWholeCreationSeconds(renamed))
        #expect(atWholeCreationSeconds(restoredYenCash) == atWholeCreationSeconds(yenCash))
        let after = DashboardStore(phone: restored)
        await after.reload()
        #expect(after.dashboard?.total.expense == 1045)
        try await after.changeHome(to: pounds)
        #expect(try await restored.ledger.account(account.id)?.typedBalance == moved)
        #expect(after.dashboard?.total.expense == 14.50)
    }

    @Test func aYenPaybackReturnsWithItsOriginalShareAndCanBeRemovedAfterRestore() async throws {
        let pounds = try #require(HomeCurrency("GBP"))
        let yen = try #require(HomeCurrency("JPY"))
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let yenFile = ImportFile(name: "frame.csv", data: Data("""
        IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung
        ;06.10.2025;06.10.2025;Otter Frames;Kartenzahlung;Frame;4501;JPY;S;
        ;07.10.2025;07.10.2025;Lina Finch;Gutschrift;Frame share;2500;JPY;H;

        """.utf8))
        try #require(try await phone.importFiles([yenFile]).first?.added == 2)
        let payments = try await phone.ledger.payments()
        let expense = try #require(payments.first { $0.amountValue < 0 })
        let payer = try #require(payments.first { $0.amountValue > 0 })
        _ = try await phone.setPayback(from: payer.id, to: expense.id, amount: 2250)
        let link = [LedgerPayback(payment: expense.id, amount: "2250.00")]
        #expect(try await phone.payment(payer.id)?.paysBack == link)

        let dashboard = DashboardStore(phone: phone)
        await dashboard.reload()
        #expect(dashboard.dashboard?.total.expense == 2251 && dashboard.dashboard?.total.income == 250)
        try await dashboard.changeHome(to: pounds)
        #expect(dashboard.dashboard?.total.expense == 0 && dashboard.dashboard?.total.income == 0)
        let restored = try await PhoneTest.backend()
        try await restored.restore(try await phone.export().encoded())
        #expect(try await restored.payment(payer.id)?.paysBack == link)

        let after = DashboardStore(phone: restored)
        await after.reload()
        try await after.changeHome(to: yen)
        #expect(after.dashboard?.total.expense == 2251 && after.dashboard?.total.income == 250)
        _ = try await restored.removePayback(from: payer.id, to: expense.id)
        let full = try await restored.dashboard()
        #expect(full.total.expense == 4501 && full.total.income == 2500)
        #expect(try await restored.payment(expense.id)?.currency == "JPY")
        #expect(try await restored.payment(payer.id)?.currency == "JPY")
    }

    private func atWholeCreationSeconds(_ receipt: LedgerReceipt) -> LedgerReceipt {
        var copy = receipt
        copy.created = Date(timeIntervalSince1970: receipt.created.timeIntervalSince1970.rounded(.down))
        return copy
    }
}
