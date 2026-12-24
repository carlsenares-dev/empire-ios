import Foundation
import Testing
@testable import Aresium

@MainActor @Suite(.ownHomeCurrency)
struct HomeCurrencyImportConsentOutsideTests {
    @Test func cancellingTheFirstCopyLeavesTheSecondCopyAndFollowingFileUnanswered() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let imports = HomeCurrencyStatementTest.imports(phone)
        let copy = HomeCurrencyStatementTest.vr("pencils.csv", [
            ("01", "Lark Pencil Works", "Pencils", "4,25", ""),
        ])
        let mixed = HomeCurrencyStatementTest.vr("market.csv", [
            ("04", "Paper Heron", "Paper", "16,00", ""),
            ("02", "Lantern Loom", "Thread", "7,50", "EUR"),
            ("03", "Moth Inkworks", "Ink", "11,25", "GBP"),
        ])

        imports.debugImport([copy, copy, mixed])
        await imports.importAndWait()
        let first = try #require(imports.currencyRequest)
        #expect(first.attempt.file == copy)
        #expect(try await phone.ledger.homeCurrency() == nil)
        #expect(try await phone.export().imports.isEmpty)
        let cancelled = FileCheckModel(asked: .confirm(first), phone: phone, imports: imports)
        cancelled.changeRows(to: "USD")
        await cancelled.settled()
        cancelled.cancel()
        await imports.importAndWait()

        let second = try #require(imports.currencyRequest)
        #expect(second.attempt.file == copy)
        #expect(second.attempt.id != first.attempt.id)
        #expect(second.question.check.proposed == "EUR")
        #expect(try await phone.ledger.homeCurrency() == nil)
        #expect(try await phone.export().payments.isEmpty)

        let confirmed = FileCheckModel(asked: .confirm(second), phone: phone, imports: imports)
        confirmed.changeRows(to: "GBP")
        await confirmed.settled()
        try #require(await confirmed.confirms())
        _ = await confirmed.yes()
        await imports.importAndWait()

        #expect(try await phone.ledger.homeCurrency()?.code == "GBP")
        let afterCopy = try await phone.export()
        #expect(afterCopy.imports.map(\.id) == [second.attempt.id])
        #expect(afterCopy.payments.map(\.currency) == ["GBP"])

        let third = try #require(imports.currencyRequest)
        #expect(third.attempt.file == mixed)
        #expect(third.question.check.proposedRows == 1)
        #expect(third.question.check.proposed == "GBP")
        let mixedCheck = FileCheckModel(asked: .confirm(third), phone: phone, imports: imports)
        mixedCheck.changeRows(to: "JPY")
        await mixedCheck.settled()
        #expect(mixedCheck.question?.codes == ["EUR": 1, "GBP": 1, "JPY": 1])
        try #require(await mixedCheck.confirms())
        await imports.importAndWait()

