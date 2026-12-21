#if DEBUG
import Foundation

enum ForeignCurrencySample {
    /// A made-up account (the IBAN's check digits are valid, the account is not real).
    static let iban = "DE14000000000000000008"

    static func file(now: Date) -> ImportFile {
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        // Current opens on the month before in a month's first days (`CurrentMonth`); this is the one before that.
        let back = calendar.component(.day, from: now) <= CurrentMonth.earlyDays ? 2 : 1
        let month = calendar.date(byAdding: .month, value: -back, to: thisMonth) ?? thisMonth
        func date(_ day: Int) -> String {
            let date = calendar.date(byAdding: .day, value: day - 1, to: month) ?? month
            return ReceiptDay.day(date).split(separator: "-").reversed().joined(separator: ".")
        }
        var lines = ["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
        for (day, who, text, amount, currency) in [(3, "Museum am Spindelrain AG", "Eintritt", "80,50", "CHF"),
                                                   (5, "Kantine am Kellenrain", "Mittagessen", "40,00", "CHF"),
                                                   (8, "Fictional Diner", "Card payment", "25,00", "USD")] {
            lines.append("\(iban);\(date(day));\(date(day));\(who);Kartenzahlung;\(text);\(amount);\(currency);S;")
        }
        return ImportFile(name: "Umsaetze-Zweitkarte.csv", data: Data((lines.joined(separator: "\n") + "\n").utf8))
    }
}
#endif
