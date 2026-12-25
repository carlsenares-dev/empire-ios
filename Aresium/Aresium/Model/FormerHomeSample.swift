#if DEBUG
import Foundation

/// `-sampleFormerHome` (with `-samplePhone`): a store that added up in another currency before. From that time it has an
/// account whose payments are all in the former currency; an account in today's whose typed balance is still in the
/// former one, so that a new one asks before it replaces it; two entries by hand; and a cash receipt with what it cost.
@MainActor
enum FormerHomeSample {
    static let travelAccount = "Reisekonto", householdAccount = "Haushaltskonto"
    static let entry = "Kiosk am Seeufer", received = "Trinkgeldkasse", receipt = "Fictional Travel Books"

    /// Made-up test IBANs.
    private static let travelIBAN = "DE57000000000000000010", householdIBAN = "DE30000000000000000011"

    static func add(to phone: PhoneBackend, now: Date = .now) async throws {
        let ledger = phone.ledger, foreign = SampleHome.foreign, home = SampleHome.written
        guard let former = HomeCurrency(foreign.first) else { return }
        try await ledger.setHomeCurrency(former)
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        func day(_ number: Int, monthsBack: Int) -> String {
            let month = calendar.date(byAdding: .month, value: -monthsBack, to: thisMonth) ?? thisMonth
            return ReceiptDay.day(calendar.date(byAdding: .day, value: number - 1, to: month) ?? month)
        }
        func file(_ name: String, _ iban: String, _ currency: String,
                  _ payments: [(day: Int, name: String, kind: String, text: String, amount: String, sign: String)]) -> ImportFile {
            var lines = ["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
            for back in (1...3).reversed() {
                for payment in payments {
                    let date = day(payment.day, monthsBack: back).split(separator: "-").reversed().joined(separator: ".")
                    lines.append("\(iban);\(date);\(date);\(payment.name);\(payment.kind);\(payment.text);\(payment.amount);\(currency);\(payment.sign);")
                }
            }
            return ImportFile(name: name, data: Data((lines.joined(separator: "\n") + "\n").utf8))
        }
        let files = [
            file("Umsaetze-\(travelAccount).csv", travelIBAN, former.code,
                 [(4, "Bergbahn Gipfelfarn", "Kartenzahlung", "Tageskarte", "64,00", "S"),
                  (9, "Gasthaus Alpenknick", "Kartenzahlung", "Abendessen", "48,50", "S"),
                  (21, "Ferienwohnung Talwinkel", "Gutschrift", "Erstattung Kaution", "150,00", "H")]),
            file("Umsaetze-\(householdAccount).csv", householdIBAN, home.code,
                 [(6, "Kurt Beispielsteg", "Gutschrift", "Haushaltsgeld", SampleHome.text("250,00"), "H"),
                  (12, "Gemüsehof Rübenrain", "Kartenzahlung", "Einkauf", SampleHome.text("36,40"), "S")]),
        ]
        let results = try await phone.importMadeUp(files)
        for (result, name) in zip(results, [travelAccount, householdAccount]) {
            guard let account = result.accountID else { continue }
            try await ledger.renameMadeUpAccounts(to: name, only: account)
            let balance = TypedBalance(day: day(1, monthsBack: 1), cents: name == travelAccount ? 82_000 : 124_050,
                                       currency: former.code)
            let token = await ledger.batchObserver().token
            _ = try await phone.setTypedBalance(balance, accountID: account, matching: token)
        }
        try await phone.addCashEntry(CashEntryDraft(direction: .in, amount: 100, date: day(8, monthsBack: 1), what: received,
                                                    category: "selling-things", currency: former.code))
        try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 18.50, date: day(10, monthsBack: 1), what: entry,
                                                    category: "eating-out", currency: former.code))
        _ = try await phone.saveReceipt(ReceiptDraft(
            date: day(11, monthsBack: 1), shop: receipt, total: 24, currency: foreign.second, euroAmount: 21.80, method: .cash,
            category: nil, categorySource: .none, rows: [receipt.uppercased(), "TOTAL \(foreign.second) 24.00"], from: "text",
            homeAmountCurrency: former.code))
        try await ledger.setHomeCurrency(home)
        try await phone.refresh()
    }
}
#endif