        let saved = try await phone.export()
        #expect(Set(saved.imports.map(\.id)) == [second.attempt.id, third.attempt.id])
        #expect(saved.payments.count == 4)
        #expect(saved.payments.filter { $0.currency == "GBP" }.map(\.amountValue).reduce(0, +) == -15.50)
        #expect(saved.payments.filter { $0.currency == "EUR" }.map(\.amountValue) == [-7.50])
        #expect(saved.payments.filter { $0.currency == "JPY" }.map(\.amountValue) == [-16])
        #expect(imports.question == nil)
    }

    @Test func aBlankCurrencyCellInheritsTheLastCodeAboveIt() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let imports = HomeCurrencyStatementTest.imports(phone)
        let file = HomeCurrencyStatementTest.vr("stationery.csv", [
            ("01", "Linden Loom", "Thread", "7,50", "EUR"),
            ("02", "Moss Inkworks", "Ink", "11,25", "GBP"),
            ("03", "Plover Paper", "Paper", "16,00", ""),
        ])

        imports.debugImport([file])
        await imports.importAndWait()
        // It decides on pounds, where a file without an account number asks for its account; its currencies are clear.
        let asked = try #require(imports.currencyRequest)
        #expect(asked.question.openCode == nil)
        try #require(await FileCheckModel(asked: .confirm(asked), phone: phone, imports: imports).confirms())
        await imports.importAndWait()

        #expect(imports.question == nil)
        #expect(imports.banner?.results.first?.added == 3)
        let saved = try await phone.export()
        #expect(saved.payments.count == 3)
        #expect(saved.payments.first { $0.counterparty == "Linden Loom" }?.currency == "EUR")
        #expect(saved.payments.first { $0.counterparty == "Moss Inkworks" }?.currency == "GBP")
        let inherited = try #require(saved.payments.first { $0.counterparty == "Plover Paper" })
        #expect(inherited.currency == "GBP" && inherited.amountValue == -16)
    }

    @Test func confirmingAnotherLayoutDoesNotChangeTheProposalOfTheFirstLayout() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let imports = HomeCurrencyStatementTest.imports(phone)
        let header = "Datum;Empfänger;Verwendungszweck;Betrag"
        let otherHeader = "Datum;Verwendungszweck;Empfänger;Betrag"

        func file(_ name: String, _ header: String, _ row: String) -> ImportFile {
            ImportFile(name: name, data: Data("\(header)\n\(row)\n".utf8))
        }

        let first = file("thread.csv", header, "01.10.2025;Cloud Loom;Thread;-21,75")
        let second = file("cups.csv", otherHeader, "02.10.2025;Cup order;Pebble Pottery;-6,25")
        let next = file("needles.csv", header, "03.10.2025;Sparrow Stitch;Needles;-8,50")

        // Seed just the proposal for the first layout. The payment still needs its own answer.
        let layout = CsvLayout(separator: ";", header: header.components(separatedBy: ";"),
                               dateFormat: "DD.MM.YYYY", numberFormat: "de",
                               columns: .init(date: 0, amount: 3, counterparty: [1], text: [2]), currency: "USD")
        try await phone.saveLayout(layout)
        #expect(try await phone.ledger.homeCurrency() == nil)
        imports.debugImport([first, second])
        await imports.importAndWait()
        let firstAsk = try #require(imports.currencyRequest)
        #expect(firstAsk.attempt.file == first)
        #expect(firstAsk.question.check.proposed == "USD")
        try await imports.confirmCurrency("GBP")

        let secondAsk = try #require(imports.layoutRequest)
        #expect(secondAsk.file == second)
        let columns = ColumnCheckModel(request: secondAsk, phone: phone, imports: imports)
        await columns.settled()
        columns.changeRows(to: "CHF")
        await columns.settled()
        // Another bank's table beside the first account: the person says whose it is.
        columns.changeAccount(to: .new("Pottery"))
        await columns.settled()
        try #require(await columns.confirm())
        await imports.importAndWait()

        let beforeNext = try await phone.export()
        #expect(beforeNext.layouts.first { $0.header == layout.header }?.currency == "GBP")
        #expect(beforeNext.layouts.first { $0.header == otherHeader.components(separatedBy: ";") }?.currency == "CHF")
        #expect(beforeNext.payments.first { $0.currency == "CHF" }?.counterparty == "Pebble Pottery")

        imports.debugImport([next])
        await imports.importAndWait()
        let thirdAsk = try #require(imports.currencyRequest)
        #expect(thirdAsk.attempt.file == next)
        #expect(thirdAsk.question.check.proposed == "GBP")
        #expect(try await phone.export() == beforeNext)
        try await imports.confirmCurrency("EUR")

        let saved = try await phone.export()
        #expect(saved.homeCurrency == "GBP")
        #expect(saved.payments.count == 3)
        #expect(saved.payments.first { $0.currency == "GBP" }?.amountValue == -21.75)
        #expect(saved.payments.first { $0.currency == "CHF" }?.amountValue == -6.25)
        #expect(saved.payments.first { $0.currency == "EUR" }?.amountValue == -8.50)
        #expect(saved.layouts.first { $0.header == layout.header }?.currency == "EUR")
        #expect(saved.layouts.first { $0.header == otherHeader.components(separatedBy: ";") }?.currency == "CHF")
    }
}

@MainActor
enum HomeCurrencyStatementTest {
    static func imports(_ phone: PhoneBackend, dashboard: DashboardStore? = nil) -> ImportStore {
        ImportStore(dashboard: dashboard ?? DashboardStore(phone: phone), background: PhoneActivity(),
                    bannerScheduler: ImportTestTimer().schedule)
    }

    static func vr(_ file: String, _ rows: [(day: String, shop: String, text: String, amount: String, code: String)],
                   iban: String = "") -> ImportFile {
        let header = "IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"
        let lines = rows.map { row in
            "\(iban);\(row.day).10.2025;\(row.day).10.2025;\(row.shop);Kartenzahlung;\(row.text);\(row.amount);\(row.code);S;"
        }
        return ImportFile(name: file, data: Data(([header] + lines + [""]).joined(separator: "\n").utf8))
    }
}
