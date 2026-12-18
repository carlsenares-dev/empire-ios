#if DEBUG
import Foundation

// Made-up bank files for the looks on trial: ten years of months, card payments with raw bank texts, a very large month.
extension PhoneSample {
    private static let trialHeader = "IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"

    private static func trialRow(_ date: Date, _ name: String, cents: Int, purpose: String) -> String {
        let calendar = ReceiptDay.calendar
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd.MM.yyyy"
        let day = formatter.string(from: date)
        let amount = String(format: "%d,%02d", abs(cents) / 100, abs(cents) % 100)
        return ";\(day);\(day);\(name);\(cents < 0 ? "Lastschrift" : "Gutschrift");\(purpose);\(amount);EUR;\(cents < 0 ? "S" : "H");"
    }

    /// `-sampleYears`: the 119 months before this one (ten years with it): pay, rent and shopping, now and then a trip.
    static func yearsLines(now: Date) -> String {
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        var lines = [trialHeader]
        for back in 1..<120 {
            guard let month = calendar.date(byAdding: .month, value: -back, to: thisMonth) else { continue }
            func day(_ number: Int) -> Date { calendar.date(byAdding: .day, value: number - 1, to: month) ?? month }
            lines.append(trialRow(day(1), "Fiktiv Arbeitgeber GmbH", cents: 265_000 + (back % 7) * 3_500, purpose: "Gehalt"))
            lines.append(trialRow(day(3), "Fiktiv Wohnbau eG", cents: -92_000, purpose: "Miete"))
            lines.append(trialRow(day(15), "KORNBLICK SAGT DANKE 0412", cents: -(28_000 + (back % 5) * 2_300),
                                  purpose: "Kartenzahlung"))
            if back % 11 == 4 { lines.append(trialRow(day(20), "Fiktiv Reisebuero", cents: -340_000, purpose: "Reise")) }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// `-sampleBankTexts`: card payments of the last days under made-up bank texts as banks write them.
    static func bankTextLines(now: Date) -> String {
        let calendar = ReceiptDay.calendar
        let rows: [(Int, String, Int)] = [
            (0, "PAYPAL *KORNBLICKSHOP 4029357733", -3_490), (0, "SUMUP *CAFE LUMBRA", -460),
            (1, "SQ *FELDMARK BAECKEREI", -785), (1, "Quarzo, UAB", -2_940), (2, "VELARO MOBILITY GMBH", -1_200),
            (3, "Lumbra Media S.a.r.l.", -999), (3, "PayPal (Europe) S.a.r.l. et Cie, S.C.A.", -1_800),
            (4, "KORNBLICK SAGT DANKE 0412", -6_327), (5, "OSTWERK MARKT FIL.0815//MUSTERSTADT/DE", -2_215),
            (6, "TANKPUNKT 2231 MUSTERSTADT DE", -5_840), (7, "ORBIS DIGITAL SERVICES LTD #A1B2C3", -1_499),
            (8, "Stadtwerke Beispielhausen GmbH & Co. KG", -7_100), (9, "NORDLICHT BUCHHANDLUNG E.K.", -1_650),
            (10, "ZTL*BISTRO SALBEI", -2_380), (11, "VISA MARENA HOTELS B.V.", -21_200), (12, "IZ *KIOSK AM PARK", -320),
            (12, "MUSTER-BAU UG (HAFTUNGSBESCHRAENKT)", -48_000),
        ]
        let lines = rows.map { row in
            trialRow(calendar.date(byAdding: .day, value: -row.0, to: now) ?? now, row.1, cents: row.2,
                     purpose: "Kartenzahlung")
        }
        return ([trialHeader] + lines).joined(separator: "\n") + "\n"
    }

    /// `-sampleBig <euros>`: yesterday, so much (and 45.67 €) in and 83 % of it out.
    static func bigLines(euros: Int, now: Date) -> String {
        let day = ReceiptDay.calendar.date(byAdding: .day, value: -1, to: now) ?? now
        return [trialHeader, trialRow(day, "Fiktiv Grundstuecksverkauf", cents: euros * 100 + 4_567, purpose: "Kaufpreis"),
                trialRow(day, "Fiktiv Bautraeger GmbH", cents: -(euros * 83 + 1_234), purpose: "Rechnung 3901")]
            .joined(separator: "\n") + "\n"
    }
}
#endif
