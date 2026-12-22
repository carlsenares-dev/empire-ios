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
            lines.append(trialRow(day(1), "Siebfarn Anlagenbau GmbH", cents: 265_000 + (back % 7) * 3_500, purpose: "Gehalt"))
            lines.append(trialRow(day(3), "Wohnbaugenossenschaft Flechtweide eG", cents: -92_000, purpose: "Miete"))
            lines.append(trialRow(day(15), "KORNBLICK SAGT DANKE 0412", cents: -(28_000 + (back % 5) * 2_300),
                                  purpose: "Kartenzahlung"))
            if back % 11 == 4 { lines.append(trialRow(day(20), "Reisebuero Kofferfarn", cents: -340_000, purpose: "Reise")) }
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

    /// `-sampleOdd`'s own category, with a name of 40 characters, and the payment sorted into it (`finishOdd`).
    static let oddCategoryName = "Haushaltswaren und andere Kleinigkeiten!"
    static let oddCategoryShop = "Sonderposten am Kramsteg"
    /// `-sampleOdd`'s name of 80 characters with spaces and its word of 60 letters.
    static let oddLongName = "Eichenklamm Gesellschaft fuer Schreibwaren und Handwerksbedarf mit Hauslieferung"
    static let oddLongWord = "Dornflethdampfschifffahrtsgesellschaftskapitaensmuetzenladen"
    static let oddHouseSeller = "Ziegelfurt Immobilien GmbH"

    /// `-sampleOdd`: made-up payments no screen may break on. Today: 9,999,999.99 out and 1,234,567.89 in (a month over a
    /// million on both sides), names of 80 characters and of one 60-letter word, emoji, Arabic, Hebrew, Chinese, all
    /// capitals, all lower case, only digits, only punctuation, empty and blank names, zero-width and control characters,
    /// 0.00 and 0.01, shops in many categories, and payments through PayPal and Klarna, with and without a shop in their
    /// text. The 10th of last month: 200 payments; the 12th: −50,000,000.00. Two years back a month with only income,
    /// 31 December 1999 one payment, and one a year from today; the months between them are empty.
    static func oddLines(now: Date) -> String {
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let lastMonth = calendar.date(byAdding: .month, value: -1, to: thisMonth) ?? thisMonth
        func day(_ number: Int, of month: Date) -> Date { calendar.date(byAdding: .day, value: number - 1, to: month) ?? month }
        let paypal = "PayPal Europe S.a.r.l. et Cie S.C.A"
        let today: [(String, Int, String)] = [
            ("Juwelier Silberknick", -999_999_999, "Rechnung 1"),
            ("Finkenbogen Losverein", 123_456_789, "Gewinn"),
            (oddLongName, -4_990, "Kartenzahlung"), (oddLongWord, -1_290, "Kartenzahlung"),
            ("🍕 Pizzeria del Forno Rivoalto 🎉", -2_350, "Kartenzahlung"), ("مخبز الخيال", -480, "Kartenzahlung"),
            ("מאפיית הדמיון", -620, "Kartenzahlung"), ("虚构面包店", -730, "Kartenzahlung"),
            ("FEDERKNICK GROSSHANDEL FUER BUEROBEDARF", -8_900, "Kartenzahlung"), ("kieselwinkel kiosk am eck", -250, "Kartenzahlung"),
            ("4711 0815 2342", -1_000, "Kartenzahlung"), ("!!! ??? ...", -1_100, "Kartenzahlung"),
            ("", -1_200, "Kartenzahlung"), ("   ", -1_300, "Kartenzahlung"),
            ("Farn\u{200B}bogen\u{200D}la\u{2060}den", -1_400, "Kartenzahlung"), ("Glocken\u{0007}steg\u{0001}", -1_500, "Kartenzahlung"),
            ("Kramladen am Schleifsteg", 0, "Storno"), ("Knopftruhe am Erlenrain", -1, "Kartenzahlung"),
            ("Apotheke am Lindenknick", -1_890, "Kartenzahlung"), ("Tankstelle am Karrenbogen", -6_420, "Kartenzahlung"),
            ("Kino Lichtschwalbe", -1_200, "Kartenzahlung"), ("Friseurstube Haarklee", -2_800, "Kartenzahlung"),
            ("Buchhandlung Lesefarn", -1_999, "Kartenzahlung"), ("Gasthaus Kesselwinkel", -4_350, "Kartenzahlung"),
            ("Hotel am Federsteg", -12_900, "Kartenzahlung"), ("Optik am Brillensteg", -19_900, "Kartenzahlung"),
            ("Zahnarztpraxis am Weidenknick", -9_000, "Rechnung"), ("Morgensteg Versicherung AG", -8_123, "Beitrag"),
            ("Stadtwerke Dornfleth", -7_500, "Abschlag Strom"), ("Studio Hantelhain", -2_990, "Beitrag"),
            ("Tierarztpraxis am Pfotenrain", -6_500, "Rechnung"), ("Baumarkt Schraubensteg", -3_456, "Kartenzahlung"),
            ("Parkhaus Karrenwinkel", -400, "Kartenzahlung"), ("Blumenstube Blütenrain", -1_650, "Kartenzahlung"),
            (oddCategoryShop, -2_222, "Kartenzahlung"),
            (paypal, -2_499, "PP.4711.PP . Spielwaren Kreiselrain, Ihr Einkauf bei Spielwaren Kreiselrain"),
            (paypal, -1_250, "Ihr Einkauf bei Spielwaren Kreiselrain"),
            ("PayPal (Europe) S.a r.l. et Cie, S.C.A.", -380, "Ihr Einkauf bei Baeckerei bei der Kirche"),
            (paypal, -1_500, "Ihr Einkauf bei Lena Beispiel"), (paypal, -1_799, "Your purchase at Fictional Books"),
            (paypal, -990, "Ihr Einkauf bei "), (paypal, -2_000, "PP.4712.PP . Guthaben"),
            ("Klarna Bank AB (publ)", -5_990, "Ihr Einkauf bei Fadenweide Mode"),
            ("Kassenfarn Zahlungsdienste GmbH", -1_000, "Ihr Einkauf bei Fadenweide Mode"),
        ]
        var lines = [trialHeader] + today.map { trialRow(now, $0.0, cents: $0.1, purpose: $0.2) }
        let machines = ["Snackautomat am Kieselsteg", "Kopierladen Federknick", "Parkuhr am Weidenbogen", "Waschsalon Seifenrain"]
        for index in 0..<200 {
            lines.append(trialRow(day(10, of: lastMonth), machines[index % 4], cents: -(100 + (index * 37) % 900),
                                  purpose: "Kartenzahlung"))
        }
        // As many units as cents (`SampleHome`) would be more than the reader takes in a file (1,000,000,000): a tenth.
        let price = SampleHome.written.decimals == 0 ? 500_000_000 : 5_000_000_000
        lines.append(trialRow(day(12, of: lastMonth), oddHouseSeller, cents: -price, purpose: "Kaufpreis"))
        let incomeOnly = calendar.date(byAdding: .month, value: -24, to: thisMonth) ?? thisMonth
        lines.append(trialRow(day(5, of: incomeOnly), "Siebfarn Anlagenbau GmbH", cents: 210_000, purpose: "Gehalt"))
        let millennium = calendar.date(from: DateComponents(year: 1999, month: 12, day: 31)) ?? thisMonth
        lines.append(trialRow(millennium, "Trödelstube Zeigerwinkel", cents: -1_999, purpose: "Kartenzahlung"))
        let nextYear = calendar.date(byAdding: .year, value: 1, to: now) ?? now
        lines.append(trialRow(nextYear, "Wetterbrief Wolkensteg", cents: -4_200, purpose: "Abo"))
        return lines.joined(separator: "\n") + "\n"
    }

    /// `-sampleOdd`'s last step: its shop of `oddCategoryShop` into the category of 40 characters.
    static func finishOdd(_ backend: PhoneBackend, category: String) async throws {
        guard let payment = try await backend.ledger.allStoredPayments().first(where: { $0.place == oddCategoryShop }) else { return }
        try await backend.ledger.setCategory(payment.id, category: category, source: .manual)
        try await backend.refresh()
    }

    /// `-sampleBig <euros>`: yesterday, so much (and 45.67 €) in and 83 % of it out.
    static func bigLines(euros: Int, now: Date) -> String {
        let day = ReceiptDay.calendar.date(byAdding: .day, value: -1, to: now) ?? now
        return [trialHeader, trialRow(day, "Grundstuecksbuero Ziegelfurt", cents: euros * 100 + 4_567, purpose: "Kaufpreis"),
                trialRow(day, "Lehmfurt Bautraeger GmbH", cents: -(euros * 83 + 1_234), purpose: "Rechnung 3901")]
            .joined(separator: "\n") + "\n"
    }
}
#endif
