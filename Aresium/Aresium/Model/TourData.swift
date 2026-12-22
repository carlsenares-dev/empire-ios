import Foundation

nonisolated enum TourData {
    /// The categories the made-up person ticked.
    static let chosen = ["groceries", "drugstore", "eating-out", "coffee-snacks", "rent", "utilities", "internet-phone",
                         "bus-train", "subscriptions", "insurance", "cash", "salary", "selling-things", "clothes", "other"]

    static let paybackTripName = "Atelier Glasfarn"
    static let paybackPersonName = "Timo Bruchweide"
    /// The made-up account's name in the tour: no real bank's.
    static let accountName = "Bank"

    /// One category of the example month: its id in the catalog (for its symbol) and its piece of the bar.
    struct ExampleRow: Equatable {
        let id: String
        let bar: IncomeBar.Row
    }

    /// The sample's amounts are made up in cents. A currency without decimals has as many units as another has cents
    /// (45.00 becomes 4500), so a rent stays a rent. In hundredths of the currency.
    private static func hundredths(_ cents: Int, in currency: HomeCurrency) -> Int {
        currency.decimals == 0 ? cents * 100 : cents
    }

    /// Four categories from a complete sample month, in whole units; one the catalog lacks is left out.
    static func exampleMonth(catalog: CategoryCatalog, currency: HomeCurrency = .current,
                             language: AppLanguage = .current) -> [ExampleRow] {
        let categories = [("rent", 900), ("groceries", 365), ("cash", 100), ("bus-train", 50)]
        return categories.compactMap { id, amount in
            catalog.category(id).map {
                ExampleRow(id: id, bar: IncomeBar.Row(name: $0.name(in: language), cents: hundredths(amount * 100, in: currency),
                                                      color: catalog.look(id).color))
            }
        }
    }

    /// Links the made-up payback; the trip's id (nil when the file had no trip).
    @MainActor @discardableResult
    static func linkSamplePayback(in phone: PhoneBackend) async throws -> String? {
        let payments = try await phone.ledger.countedPayments().rows
        guard let expense = payments.first(where: { $0.place == paybackTripName }),
              let incoming = payments.first(where: { $0.place == paybackPersonName }) else { return nil }
        // All of it, whatever the currency's units.
        _ = try await phone.setPayback(from: incoming.id, to: expense.id, amount: incoming.amountValue)
        return expense.id
    }

    /// The category the tour points at first ("Tap a category"): it has a few shops, each paid several times.
    static let firstCategory = "groceries"

    /// The made-up person's own category, in the app's language.
    static func customName(_ language: AppLanguage = .current) -> String { language.string("Pottery") }

    /// The made-up bank file for the nine months up to `now`; `fillThisMonth` dates this month's payments within the
    /// days gone by, so the current month is full on any day (the tour opens on "this month"). Every payment states
    /// `currency`.
    static func bankFile(now: Date, fillThisMonth: Bool = true, calendar: Calendar = .current,
                         currency: HomeCurrency = .euro) -> ImportFile {
        ImportFile(name: "Umsaetze-Girokonto.csv",
                   data: Data(sampleCSV(now: now, fillThisMonth: fillThisMonth, calendar: calendar, currency: currency).utf8))
    }

    static func sampleCSV(now: Date, fillThisMonth: Bool = false, calendar: Calendar = .current,
                          currency: HomeCurrency = .euro) -> String {
        struct Row { let day: Date; let who: String; let kind: String; let text: String; let cents: Int }
        var rows: [Row] = []
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now))!
        let monthNames = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober",
                          "November", "Dezember"]
        var seed = 101
        func next(_ range: Int) -> Int { seed = (seed * 1103 + 12345) % 65536; return seed % range }
        for back in (0..<9).reversed() {
            let month = calendar.date(byAdding: .month, value: -back, to: thisMonth)!
            let days = calendar.range(of: .day, in: .month, for: month)!.count
            let today = calendar.component(.day, from: now)
            let lastDay = back == 0 ? today : days
            let name = monthNames[calendar.component(.month, from: month) - 1]
            func on(_ day: Int) -> Date? {
                // This month, filled: the month's days are pressed into the days gone by (all on the 1st, on the 1st).
                if back == 0 && fillThisMonth {
                    let pressed = max(1, Int((Double(min(day, days)) * Double(today) / Double(days)).rounded(.up)))
                    return calendar.date(byAdding: .day, value: min(pressed, today) - 1, to: month)
                }
                return day <= lastDay ? calendar.date(byAdding: .day, value: day - 1, to: month) : nil
            }
            func add(_ day: Int, _ who: String, _ kind: String, _ text: String, _ cents: Int) {
                if let date = on(day) { rows.append(Row(day: date, who: who, kind: kind, text: text, cents: cents)) }
            }
            add(1, "Flintbogen Maschinenbau GmbH", "Gehalt/Rente", "Gehalt \(name)", 300_000)
            add(2, "Hausverwaltung Dahlienwinkel", "Dauerauftrag", "Miete \(name)", -90_000)
            add(3, "Gebrauchtwaren am Erlenbogen", "Gutschrift", "Verkauf \(name)", 10_000)
            add(5, "Stadtwerke Dornfleth", "Lastschrift", "Abschlag Strom \(name)", -4_500)
            add(6, "Farnwelle Mobilfunk GmbH", "Lastschrift", "Mobilfunk \(name)", -3_000)
            add(7, "Verkehrsbetriebe Quarzstadt", "Lastschrift", "Monatskarte \(name)", -5_000)
            add(8, "Nadeltakt Musikabo", "Lastschrift", "Nadeltakt Musikabo Premium", -1_000)
            add(9, "Flimmerhain Videoabo", "Lastschrift", "Flimmerhain Videoabo", -1_500)
            add(14, "Morgensteg Versicherung AG", "Lastschrift", "Haftpflichtversicherung Monatsbeitrag", -900)
            for week in 0..<5 {
                let shoppingDay = 4 + week * 6
                add(shoppingDay, "NIMBO Supermarkt GmbH", "Kartenzahlung", "NIMBO Supermarkt", -(2_000 + next(4_500)))
                add(6 + week * 6, "Wolkora Supermarkt", "Kartenzahlung", "Wolkora sagt Danke", -(900 + next(2_500)))
                add(5 + week * 6, "Baeckerei Mohnbogen", "Kartenzahlung", "Bäckerei", -(250 + next(600)))
            }
            add(2 + (back * 5) % 27, "Supermarkt Finkenkorb", "Kartenzahlung", "Supermarkt Finkenkorb Dornfleth",
                -(1_640 + back * 37))
            add(1 + (back * 7 + 3) % 28, "Supermarkt Finkenkorb", "Kartenzahlung", "Supermarkt Finkenkorb Dornfleth",
                -(2_180 - back * 23))
            add(1 + (back * 9 + 6) % 28, "Drogerie Lindenhain", "Kartenzahlung", "Drogerie Lindenhain Dornfleth",
                -(800 + next(2_200)))
            add(1 + (back * 11 + 9) % 28, "Bistro am Lindenknick", "Kartenzahlung", "Bistro am Lindenknick",
                -(1_800 + next(3_000)))
            add(18, "Geldautomat Erlensteg Bank", "Auszahlung", "Bargeldauszahlung", -10_000)
            add(1 + (back * 13 + 12) % 28, "Keramikatelier Lehmwinkel", "Kartenzahlung", "Eintritt",
                -(1_200 + next(500)))
            add(24, "Tintenwinkel Schreibwaren", "Kartenzahlung", "Einkauf", -(500 + next(4_000)))
            if back % 3 == 1 { add(26, "Fadenweide Mode SE", "Lastschrift", "Bestellung", -(3_000 + next(6_000))) }
        }
        let tripDay = calendar.date(byAdding: .day, value: -4, to: thisMonth)!
        rows.append(Row(day: tripDay, who: paybackTripName, kind: "Kartenzahlung", text: "Material", cents: -12_800))
        rows.append(Row(day: calendar.date(byAdding: .day, value: 1, to: tripDay)!, who: paybackPersonName,
                        kind: "Gutschrift", text: "Anteil Atelier", cents: 6_400))
        rows.sort { $0.day < $1.day }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "dd.MM.yyyy"
        func written(_ cents: Int) -> String {
            let value = abs(cents)
            // Without a thousands point it reads one way only.
            if currency.decimals == 0 { return String(value) }
            let whole = String(value / 100)
            var grouped = ""
            for (index, digit) in whole.reversed().enumerated() {
                if index > 0 && index % 3 == 0 { grouped.append(".") }
                grouped.append(digit)
            }
            return String(grouped.reversed()) + "," + String(format: "%02d", value % 100)
        }
        var balance = 100_000
        var lines = ["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
        for row in rows {
            balance += row.cents
            let day = formatter.string(from: row.day)
            lines.append(";\(day);\(day);\(row.who);\(row.kind);\(row.text);\(written(row.cents));\(currency.code);\(row.cents < 0 ? "S" : "H");\(written(balance))")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
