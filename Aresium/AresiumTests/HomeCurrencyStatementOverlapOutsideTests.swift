import Foundation
import Testing
@testable import Aresium

@MainActor @Suite(.ownHomeCurrency)
struct HomeCurrencyStatementOverlapOutsideTests {
    enum Format: Sendable { case camt, mt940 }

    @Test(arguments: [Format.camt, .mt940], ["EUR", "GBP"])
    func aStatementKeepsItsSharedPaymentWhenTheCSVIsDeleted(format: Format, code: String) async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let store = DashboardStore(phone: phone)
        await store.reload()
        try await store.changeHome(to: try #require(HomeCurrency("JPY")))
        try await store.changeHome(to: .euro)
        try #require(try await phone.ledger.homeCurrency() == .euro)
        let account = "DE95000000000000000005"
        let csv = ImportAttempt(file: HomeCurrencyStatementTest.vr("tins.csv", [
            ("06", "Hazel Tinworks", "Hazel Tinworks", "14,25", code),
            ("07", "Finch Fasteners", "Clips", "3,75", code),
        ], iban: account))
        let statement = ImportAttempt(file: statement(format, code: code, iban: account))
        let first = try #require(try await phone.importFiles(attempts: [csv]).first)
        #expect(first.added == 2 && first.currencyQuestion == nil)
        let before = try await phone.export()
        let shared = try #require(before.payments.first { $0.amountValue == -14.25 })

        let second = try #require(try await phone.importFiles(attempts: [statement]).first)
        #expect(second.added == 1 && second.already == 1 && second.currencyQuestion == nil)
        #expect(second.accountID == first.accountID)
        let both = try await phone.export()
        #expect(both.accounts.count == 1 && both.payments.count == 3)
        #expect(Set(both.payments.filter { $0.currency == code }.map(\.amountValue)) == [-14.25, -3.75, -5.50])
        #expect(try await phone.dashboard().total.expense == (code == "EUR" ? 23.50 : 0))

        let deletion = try await phone.deletionPlan(csv.id)
        #expect(deletion.shared == 1)
        try await phone.deleteImport(csv.id, plan: deletion)
        let remaining = try await phone.export()
        #expect(remaining.imports.map(\.id) == [statement.id])
        #expect(remaining.payments.count == 2)
        #expect(remaining.payments.first { $0.id == shared.id }?.currency == code)
        #expect(remaining.payments.first { $0.id == shared.id }?.amountValue == -14.25)

        let restored = try await PhoneTest.backend()
        try await restored.restore(remaining.encoded())
        let after = DashboardStore(phone: restored)
        await after.reload()
        #expect(after.dashboard?.total.expense == (code == "EUR" ? 19.75 : 0))
        try await after.changeHome(to: try #require(HomeCurrency("GBP")))
        #expect(after.dashboard?.total.expense == (code == "GBP" ? 19.75 : 0))
        try await after.changeHome(to: .euro)
        #expect(after.dashboard?.total.expense == (code == "EUR" ? 19.75 : 0))
        #expect(try await restored.export().payments == remaining.payments)
    }

    @Test func aStatedKuwaitiDinarStatementOffersAHomeWithoutConvertingItsAmounts() async throws {
        try await HomeProposal.$region.withValue(Locale.Region("GB")) {
            let phone = try await PhoneTest.backend(chosen: ["groceries"])
            let store = DashboardStore(phone: phone)
            let imports = HomeCurrencyStatementTest.imports(phone, dashboard: store)
            let file = ImportFile(name: "tiles.xml", data: Data("""
            <?xml version="1.0" encoding="UTF-8"?>
            <Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.02"><BkToCstmrStmt><Stmt>
            <Id>FICTIONAL-TILES</Id><Acct><Id><IBAN>DE95000000000000000005</IBAN></Id><Ccy>KWD</Ccy></Acct>
            <Ntry><Amt Ccy="KWD">8.125</Amt><CdtDbtInd>DBIT</CdtDbtInd><BookgDt><Dt>2025-10-06</Dt></BookgDt>
            <NtryDtls><TxDtls><RltdPties><Cdtr><Nm>Blue Wren Tiles</Nm></Cdtr></RltdPties>
            <RmtInf><Ustrd>Tile sample</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>
            </Stmt></BkToCstmrStmt></Document>
            """.utf8))
            imports.debugImport([file])
            await imports.importAndWait()
            #expect(imports.layoutQueue.isEmpty)
            let offer = try #require(imports.banner?.home)
            #expect(offer.chosen.code == "GBP")
            #expect(!offer.among.contains { $0.code == "KWD" })
            let before = try await phone.export()
            #expect(before.homeCurrency == "GBP")
            #expect(before.imports.count == 1 && before.payments.count == 1)
            #expect(before.payments.first?.currency == "KWD" && before.payments.first?.amountValue == -8.125)
            #expect(store.dashboard?.total.expense == 0)

            await imports.changeHome(to: try #require(HomeCurrency("JPY")))
            let after = try await phone.export()
            #expect(after.homeCurrency == "JPY")
            #expect(after.imports == before.imports && after.payments == before.payments)
            #expect(store.dashboard?.total.expense == 0)
            #expect(store.foreignCurrency(month: "2025-10")?.sums == [.init(code: "KWD", amount: Decimal(-8.125))])
        }
    }

    private func statement(_ format: Format, code: String, iban: String) -> ImportFile {
        switch format {
        case .camt:
            return ImportFile(name: "tins.xml", data: Data("""
            <?xml version="1.0" encoding="UTF-8"?>
            <Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.02"><BkToCstmrStmt><Stmt>
            <Id>FICTIONAL-TINS</Id><Acct><Id><IBAN>\(iban)</IBAN></Id><Ccy>\(code)</Ccy></Acct>
            <Ntry><Amt Ccy="\(code)">14.25</Amt><CdtDbtInd>DBIT</CdtDbtInd><BookgDt><Dt>2025-10-06</Dt></BookgDt>
            <NtryDtls><TxDtls><RltdPties><Cdtr><Nm>Hazel Tinworks</Nm></Cdtr></RltdPties>
            <RmtInf><Ustrd>Hazel Tinworks</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>
            <Ntry><Amt Ccy="\(code)">5.50</Amt><CdtDbtInd>DBIT</CdtDbtInd><BookgDt><Dt>2025-10-08</Dt></BookgDt>
            <NtryDtls><TxDtls><RltdPties><Cdtr><Nm>Thistle Toolworks</Nm></Cdtr></RltdPties>
            <RmtInf><Ustrd>Thistle Toolworks</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>
            </Stmt></BkToCstmrStmt></Document>
            """.utf8))
        case .mt940:
            return ImportFile(name: "tins.sta", data: Data("""
            :20:FICTIONAL-TINS
            :25:\(iban)
            :28C:1/1
            :60F:C250930\(code)100,00
            :61:2510061006D14,25NTRFNONREF
            :86:105?00Kartenzahlung?20Hazel Tinworks?32Hazel Tinworks
            :61:2510081008D5,50NTRFNONREF
            :86:105?00Kartenzahlung?20Thistle Toolworks?32Thistle Toolworks
            :62F:C251008\(code)80,25
            -

            """.utf8))
        }
    }
}
