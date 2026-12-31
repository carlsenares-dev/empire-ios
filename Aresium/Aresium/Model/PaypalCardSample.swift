#if DEBUG
import Foundation

/// PayPal purchases paid by card, all made up, and the bills of that card at the bank (with `-samplePhone`).
/// `-samplePaypalCard one|several`: one account has card bills, or two; PayPal's file comes in now, so the import's
/// result asks. `-samplePaypalStored`: it is there already, so only Month has the line. `-samplePaypalAnswer yes|no`: and
/// the question was answered, yes for the first account.
@MainActor
enum PaypalCardSample {
    /// `card`: what the card paid where the rest came from the balance at PayPal.
    private static let purchases: [(daysAgo: Int, shop: String, cents: Int, card: Int?)] = [
        (41, "Teehaus Mondkanne", 1_890, nil), (46, "Buchladen Tavrix", 2_450, nil),
        (52, "Strickwerk Quarz", 6_490, 4_000), (57, "Kerzen am Fernrain", 1_675, nil),
        (63, "Seifenkontor Lumen", 1_120, nil), (71, "Schuhhaus Wendelpfad", 8_995, nil),
        (78, "Halmwind Quibber", 1_399, nil), (84, "Teehaus Mondkanne", 2_210, nil),
        (90, "Buchladen Tavrix", 1_780, nil),
    ]
    private static let bills: [(daysAgo: Int, cents: Int)] = [(55, 41_235), (25, 50_000)]
    private static let otherBills: [(daysAgo: Int, cents: Int)] = [(59, 28_410), (28, 31_280)]
    /// The second account's, a made-up test number. It also has a payment before the first purchase and one after the bills.
    private static let otherIBAN = "DE41000000000000000007"

    static func start(_ phone: PhoneBackend, now: Date = .now) async throws -> ImportFile? {
        guard let kind = LaunchArguments.value("-samplePaypalCard") else { return nil }
        let german = AppLanguage.current == .german
        try await phone.importMadeUp([bank("Umsaetze-Kartenabrechnungen.csv", bills: bills, now: now)])
        try await name(german ? "Girokonto" : "Everyday", accountWith: bills[0].cents, in: phone)
        if kind == "several" {
            try await phone.importMadeUp([bank("Umsaetze-Gemeinschaftskonto.csv", iban: otherIBAN, bills: otherBills, now: now)])
            try await name(german ? "Gemeinschaftskonto" : "Joint account", accountWith: otherBills[0].cents, in: phone)
        }
        try await phone.refresh()
        guard SampleLaunch.current.contains("-samplePaypalStored") || LaunchArguments.value("-samplePaypalAnswer") != nil else {
            return paypal(now: now)
        }
        try await phone.importMadeUp([paypal(now: now)])
        if let answer = LaunchArguments.value("-samplePaypalAnswer") {
            let dashboard = try await phone.dashboard()
            guard let revision = dashboard.ledgerRevision else { return nil }
            let first = PaypalCardSetting(dashboard: dashboard, answer: nil).accounts.first?.id
            try await phone.answerCardPurchases(paidFrom: answer == "yes" ? first : nil, matching: revision)
        }
        return nil
    }

    private static func name(_ name: String, accountWith cents: Int, in phone: PhoneBackend) async throws {
        let bill = try await phone.ledger.allStoredPayments()
            .first { $0.text.contains("Kreditkartenabrechnung") && Int((-$0.amountValue * 100).rounded()) == cents }
        if let bill { try await phone.ledger.renameMadeUpAccounts(to: name, only: bill.account) }
    }

    /// A whole account with card bills, for a store of its own.
    static func account(now: Date = .now) -> ImportFile { bank("Umsaetze.csv", iban: otherIBAN, bills: bills, now: now) }

    private static func bank(_ name: String, iban: String = "", bills: [(daysAgo: Int, cents: Int)], now: Date) -> ImportFile {
        var lines = ["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
        func add(_ daysAgo: Int, _ name: String, _ text: String, _ cents: Int) {
            lines.append("\(iban);\(day(daysAgo, now));\(day(daysAgo, now));\(name);Lastschrift;\(text);\(euros(cents));EUR;S;")
        }
        if !iban.isEmpty { add(110, "Stromkontor Quibberau", "Abschlag", 6_200) }
        for bill in bills { add(bill.daysAgo, "Kartenservice Nordlicht", "Kreditkartenabrechnung", bill.cents) }
        if !iban.isEmpty { add(12, "Stromkontor Quibberau", "Abschlag", 6_200) }
        return file(name, lines)
    }

    static func paypal(now: Date = .now) -> ImportFile {
        var lines = ["Datum,Name,Typ,Status,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Zugehöriger Transaktionscode"]
        for (index, one) in purchases.enumerated() {
            let day = day(one.daysAgo, now), amount = euros(one.cents), card = euros(one.card ?? one.cents)
            lines.append("\(day),\(one.shop),Allgemeine Zahlung,Abgeschlossen,EUR,\"-\(amount)\",\"-\(amount)\",MADEUP-CARD-BUY-\(index),Soll,")
            lines.append("\(day),,Allgemeine Gutschrift auf Kreditkarte,Abgeschlossen,EUR,\"\(card)\",\"\(card)\",MADEUP-CARD-IN-\(index),Haben,MADEUP-CARD-BUY-\(index)")
        }
        return file("PayPal.csv", lines)
    }

    private static func file(_ name: String, _ lines: [String]) -> ImportFile {
        ImportFile(name: name, data: Data((lines.joined(separator: "\n") + "\n").utf8))
    }

    private static func day(_ daysAgo: Int, _ now: Date) -> String {
        let date = ReceiptDay.calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
        return ReceiptDay.day(date).split(separator: "-").reversed().joined(separator: ".")
    }

    private static func euros(_ cents: Int) -> String { String(format: "%d,%02d", cents / 100, cents % 100) }
}
#endif
