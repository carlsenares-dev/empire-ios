#if DEBUG
import Foundation

@MainActor
enum AccountsSample {
    enum Setup: String { case known, partial, `break`, failure }

    static var setup: Setup? { SampleLaunch.value("-sampleAccounts").flatMap(Setup.init(rawValue:)) }

    /// A made-up test IBAN.
    private static let iban = "DE84000000000000000009"

    /// The files to import with the tour's.
    static func files(_ setup: Setup, now: Date = .now) -> [ImportFile] {
        let calendar = ReceiptDay.calendar
        let today = ReceiptDay.day(now)
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        /// A day `back` months ago, nil when it is still to come.
        func day(_ back: Int, _ number: Int) -> String? {
            let month = calendar.date(byAdding: .month, value: -back, to: thisMonth) ?? thisMonth
            let date = ReceiptDay.day(calendar.date(byAdding: .day, value: number - 1, to: month) ?? month)
            return date <= today ? date : nil
        }

        // Erlensteg Bank: a side job's pay, a fund savings plan, a fund sold four months back, two own transfers two back.
        struct Entry { let day: String; let cents: Int; let party: String; let text: String }
        var entries: [Entry] = []
        for back in (0...8).reversed() {
            if let day = day(back, 3) { entries.append(Entry(day: day, cents: 30_000, party: "Papieratelier Abendfarn", text: "Lohn")) }
            if back == 2, let day = day(back, 6) {
                entries.append(Entry(day: day, cents: -5_000, party: "Eigenes Konto", text: "Umbuchung Notgroschen"))
            }
            if back == 2, let day = day(back, 9) {
                entries.append(Entry(day: day, cents: 35_000, party: "Eigenes Konto", text: "Umbuchung vom Sparbuch"))
            }
            if let day = day(back, 16) {
                entries.append(Entry(day: day, cents: -25_000, party: "Depotbank Weidensteg", text: "Sparplan Weidensteg Fonds"))
            }
            if back == 4, let day = day(back, 22) {
                entries.append(Entry(day: day, cents: 50_000, party: "Depotbank Weidensteg", text: "Verkauf Weidensteg Fonds"))
            }
        }
        func camt(_ rows: [Entry], opening: Int?, closing: Int?, from: String?, to: String?, id: String) -> String {
            let amount = { (cents: Int) in String(format: "%d.%02d", abs(cents) / 100, abs(cents) % 100) }
            func balance(_ code: String, _ cents: Int) -> String {
                "<Bal><Tp><CdOrPrtry><Cd>\(code)</Cd></CdOrPrtry></Tp><Amt Ccy=\"EUR\">\(amount(cents))</Amt>"
                    + "<CdtDbtInd>\(cents < 0 ? "DBIT" : "CRDT")</CdtDbtInd></Bal>"
            }
            var body = ""
            if let from, let to { body += "<FrToDt><FrDtTm>\(from)T00:00:00</FrDtTm><ToDtTm>\(to)T23:59:59</ToDtTm></FrToDt>" }
            if let opening { body += balance("OPBD", opening) }
            if let closing { body += balance("CLBD", closing) }
            for (index, row) in rows.enumerated() {
                let party = row.cents < 0 ? "<Cdtr><Nm>\(row.party)</Nm></Cdtr>" : "<Dbtr><Nm>\(row.party)</Nm></Dbtr>"
                body += """
                    <Ntry><Amt Ccy="EUR">\(amount(row.cents))</Amt><CdtDbtInd>\(row.cents < 0 ? "DBIT" : "CRDT")</CdtDbtInd>
                    <BookgDt><Dt>\(row.day)</Dt></BookgDt><AcctSvcrRef>FICTIONAL-ACCOUNT-\(id)-\(index)</AcctSvcrRef>
                    <NtryDtls><TxDtls><RltdPties>\(party)</RltdPties><RmtInf><Ustrd>\(row.text)</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>

                    """
            }
            return """
                <?xml version="1.0" encoding="UTF-8"?>
                <Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.02"><BkToCstmrStmt><Stmt><Id>FICTIONAL-ACCOUNT-\(id)</Id>
                <Acct><Id><IBAN>\(iban)</IBAN></Id><Ccy>EUR</Ccy><Svcr><FinInstnId><Nm>Erlensteg Bank</Nm></FinInstnId></Svcr></Acct>
                \(body)</Stmt></BkToCstmrStmt></Document>
                """
        }
        var files: [ImportFile] = []
        if setup == .break, let lastMonthStart = day(1, 1) {
            let before = entries.filter { $0.day < lastMonthStart }, after = entries.filter { $0.day >= lastMonthStart }
            let opening = 200_000
            let middle = before.reduce(opening) { $0 + $1.cents }
            let closing = after.reduce(middle) { $0 + $1.cents } - 1_000
            files.append(ImportFile(name: "Kontoauszug-Erlensteg-1.xml", data: Data(camt(
                before, opening: opening, closing: middle, from: before.first?.day, to: before.last?.day, id: "A").utf8)))
            files.append(ImportFile(name: "Kontoauszug-Erlensteg-2.xml", data: Data(camt(
                after, opening: middle, closing: closing, from: lastMonthStart, to: today, id: "B").utf8)))
        } else {
            files.append(ImportFile(name: "Kontoauszug-Erlensteg.xml", data: Data(camt(
                entries, opening: nil, closing: nil, from: nil, to: nil, id: "C").utf8)))
        }

        // PayPal: two purchases a month paid from its balance and money from a made-up friend; three months back a concert
        // whose half comes back two months back (money paid back, linked in `finish`).
        var paypal = ["Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Absender E-Mail-Adresse"]
        func pay(_ date: String?, _ name: String, _ cents: Int, _ code: String) {
            guard let date else { return }
            let parts = date.split(separator: "-")
            let euros = (cents < 0 ? "-" : "") + String(format: "%d,%02d", abs(cents) / 100, abs(cents) % 100)
            paypal.append("\(parts[2]).\(parts[1]).\(parts[0]),\(name),Allgemeine Zahlung,EUR,\"\(euros)\",\"\(euros)\","
                          + "FICTIONAL-ACCOUNT-\(code),\(cents < 0 ? "Debit" : "Credit"),")
        }
        for back in (0...8).reversed() {
            pay(day(back, 2), "Erika Wacholdersteg", 4_000, "IN-\(back)")
            pay(day(back, 8), "Wrenstile Books", -(1_490 + back * 110), "BOOK-\(back)")
            pay(day(back, 20), "Spieleladen Würfelwinkel", -999, "GAME-\(back)")
            if back == 3 { pay(day(back, 14), concertShop, -8_400, "CONCERT") }
            if back == 2 { pay(day(back, 4), concertFriend, 4_200, "HALF") }
        }
        files.append(ImportFile(name: "PayPal-Aktivitaeten.csv", data: Data((paypal.joined(separator: "\n") + "\n").utf8)))
        return files.map { SampleHome.file($0) }
    }

