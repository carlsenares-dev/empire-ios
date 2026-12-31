#if DEBUG
import Foundation

/// Purchases paid with PayPal, all made up, that stand in the bank's file and in PayPal's (with `-samplePhone`).
/// PayPal's file comes in now. `-samplePaypal import`: the person had sorted the bank's payments but one, and each counts
/// once. `-samplePaypal twice`: PayPal's file doesn't say that it took the money for three of them. `-samplePaypal missing`:
/// it has no purchase for three that nobody had sorted.
@MainActor
enum PaypalSample {
    private static let purchases: [(daysAgo: Int, shop: String, cents: Int, category: String?)] = [
        (4, "Teehaus Mondkanne", 1_890, "coffee-snacks"), (6, "Halmwind Quibber", 2_450, nil),
        (9, "Kerzen am Fernrain", 1_675, "other"), (12, "Strickwerk Quarz", 6_490, "clothes"),
        (17, "Seifenkontor Lumen", 1_120, "drugstore"), (23, "Buchladen Tavrix", 1_399, "other"),
        (31, "Teehaus Mondkanne", 2_210, "coffee-snacks"), (38, "Schuhhaus Wendelpfad", 8_995, "clothes"),
        (44, "Kerzen am Fernrain", 2_340, "other"), (52, "Seifenkontor Lumen", 980, "drugstore"),
        (67, "Strickwerk Quarz", 4_250, "clothes"), (81, "Teehaus Mondkanne", 1_780, "coffee-snacks"),
    ]

    /// The three, inside the days of PayPal's file.
    private static let apart = 4..<7

    static func start(_ phone: PhoneBackend, now: Date = .now) async throws -> ImportFile? {
        guard let step = LaunchArguments.value("-samplePaypal") else { return nil }
        func day(_ daysAgo: Int) -> String {
            let date = ReceiptDay.calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
            return ReceiptDay.day(date).split(separator: "-").reversed().joined(separator: ".")
        }
        func euros(_ cents: Int) -> String { String(format: "%d,%02d", cents / 100, cents % 100) }
        var bank = ["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
        var paypal = ["Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Zugehöriger Transaktionscode"]
        for (index, one) in purchases.enumerated() {
            let amount = euros(one.cents)
            bank.append(";\(day(one.daysAgo - 1));\(day(one.daysAgo - 1));PayPal Europe S.a.r.l. et Cie S.C.A;Lastschrift;Ihr Einkauf bei \(one.shop);\(amount);EUR;S;")
            if step == "missing", apart.contains(index) { continue }
            paypal.append("\(day(one.daysAgo)),\(one.shop),Allgemeine Zahlung,EUR,\"-\(amount)\",\"-\(amount)\",MADEUP-BUY-\(index),Debit,")
            if step == "twice", apart.contains(index) { continue }
            paypal.append("\(day(one.daysAgo)),\(one.shop),Bankgutschrift auf PayPal-Konto,EUR,\"\(amount)\",\"\(amount)\",MADEUP-IN-\(index),Credit,MADEUP-BUY-\(index)")
        }
        try await phone.importMadeUp([ImportFile(name: "Umsaetze-PayPal-Zahlungen.csv", data: Data((bank.joined(separator: "\n") + "\n").utf8))])
        for payment in try await phone.ledger.allStoredPayments() where payment.source == "bank" {
            guard let index = purchases.firstIndex(where: { payment.text.hasSuffix($0.shop) && Int((-payment.amountValue * 100).rounded()) == $0.cents }),
                  step != "missing" || !apart.contains(index), let category = purchases[index].category else { continue }
            try await phone.ledger.setCategory(payment.id, category: category, source: .manual)
        }
        try await phone.refresh()
        return ImportFile(name: "PayPal.csv", data: Data((paypal.joined(separator: "\n") + "\n").utf8))
    }
}
#endif
