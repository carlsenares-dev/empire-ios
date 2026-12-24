import Foundation
import Testing
@testable import Aresium

@MainActor @Suite(.ownHomeCurrency)
struct HomeCurrencySampleOutsideTests {
    @Test func aYenSampleLaunchSuppliesTheFirstCashCurrencyWithoutChangingAnOrdinaryStore() async throws {
        let day = try #require(ReceiptDay.date("2025-10-27"))
        let yen = try #require(HomeCurrency("JPY"))
        let sampleStorage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: sampleStorage.root) }
        try await HomeProposal.$region.withValue(Locale.Region("DE")) {
            try await SampleLaunch.$arguments.withValue(["-samplePhoneEmpty", "-homeCurrency", "JPY"]) {
                #expect(HomeProposal.current == yen)
                let sample = try await PhoneSample.backend(empty: true, storage: sampleStorage)
                let window = CashEntryModel(direction: .out, phone: sample.backend, today: day, language: .english)
                await window.load()
                #expect(window.currency == "JPY")
                window.amountText = "4500"
                window.what = "Willow Stall"
                let cash = try #require(await window.save())
                #expect(cash.currency == "JPY" && cash.totalValue == 4500)
                #expect(try await sample.backend.ledger.homeCurrency() == yen)
                #expect(try await sample.backend.dashboard().total.expense == 4500)
            }

            try await SampleLaunch.$arguments.withValue(["-homeCurrency", "JPY"]) {
                #expect(HomeProposal.current == .euro)
                let phone = try await PhoneTest.backend(chosen: ["groceries"])
                let window = CashEntryModel(direction: .out, phone: phone, today: day, language: .english)
                await window.load()
                #expect(window.currency == "EUR")
                window.amountText = "45.00"
                window.what = "Willow Stall"
                let cash = try #require(await window.save())
                #expect(cash.currency == "EUR" && cash.totalValue == 45)
                #expect(try await phone.ledger.homeCurrency() == .euro)
                #expect(try await phone.dashboard().total.expense == 45)
            }
        }
    }

    @Test func confirmingAnUnstatedEuroFileKeepsTheSameAmountsAndCurrencyAsAStatedFile() async throws {
        let row = ("01", "Linden Paperworks", "Packing paper", "4,25")
        let other = ("02", "Cloud Brushery", "Paintbrush", "16,50")
        let statedPhone = try await PhoneTest.backend(chosen: ["groceries"])
        let openPhone = try await PhoneTest.backend(chosen: ["groceries"])
        let stated = HomeCurrencyStatementTest.vr("supplies.csv", [
            (row.0, row.1, row.2, row.3, "EUR"), (other.0, other.1, other.2, other.3, "EUR"),
        ])
        let open = HomeCurrencyStatementTest.vr("supplies.csv", [
            (row.0, row.1, row.2, row.3, ""), (other.0, other.1, other.2, other.3, ""),
        ])
        let statedResult = try #require(try await statedPhone.importFiles([stated]).first)
        #expect(statedResult.added == 2 && !statedResult.asks)
        let imports = HomeCurrencyStatementTest.imports(openPhone)
        imports.debugImport([open])
        await imports.importAndWait()
        let asked = try #require(imports.currencyRequest)
        let check = FileCheckModel(asked: .confirm(asked), phone: openPhone, imports: imports)
        await check.settled()
        #expect(check.currency.rows == "EUR")
        #expect(check.currency.details(language: .english).isEmpty)
        #expect(check.currency.details(language: .german).isEmpty)
        #expect(try await openPhone.export().payments.isEmpty)
        try #require(await check.confirms())
        await imports.importAndWait()

        let statedPayments = try await statedPhone.ledger.payments()
        let openPayments = try await openPhone.ledger.payments()
        #expect(openPayments.map(\.currency) == ["EUR", "EUR"])
        #expect(openPayments.map(\.counterparty) == statedPayments.map(\.counterparty))
        #expect(openPayments.map(\.category) == statedPayments.map(\.category))
        #expect(openPayments.map(\.amount) == statedPayments.map(\.amount))
        #expect(try await statedPhone.dashboard().total.expense == 20.75)
        #expect(try await openPhone.dashboard().total.expense == 20.75)
    }
}