    private static let concertShop = "Kartenkasse Klangfarn"
    private static let concertFriend = "Max Ufersteg"

    /// After the import: the transfers' categories by hand, the concert's half linked as paid back, a cash entry, the
    /// typed balances; `failure` makes the backend send the accounts as a failure.
    static func finish(_ setup: Setup, _ backend: PhoneBackend, now: Date = .now) async throws {
        let ledger = backend.ledger
        let payments = try await ledger.allStoredPayments()
        for payment in payments {
            if payment.text.contains("Sparplan Weidensteg Fonds") || payment.text.contains("Verkauf Weidensteg Fonds") {
                try await ledger.setCategory(payment.id, category: CategoryCatalog.savings, source: .manual)
            } else if payment.text.contains("Umbuchung Notgroschen") || payment.text.contains("Umbuchung vom Sparbuch") {
                try await ledger.setCategory(payment.id, category: CategoryCatalog.ownTransfers, source: .manual)
            }
        }
        try await backend.refresh()
        if let concert = payments.first(where: { $0.counterparty == concertShop }),
           let half = payments.first(where: { $0.counterparty == concertFriend }) {
            _ = try await backend.setPayback(from: half.id, to: concert.id, amount: SampleHome.amount(42))
        }
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        if let month = calendar.date(byAdding: .month, value: -2, to: thisMonth),
           let day = calendar.date(byAdding: .day, value: 4, to: month) {
            _ = try await backend.addCashEntry(CashEntryDraft(
                direction: .out, amount: SampleHome.amount(60), date: ReceiptDay.day(day), what: "Flohmarkt am Krähengarten",
                currency: SampleHome.written.code))
        }
        let today = ReceiptDay.day(now)
        let erlensteg = payments.first { $0.text.contains("Sparplan Weidensteg Fonds") }?.account
        let paypal = payments.first { $0.counterparty == "Spieleladen Würfelwinkel" }?.account
        var typed: [(String?, Int)] = []
        switch setup {
        case .known: typed = [(erlensteg, 186_000), (paypal, 6_200)]
        case .break: typed = [(paypal, 6_200)]
        case .partial, .failure: break
        }
        for case let (account?, cents) in typed {
            let token = await ledger.batchObserver().token
            let balance = TypedBalance(day: today, cents: SampleHome.hundredths(cents), currency: SampleHome.written.code)
            _ = try await backend.setTypedBalance(balance, accountID: account, matching: token)
        }
        if setup == .failure { backend.accountsFailure = failure(today: today) }
        try await backend.refresh()
    }

    /// The accounts as the engine sends a failure (`accountsError`): the code, no months, no balances.
    static func failure(today: String) -> AccountsProjection? {
        let month = String(today.prefix(7))
        let json = """
            {"error":{"code":"reconciliationMismatch","monthKey":"\(month)"},
             "latest":{"asOf":"\(today)","knownCount":0,"accountCount":0,"totalCents":null,"rows":[]},
             "months":{},"absolutePoints":[],"changePoints":[],"transfersByMonth":{}}
            """
        return try? JSONDecoder().decode(AccountsProjection.self, from: Data(json.utf8))
    }
}
#endif
