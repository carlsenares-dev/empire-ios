#if DEBUG
import Foundation

enum ForeignCurrencySample {
    /// A made-up account (the IBAN's check digits are valid, the account is not real).
    static let iban = "DE14000000000000000008"

    /// Two payments in the first and one in the second currency that isn't the home one.
    static func file(now: Date) -> ImportFile {
        let (first, second) = SampleHome.foreign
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
        for (day, who, text, amount, currency) in [(3, "Museum am Spindelrain AG", "Eintritt", "80,50", first),
                                                   (5, "Kantine am Kellenrain", "Mittagessen", "40,00", first),
                                                   (8, "Fictional Diner", "Card payment", "25,00", second)] {
            lines.append("\(iban);\(date(day));\(date(day));\(who);Kartenzahlung;\(text);\(amount);\(currency);S;")
        }
        return ImportFile(name: "Umsaetze-Zweitkarte.csv", data: Data((lines.joined(separator: "\n") + "\n").utf8))
    }
}

/// Made-up files that leave something open about their currencies (`-sampleCurrency`). What they state is the home
/// currency and another one; `tie` and `bhd` are about codes that can't decide it, so they keep theirs.
enum OpenCurrencySample {
    static func file(_ kind: String) -> ImportFile? {
        let bank = "IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"
        func known(_ codes: [String]) -> [String] {
            [bank] + codes.enumerated().map { index, code in
                let amount = "1\(index),50", home = code.isEmpty || code == SampleHome.written.code
                return "\(ForeignCurrencySample.iban);0\(index + 1).10.2025;0\(index + 1).10.2025;Fictional Shop \(index + 1);Kartenzahlung;"
                    + "Card payment;\(home ? SampleHome.text(amount) : amount);\(code);S;"
            }
        }
        let lines: [String]
        switch kind {
        // An unknown bank's file without a currency column: "Does this look right?" with the currency.
        case "open":
            // Without decimals the reader knows a column of amounts by its thousands comma ("-1,800").
            func amount(_ euros: Double) -> String {
                guard SampleHome.written.decimals == 0 else { return String(format: "%.2f", euros) }
                return Int(SampleHome.amount(euros)).formatted(.number.locale(Locale(identifier: "en_US")))
            }
            lines = ["Date;Name;Details;Amount", "2025-10-01;Fictional Bakery;Card payment;\(amount(-4.20))",
                     "2025-10-02;Fictional Books;Card payment;\(amount(-18))",
                     "2025-10-03;Fictional Employer;Salary;\(amount(2_100))",
                     "2025-10-05;Fictional Cinema;Card payment;\(amount(-11.50))"]
        // A card whose purchases have no minus: most of it would come in. `long`: with a name of 900 characters.
        case "card", "long":
            let hotel = String(repeating: "FICTIONAL HOTEL ", count: kind == "long" ? 56 : 1)
            lines = ["Date;Description;Amount", "2025-10-01;FICTIONAL MARKET;54.20", "2025-10-14;\(hotel);220.00",
                     "2025-10-16;FICTIONAL CINEMA;11.50", "2025-10-20;PAYMENT THANK YOU;-285.70"]
        // A bank Aresium knows, with empty cells in the currency column: the short sheet.
        case "known": lines = known(["", "", SampleHome.written.code, SampleHome.foreign.first])
        case "tie": lines = known(["GBP", "GBP", "GBP", "USD", "USD", "USD"])
        case "bhd": lines = known(["BHD", "BHD"])
        default: return nil
        }
        return ImportFile(name: "Sample-\(kind).csv", data: Data((lines.joined(separator: "\n") + "\n").utf8))
    }
}
#endif
