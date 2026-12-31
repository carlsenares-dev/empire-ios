#if DEBUG
import Foundation

@MainActor
enum PhoneSample {
    /// The categories the sample person ticked, and one of their own (the tour's, in the app's language).
    static let chosen = TourData.chosen
    static var customName: String { TourData.customName() }

    /// The sample names accepted by existing screenshot launch commands.
    static func launchName(_ text: String) -> String {
        switch text {
        case "Restaurant Fiktiva": "Bistro am Lindenknick"
        case "Mietstudio Fiktivform": SharedBill.house
        default: text
        }
    }

    /// A store in a temporary folder of its own (never the phone's real one), filled unless `empty`.
    static func backend(empty: Bool, storage suppliedStorage: PhoneStorage? = nil) async throws -> (backend: PhoneBackend, storage: PhoneStorage) {
        let root = FileManager.default.temporaryDirectory.appending(path: "aresium-sample-phone-" + UUID().uuidString,
                                                                     directoryHint: .isDirectory)
        let storage = suppliedStorage ?? PhoneStorage(root: root)
        let ledger = try await Task.detached { try storage.open() }.value
        let defaults = UserDefaults(suiteName: "aresium.phone.sample")!
        CardPurchaseAnswer.write(nil, to: defaults)             // an earlier launch's answer was about another store
        let backend = PhoneBackend(ledger: ledger, engine: try await AresiumEngine.bundledForPhone(), defaults: defaults)
        // Pin the generated statement and quick-sort example independently of the dashboard's opening day.
        let sampleDay = SampleLaunch.value("-sampleOn").flatMap { ReceiptDay.date($0) }
        if let sampleDay { backend.today = { LedgerExport.day(sampleDay) } }
        try await backend.load()
        guard !empty else { return (backend, storage) }
        for id in chosen { try await ledger.choose(id) }
        let odd = SampleLaunch.current.contains("-sampleOdd")
        if SampleLaunch.current.contains("-sampleChooseAll") || odd, let catalog = backend.catalog {
            for category in catalog.defaults where !chosen.contains(category.id) { try await ledger.choose(category.id) }
        }
        // Seed the same requested ticks before import too, so screenshot fixtures can change their offers or payments.
        for id in (SampleLaunch.value("-sampleTick") ?? "").split(separator: ",").map(String.init) {
            try await ledger.choose(id)
        }
        try await backend.addCustom(named: customName, side: .spend)
        if let size = SampleLaunch.value("-sampleSize").flatMap(Int.init), size > 0 {
            try await backend.importMadeUp([SampleHome.file(sizedFile(size: size))])
            backend.setOwnNames(true)
            return (backend, storage)
        }
        // `-sampleOwn <name,name,…>`: more own categories after Pottery, each with the look its name gives it.
        for name in (SampleLaunch.value("-sampleOwn") ?? "").split(separator: ",") {
            try await backend.addCustom(named: String(name), side: .spend)
        }
        for name in (SampleLaunch.value("-sampleOwnIncome") ?? "").split(separator: ",") {
            try await backend.addCustom(named: String(name), side: .income)
        }
        for key in (SampleLaunch.value("-sampleOtherSide") ?? "").split(separator: ",").map(String.init) {
            let list = try await backend.categories()
            try await backend.setOtherSide(true, for: list.id(named: key) ?? key)
        }
        for id in (SampleLaunch.value("-sampleNoOtherSide") ?? "").split(separator: ",").map(String.init) {
            try await backend.setOtherSide(false, for: id)
        }
        if let key = SampleLaunch.value("-sampleRenameCategory"), let name = SampleLaunch.value("-categoryName") {
            let id = try await backend.categories().id(named: key) ?? key
            try await backend.rename(id, to: name)
        }
        if SampleLaunch.current.contains("-sampleFormerHome") { try await FormerHomeSample.add(to: backend) }
        let tourOnly = SampleLaunch.current.contains("-sampleTourOnly") || AccountsSample.setup != nil
        // `-sampleMadeUpNames` (the App Store screenshots): the tour's contracts under made-up names (`MadeUpContracts`).
        let madeUpNames = SampleLaunch.current.contains("-sampleMadeUpNames")
        var tourFile = TourData.sampleCSV(now: sampleDay ?? .now)
        if madeUpNames { tourFile = MadeUpContracts.rename(tourFile) }
        let savingsAccount = SampleLaunch.value("-sampleSavingsAccount")
        if savingsAccount != nil { tourFile = SavingsAccount.withTransfers(tourFile, now: .now) }
        var files = [ImportFile(name: "Umsaetze-Girokonto.csv", data: Data(tourFile.utf8))]
        if savingsAccount != nil {
            files.append(ImportFile(name: "Umsaetze-Sparkonto.csv", data: Data(SavingsAccount.file(now: .now).utf8)))
        }
        if !tourOnly {
            files.append(ImportFile(name: "Umsaetze-Girokonto-Februar.csv", data: Data(paypalBankLine.utf8)))
        }
        if SampleLaunch.current.contains("-sampleLongName") {
            files.append(ImportFile(name: "Umsaetze-Lange-Namen.csv", data: Data(longNameLines(now: .now).utf8)))
        }
        if SampleLaunch.current.contains("-sampleDay31") {
            files.append(ImportFile(name: "Umsaetze-Monatsende.csv", data: Data(day31Line(now: .now).utf8)))
        }
        if SampleLaunch.current.contains("-sampleRefund") {
            files.append(ImportFile(name: "Umsaetze-Retoure.csv", data: Data(refundLine(now: .now).utf8)))
        }
        if SampleLaunch.current.contains("-sampleShopLines") {
            files.append(ImportFile(name: "Umsaetze-Quarzo AG.csv", data: Data(shopLines(now: .now).utf8)))
        }
        if SampleLaunch.current.contains("-sampleQuickSort") {
            files.append(ImportFile(name: "Umsaetze-Privat.csv", data: Data(quickSortLines(now: sampleDay ?? .now).utf8)))
        }
        if SampleLaunch.current.contains("-sampleSuggestion") {
            files.append(ImportFile(name: "Umsaetze-Tier.csv", data: Data(petShopLines(now: .now).utf8)))
        }
        if SampleLaunch.current.contains("-sampleLoss") {
            files.append(ImportFile(name: "Umsaetze-Umzug.csv", data: Data(line(monthsBack: 4, "Moebeltransporte Klappersteg", -1_334).utf8)))
        }
        // `-sampleLargeLoss`: a large made-up bill with cents two months back, for a long negative amount.
        if SampleLaunch.current.contains("-sampleLargeLoss") {
            files.append(ImportFile(name: "Umsaetze-Werkstatt.csv",
                                    data: Data(line(monthsBack: 2, "Werkstatt am Ambossrain", cents: -1_234_567).utf8)))
        }
        if SampleLaunch.current.contains("-sampleLarge") {
            files.append(ImportFile(name: "Umsaetze-Verkauf.csv", data: Data(line(monthsBack: 1, "Autohaus Kieselsteg", 250_000).utf8)))
            files.append(ImportFile(name: "Umsaetze-Kauf.csv", data: Data(line(monthsBack: 1, "Baugesellschaft Ziegelfurt", -132_700).utf8)))
        }
        if SampleLaunch.current.contains("-sampleYears") {
            files.append(ImportFile(name: "Umsaetze-Archiv.csv", data: Data(yearsLines(now: .now).utf8)))
        }
        // `-sampleOdd`: odd data, with a category of 40 characters (`oddLines`).
        let oddCategory = odd ? try await backend.addCustom(named: oddCategoryName, side: .spend) : nil
        if odd { files.append(ImportFile(name: "Umsaetze-Sonderfaelle.csv", data: Data(oddLines(now: .now).utf8))) }
        if SampleLaunch.current.contains("-sampleBankTexts") {
            files.append(ImportFile(name: "Umsaetze-Karte.csv", data: Data(bankTextLines(now: .now).utf8)))
        }
        if let euros = SampleLaunch.value("-sampleBig").flatMap(Int.init) {
            files.append(ImportFile(name: "Umsaetze-Grundstueck.csv", data: Data(bigLines(euros: euros, now: .now).utf8)))
        }
        let sharedBill = SampleLaunch.current.contains("-sampleSharedBill")
        if sharedBill {
            files.append(ImportFile(name: "Umsaetze-Mietstudio.csv", data: Data(SharedBill.lines(now: .now).utf8)))
        }
        let paybackGroup = SampleLaunch.current.contains("-samplePaybackGroup")
        if paybackGroup {
            files.append(ImportFile(name: "Umsaetze-Geteilt.csv", data: Data(paybackGroupLines(now: .now).utf8)))
        }
        let fixedCosts = SampleLaunch.current.contains("-sampleFixedCosts")
        if fixedCosts {
            for id in FixedCostSample.categories.values where !chosen.contains(id) { try await ledger.choose(id) }
            files.append(ImportFile(name: "Umsaetze-Vorjahr.csv", data: Data(fixedCostLines(now: .now).utf8)))
        }
        if SampleLaunch.current.contains("-sampleNotCounted") {
            let lines = notCountedLines(now: .now)
            files.append(ImportFile(name: "Umsaetze-Sparen.csv", data: Data(lines.current.utf8)))
            files.append(ImportFile(name: "Umsaetze-Tagesgeld.xml", data: Data(lines.savings.utf8)))
        }
        files = files.map { SampleHome.file($0) }
        if let setup = AccountsSample.setup { files += AccountsSample.files(setup) }
        // The app's own two test files stay in euros: under another home currency they are payments no total counts.
        for name in ["sample-paypal.csv", "sample-camt.xml"] where !tourOnly {
            let parts = name.split(separator: ".")
            if let url = Bundle.main.url(forResource: String(parts[0]), withExtension: String(parts[1])) {
                files.append(ImportFile(name: name, data: try Data(contentsOf: url)))
            }
        }
        try await backend.importMadeUp(files)
        if let oddCategory { try await finishOdd(backend, category: oddCategory) }
        if let name = SampleLaunch.value("-sampleAccountName") {
            try await ledger.renameMadeUpAccounts(to: name)
            try await backend.refresh()
        }
        if let savingsAccount { try await SavingsAccount.finish(backend, name: savingsAccount) }
        if madeUpNames { try await MadeUpContracts.sort(backend) }
        if !SampleLaunch.current.contains("-sampleNoPayback") { try await TourData.linkSamplePayback(in: backend) }
        if paybackGroup { try await sortPaybackGroup(backend) }
        if sharedBill { try await SharedBill.link(backend) }
        if fixedCosts { try await sortFixedCosts(backend) }
        if let setup = AccountsSample.setup { try await AccountsSample.finish(setup, backend) }
        // Confirmation screenshots: give a category made-up primary payments, never changing the real store.
        if let key = SampleLaunch.value("-sampleCategoryPayments"),
           let id = try await backend.categories().id(named: key) ?? (backend.summary.chosen.contains { $0.id == key } ? key : nil) {
            let count = SampleLaunch.value("-sampleCategoryPaymentCount").flatMap(Int.init) ?? 12
            let payments = try await ledger.allStoredPayments().filter { $0.categorySource != .structural }.prefix(max(0, count))
            for payment in payments { try await ledger.setCategory(payment.id, category: id, source: .manual) }
            try await backend.refresh()
        }
        backend.setOwnNames(SampleLaunch.value("-ownNames") != "off")
        backend.setSubtractPaybacks(SampleLaunch.value("-subtractPaybacks") != "off")
        if SampleLaunch.current.contains("-sampleNames") { try await addNames(backend) }
        return (backend, storage)
    }

    /// Exact payment count over the preceding year, made-up bank lines only. Uses the real reader and ledger.
    static func sizedFile(size: Int, now: Date = .now) -> ImportFile {
        let calendar = ReceiptDay.calendar
        var lines = ["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
        let shops = ["NIMBO Supermarkt GmbH", "Wolkora Supermarkt", "Café am Mohnbogen", "Fictional Employer", "Krämerladen Zweigwinkel"]
        for index in 0..<size {
            let day = ReceiptDay.day(calendar.date(byAdding: .day, value: -(index % 365), to: now) ?? now)
            let parts = day.split(separator: "-")
            let date = "\(parts[2]).\(parts[1]).\(parts[0])"
            lines.append(";\(date);\(date);\(shops[index % shops.count]);Lastschrift;Fictional payment \(index);\(10 + index % 80),50;EUR;\(index % 5 == 3 ? "H" : "S");")
        }
        return ImportFile(name: "Umsaetze-Erlensteg.csv", data: Data((lines.joined(separator: "\n") + "\n").utf8))
    }

    private static func longNameLines(now: Date) -> String {
        let calendar = ReceiptDay.calendar
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd.MM.yyyy"
        let start = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let days = [1, 3, 5].map { formatter.string(from: calendar.date(byAdding: .day, value: $0, to: start) ?? start) }
        let name = "Kieselkorb Secondhand-Marktplatz GmbH"
        return """
            IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung
            ;\(days[0]);\(days[0]);\(name);Lastschrift;Bestellung 1001;14,50;EUR;S;
            ;\(days[1]);\(days[1]);\(name);Lastschrift;Bestellung 1002;22,00;EUR;S;
            ;\(days[2]);\(days[2]);\(name);Lastschrift;Bestellung 1003;9,90;EUR;S;

            """
    }

    /// One made-up payment on the 12th, so many months back, in whole euros.
    private static func line(monthsBack: Int, _ name: String, _ euros: Int) -> String {
        line(monthsBack: monthsBack, name, cents: euros * 100)
    }

    /// One made-up payment on the 12th, so many months back, in cents.
    private static func line(monthsBack: Int, _ name: String, cents: Int) -> String {
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: .now)) ?? .now
        let month = calendar.date(byAdding: .month, value: -monthsBack, to: thisMonth) ?? thisMonth
        let day = "12." + ReceiptDay.day(month).split(separator: "-").prefix(2).reversed().joined(separator: ".")
        let amount = String(format: "%d,%02d", abs(cents) / 100, abs(cents) % 100)
        return """
            IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung
            ;\(day);\(day);\(name);\(cents < 0 ? "Lastschrift" : "Gutschrift");Rechnung 3901;\(amount);EUR;\(cents < 0 ? "S" : "H");

            """
    }

    private static func day31Line(now: Date) -> String {
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let last = (0..<12).lazy.compactMap { back -> Date? in
            guard let month = calendar.date(byAdding: .month, value: -back, to: thisMonth),
                  let day = calendar.date(byAdding: .day, value: 30, to: month),
                  calendar.component(.day, from: day) == 31, day <= now else { return nil }
            return day
        }.first ?? now
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd.MM.yyyy"
        let day = formatter.string(from: last)
        return """
            IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung
            ;\(day);\(day);NIMBO Supermarkt GmbH;Kartenzahlung;NIMBO Supermarkt;30,00;EUR;S;

            """
    }

    private static func refundLine(now: Date) -> String {
        let calendar = ReceiptDay.calendar
        let first = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd.MM.yyyy"
        let day = formatter.string(from: first)
        return """
            IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung
            ;\(day);\(day);Fadenweide Mode SE;Gutschrift;Retoure;40,00;EUR;H;

            """
    }

    private static func shopLines(now: Date) -> String {
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd.MM.yyyy"
        func day(monthsBack: Int, _ day: Int) -> String {
            let month = calendar.date(byAdding: .month, value: -monthsBack, to: thisMonth) ?? thisMonth
            return formatter.string(from: calendar.date(byAdding: .day, value: day - 1, to: month) ?? month)
        }
        let old = "Quarzo GmbH & Co KG", new = "Quarzo, UAB"
        let rows = [(day(monthsBack: 4, 13), old, "Bestellung 2201", "18,50", "S"),
                    (day(monthsBack: 3, 9), old, "Bestellung 2202", "24,00", "S"),
                    (day(monthsBack: 2, 16), new, "Bestellung 2203", "12,90", "S"),
                    (day(monthsBack: 1, 12), new, "Verkauf Jacke", "35,00", "H"),
                    (day(monthsBack: 1, 22), new, "Bestellung 2204", "29,40", "S")]
        let lines = rows.map { ";\($0.0);\($0.0);\($0.1);\($0.4 == "H" ? "Gutschrift" : "Lastschrift");\($0.2);\($0.3);EUR;\($0.4);" }
        return (["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
                + lines).joined(separator: "\n") + "\n"
    }

    private static func petShopLines(now: Date) -> String {
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let rows = (1...11).map { index in
            let back = index % 8 + 1, day = index * 3 % 28 + 1
            let amount = "\(index * 5),00"
            let month = calendar.date(byAdding: .month, value: -back, to: thisMonth) ?? thisMonth
            let date = ReceiptDay.day(calendar.date(byAdding: .day, value: day - 1, to: month) ?? month)
            let shown = date.split(separator: "-").reversed().joined(separator: ".")
            return ";\(shown);\(shown);TIERBEDARF PFOTENWEIDE DORNFLETH;Kartenzahlung;Einkauf;\(amount);EUR;S;"
        }
        return (["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
                + rows).joined(separator: "\n") + "\n"
    }

    private static func quickSortLines(now: Date) -> String {
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd.MM.yyyy"
        let today = calendar.component(.day, from: now)
        func day(monthsBack: Int, _ day: Int) -> String {
            let month = calendar.date(byAdding: .month, value: -monthsBack, to: thisMonth) ?? thisMonth
            let shown = monthsBack == 0 ? min(day, today) : day
            return formatter.string(from: calendar.date(byAdding: .day, value: shown - 1, to: month) ?? month)
        }
        let months = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober",
                      "November", "Dezember"]
        func monthName(_ back: Int) -> String {
            let month = calendar.date(byAdding: .month, value: -back, to: thisMonth) ?? thisMonth
            return months[calendar.component(.month, from: month) - 1]
        }
        var rows: [(String, String, String, String, String, String)] = []
        for back in 0..<7 {
            rows.append((day(monthsBack: back, 2), "Trödelstube Birkenrain", "Gutschrift", "Verkauf \(monthName(back))", "100,00", "H"))
            rows.append((day(monthsBack: back, 4), "Jonas Wiesensteg", "Überweisung", "Garage \(monthName(back))", "45,00", "S"))
        }
        rows.append((day(monthsBack: 1, 19), "Trödelstube Birkenrain", "Überweisung", "Kinokarten", "24,00", "S"))
        for (back, amount) in [(1, "18,40"), (2, "22,90"), (4, "15,60")] {
            rows.append((day(monthsBack: back, 11), "Getraenkemarkt Quellbogen", "Kartenzahlung", "Getränke", amount, "S"))
        }
        let lines = rows.map { ";\($0.0);\($0.0);\($0.1);\($0.2);\($0.3);\($0.4);EUR;\($0.5);" }
        return (["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
                + lines).joined(separator: "\n") + "\n"
    }

    private static func notCountedLines(now: Date) -> (current: String, savings: String) {
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let iban = "DE41000000000000000007"                 // a made-up test account
        func day(_ back: Int, _ day: Int) -> String {
            let month = calendar.date(byAdding: .month, value: -back, to: thisMonth) ?? thisMonth
            return ReceiptDay.day(calendar.date(byAdding: .day, value: day - 1, to: month) ?? month)
        }
        var current = ["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
        func add(_ day: String, _ who: String, _ text: String, _ amount: String, _ sign: String) {
            let date = day.split(separator: "-").reversed().joined(separator: ".")
            current.append(";\(date);\(date);\(who);Überweisung;\(text);\(amount);EUR;\(sign);")
        }
        var entries = ""
        for back in 1...7 {
            add(day(back, 16), "Erlensteg Sparkonto", "Sparrate", "200,00", "S")
            if back == 1 { add(day(back, 16), "Erlensteg Sparkonto", "Sparrate Extra", "50,00", "S") }
            if back == 3 { add(day(back, 22), "Erlensteg Sparkonto", "Auszahlung", "650,00", "H") }
            add(day(back, 2), "Tagesgeldkonto", "Umbuchung Rücklage", "400,00", "S")
            entries += """
                <Ntry><Amt Ccy="EUR">400.00</Amt><CdtDbtInd>CRDT</CdtDbtInd><AcctSvcrRef>FICTIONAL-387-\(back)</AcctSvcrRef>
                <BookgDt><Dt>\(day(back, 2))</Dt></BookgDt><NtryDtls><TxDtls><RltdPties><Dbtr><Nm>Girokonto</Nm></Dbtr></RltdPties>
                <RmtInf><Ustrd>Umbuchung Rücklage</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>

                """
        }
        return (current.joined(separator: "\n") + "\n", """
            <?xml version="1.0" encoding="UTF-8"?>
            <Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.02"><BkToCstmrStmt><Stmt>
            <Id>FICTIONAL-387</Id><Acct><Id><IBAN>\(iban)</IBAN></Id><Ccy>EUR</Ccy><Svcr><FinInstnId><Nm>Erlensteg Bank</Nm></FinInstnId></Svcr></Acct>
            \(entries)</Stmt></BkToCstmrStmt></Document>
            """)
    }

    private static func paybackGroupLines(now: Date) -> String {
        lastMonthFile(now: now, [
            (3, PaybackGroupNames.pizzeria, "Kartenzahlung", "Pizza mit Freunden", "48,00", "S"),
            (10, PaybackGroupNames.grill, "Kartenzahlung", "Grillabend", "36,00", "S"),
            (11, "Fiona Dünenried", "Gutschrift", "Grillabend Anteil", "40,00", "H"),
            (18, "Felix Farbwinkel", "Gutschrift", "Essen zurück", "100,00", "H"),
            (6, PaybackGroupNames.vendor, "Gutschrift", PaybackGroupNames.allowance, "100,00", "H"),
            (8, "Werkstatt am Ambossrain", "Lastschrift", "Material", "200,00", "S"),
            (13, PaybackGroupNames.vendor, "Gutschrift", PaybackGroupNames.allowance, "100,00", "H"),
        ])
    }

    private static func lastMonthFile(now: Date, _ rows: [(Int, String, String, String, String, String)]) -> String {
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let lastMonth = calendar.date(byAdding: .month, value: -1, to: thisMonth) ?? thisMonth
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd.MM.yyyy"
        func day(_ number: Int) -> String {
            formatter.string(from: calendar.date(byAdding: .day, value: number - 1, to: lastMonth) ?? lastMonth)
        }
        let lines = rows.map { ";\(day($0.0));\(day($0.0));\($0.1);\($0.2);\($0.3);\($0.4);EUR;\($0.5);" }
        return (["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
                + lines).joined(separator: "\n") + "\n"
    }

    private enum SharedBill {
        static let house = "Mietstudio Tonfenster"
        static let friends = ["Lena Fiedelbogen", "Jonas Wiesensteg", "Mia Finkenbogen"]
        static var share: Double { SampleHome.amount(120) }

        static func lines(now: Date) -> String {
            var rows: [(Int, String, String, String, String, String)] = [
                (20, house, "Kartenzahlung", "Studiomiete", "480,00", "S"),
            ]
            for (index, friend) in friends.enumerated() {
                rows.append((21 + index, friend, "Gutschrift", "Anteil Mietstudio", "120,00", "H"))
            }
            return PhoneSample.lastMonthFile(now: now, rows)
        }

        static func link(_ backend: PhoneBackend) async throws {
            let payments = try await backend.ledger.allStoredPayments()
            guard let expense = payments.first(where: { $0.place == house }) else { return }
            try await backend.ledger.setCategory(expense.id, category: "travel", source: .manual)
            for friend in friends {
                guard let incoming = payments.first(where: { $0.place == friend }) else { continue }
                _ = try await backend.setPayback(from: incoming.id, to: expense.id, amount: share)
            }
            try await backend.refresh()
        }
    }

    private enum PaybackGroupNames {
        static let pizzeria = "Pizzeria del Forno Rivoalto"
        static let grill = "Grillstube Glutwinkel"
        static let allowance = "Erlös Basar"
        static let vendor = "Gebrauchtwaren am Erlenbogen"
    }

    /// The dinners into Eating out and the sales into Selling things, by hand, so the lists to select
    /// from hold them whatever the sorting makes of the made-up names.
    private static func sortPaybackGroup(_ backend: PhoneBackend) async throws {
        for payment in try await backend.ledger.allStoredPayments() {
            let category: String
            if payment.counterparty == PaybackGroupNames.pizzeria || payment.counterparty == PaybackGroupNames.grill {
                category = "eating-out"
            } else if payment.counterparty == PaybackGroupNames.vendor, payment.text.contains(PaybackGroupNames.allowance) {
                category = "selling-things"
            } else {
                continue
            }
            try await backend.ledger.setCategory(payment.id, category: category, source: .manual)
        }
        try await backend.refresh()
    }

    private static func fixedCostLines(now: Date) -> String {
        let calendar = ReceiptDay.calendar
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd.MM.yyyy"
        let monthNames = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober",
                          "November", "Dezember"]
        var lines = ["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
        var seed = 11
        func next(_ range: Int) -> Int { seed = (seed * 1103 + 12345) % 65536; return seed % range }
        func euros(_ cents: Int) -> String { String(format: "%ld,%02ld", cents / 100, cents % 100) }
        func add(_ back: Int, _ day: Int, _ who: String, _ kind: String, _ text: String, _ euros: String, _ sign: String) {
            let month = calendar.date(byAdding: .month, value: -back, to: thisMonth) ?? thisMonth
            guard let date = calendar.date(byAdding: .day, value: day - 1, to: month), date <= now else { return }
            let shown = formatter.string(from: date)
            lines.append(";\(shown);\(shown);\(who);\(kind);\(text);\(euros);EUR;\(sign);")
        }
        for back in 0...13 {
            let month = calendar.date(byAdding: .month, value: -back, to: thisMonth) ?? thisMonth
            let name = monthNames[calendar.component(.month, from: month) - 1]
            // The months before the tour's statement (it starts eight months back): its regular payments go on.
            if back >= 9 {
                add(back, 1, "Flintbogen Maschinenbau GmbH", "Gehalt/Rente", "Gehalt \(name)", "3.000,00", "H")
                add(back, 2, "Hausverwaltung Dahlienwinkel", "Dauerauftrag", "Miete \(name)", "900,00", "S")
                add(back, 3, "Gebrauchtwaren am Erlenbogen", "Gutschrift", "Verkauf \(name)", "100,00", "H")
                add(back, 5, "Stadtwerke Dornfleth", "Lastschrift", "Abschlag Strom \(name)", "45,00", "S")
                add(back, 6, "Farnwelle Mobilfunk GmbH", "Lastschrift", "Mobilfunk \(name)", "30,00", "S")
                add(back, 7, "Verkehrsbetriebe Quarzstadt", "Lastschrift", "Monatskarte \(name)", "50,00", "S")
                add(back, 8, "Nadeltakt Musikabo", "Lastschrift", "Nadeltakt Musikabo Premium", "10,00", "S")
                add(back, 9, "Flimmerhain Videoabo", "Lastschrift", "Flimmerhain Videoabo", "15,00", "S")
                add(back, 18, "Geldautomat Erlensteg Bank", "Auszahlung", "Bargeldauszahlung", "100,00", "S")
                // Groceries at changing amounts (a fixed seed, as the tour's), so they never look like a contract.
                for week in 0..<4 {
                    add(back, 4 + week * 7, "NIMBO Supermarkt GmbH", "Kartenzahlung", "NIMBO Supermarkt", euros(2_000 + next(4_500)), "S")
                    add(back, 6 + week * 7, "Wolkora Supermarkt", "Kartenzahlung", "Wolkora sagt Danke", euros(900 + next(2_500)), "S")
                }
            }
            add(back, 11, "Flimmerhain", "Lastschrift", "Flimmerhain Abo", "8,00", "S")
            add(back, 14, "Flimmerhain", "Lastschrift", "Flimmerhain Abo", "12,00", "S")
            if back >= 4 { add(back, 10, "Fitnessstudio Trittbogen GmbH", "Lastschrift", "Mitgliedsbeitrag \(name)", "30,00", "S") }
            if back == 13 || back == 1 {
                add(back, 15, "Morgensteg Versicherung AG", "Lastschrift", "Haftpflichtversicherung Jahresbeitrag", "498,00", "S")
            }
            if back % 3 == 1 { add(back, 28, "Erlensteg Bank", "Entgelt", "Kontoführung Quartal", "15,00", "S") }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// The contracts' categories (by hand, so the page shows the same tiles whatever the sorting makes of the names).
    private enum FixedCostSample {
        static let categories = ["Flimmerhain": "subscriptions", "Morgensteg Versicherung AG": "insurance",
                                 "Erlensteg Bank": "fees", "Fitnessstudio Trittbogen GmbH": "sports-fitness"]
    }

    private enum MadeUpContracts {
        /// The tour's name → the made-up one and the category the tour's name is sorted into, set by hand (the
        /// sorting knows nothing of the made-up names), so the totals and tiles stay the tour's.
        static let names: [String: (name: String, category: String)] = [
            "Farnwelle Mobilfunk GmbH": ("Farnwelle Mobilfunk GmbH", "internet-phone"),
            "Verkehrsbetriebe Quarzstadt": ("Verkehrsbetriebe Dornfleth", "bus-train"),
            "Nadeltakt Musikabo": ("Nadeltakt Musik", "subscriptions"),
            "Flimmerhain Videoabo": ("Flimmerhain", "subscriptions"),
        ]

        static func rename(_ csv: String) -> String {
            csv.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
                var fields = line.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
                // ;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;…
                guard fields.count > 5, let madeUp = names[fields[3]] else { return String(line) }
                fields[5] = fields[5].replacingOccurrences(of: fields[3], with: madeUp.name)
                fields[3] = madeUp.name
                return fields.joined(separator: ";")
            }.joined(separator: "\n")
        }

        static func sort(_ backend: PhoneBackend) async throws {
            let categories = Dictionary(uniqueKeysWithValues: names.values.map { ($0.name, $0.category) })
            for payment in try await backend.ledger.allStoredPayments() {
                guard let name = payment.counterparty, let category = categories[name] else { continue }
                try await backend.ledger.setCategory(payment.id, category: category, source: .manual)
            }
            try await backend.refresh()
        }
    }

    private enum SavingsAccount {
        static let iban = "DE14000000000000000008"           // a made-up test account
        static let opening = 0                               // cents before the first transfer: it holds only the
                                                             // transfers, so today's total is the other shots'
        static let monthly = 20_000
        static let text = "Umbuchung Sparkonto"
        static let fromName = "Girokonto"                    // the savings side's other party: the tour's account
        static let header = "IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;"
            + "Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"

        static func days(now: Date) -> [String] {
            let calendar = ReceiptDay.calendar
            let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "de_DE")
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateFormat = "dd.MM.yyyy"
            return (0..<9).reversed().compactMap { back in
                calendar.date(byAdding: .month, value: -back, to: thisMonth).map(formatter.string(from:))
            }
        }

        /// The tour's file with a transfer out to the savings account after each 1st's other bookings, and every
        /// balance after it counted on.
        static func withTransfers(_ csv: String, now: Date) -> String {
            let lines = csv.split(separator: "\n").map(String.init)
            // ;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung
            var rows = lines.dropFirst().map { $0.split(separator: ";", omittingEmptySubsequences: false).map(String.init) }
            guard let first = rows.first, rows.allSatisfy({ $0.count == 10 }),
                  let firstAmount = cents(first[6]), let firstBalance = cents(first[9]) else {
                preconditionFailure("-sampleSavingsAccount: the tour's file is no longer in the export layout it expects")
            }
            var balance = firstBalance - (first[8] == "S" ? -firstAmount : firstAmount)
            for day in days(now: now) {
                let index = rows.lastIndex { sortable($0[1]) <= sortable(day) }.map { $0 + 1 } ?? 0
                rows.insert(["", day, day, "Sparkonto", "Dauerauftrag", text, euros(monthly), "EUR", "S", ""], at: index)
            }
            for index in rows.indices {
                guard let amount = cents(rows[index][6]) else { continue }
                balance += rows[index][8] == "S" ? -amount : amount
                rows[index][9] = euros(balance)
            }
            return ([lines[0]] + rows.map { $0.joined(separator: ";") }).joined(separator: "\n") + "\n"
        }

        static func file(now: Date) -> String {
            var balance = opening
            let rows = days(now: now).map { day -> String in
                balance += monthly
                return "\(iban);\(day);\(day);\(fromName);Gutschrift;\(text);\(euros(monthly));EUR;H;\(euros(balance))"
            }
            return ([header] + rows).joined(separator: "\n") + "\n"
        }

        /// Both sides as Own transfers, and the savings account's name.
        static func finish(_ backend: PhoneBackend, name: String) async throws {
            var savings: String?
            for payment in try await backend.ledger.allStoredPayments() where payment.text.contains(text) {
                try await backend.ledger.setCategory(payment.id, category: CategoryCatalog.ownTransfers, source: .manual)
                if payment.counterparty == fromName { savings = payment.account }
            }
            if let savings { try await backend.ledger.renameMadeUpAccounts(to: name, only: savings) }
            try await backend.refresh()
        }

        private static func cents(_ text: String) -> Int? {
            Int(text.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ""))
        }

        private static func euros(_ cents: Int) -> String {
            var whole = String(abs(cents) / 100), groups = ""
            while whole.count > 3 {
                groups = "." + whole.suffix(3) + groups
                whole.removeLast(3)
            }
            return (cents < 0 ? "-" : "") + whole + groups + "," + String(format: "%02d", abs(cents) % 100)
        }

        private static func sortable(_ day: String) -> String {
            day.split(separator: ".").reversed().joined(separator: "-")
        }
    }

    private static func sortFixedCosts(_ backend: PhoneBackend) async throws {
        for payment in try await backend.ledger.allStoredPayments() {
            guard let name = payment.counterparty, let category = FixedCostSample.categories[name] else { continue }
            try await backend.ledger.setCategory(payment.id, category: category, source: .manual)
        }
        try await backend.refresh()
    }

    private static let paypalBankLine = """
        IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung
        ;03.02.2025;03.02.2025;PayPal Europe S.a.r.l. et Cie S.C.A;Lastschrift;Ihr Einkauf bei Märchenladen;20,00;EUR;S;

        """

    static func addReceipts(_ phone: PhoneBackend, now: Date = .now) async throws {
        let calendar = ReceiptDay.calendar
        let today = ReceiptDay.day(now)
        func day(_ offset: Int, from start: String = today) -> String {
            let date = calendar.date(byAdding: .day, value: offset, to: ReceiptDay.date(start) ?? now) ?? now
            return min(ReceiptDay.day(date), today)
        }
        let payments = try await phone.ledger.allStoredPayments()
        let month = String(today.prefix(7))
        func draft(_ shop: String, _ date: String, _ total: Double, _ method: ReceiptMethod, _ category: String?,
                   currency: String = SampleHome.written.code, rows: [String]) -> ReceiptDraft {
            ReceiptDraft(date: date, shop: shop, total: total, currency: currency, method: method, category: category,
                         categorySource: category == nil ? .none : .starter, rows: rows.map { SampleHome.text($0) }, from: "text")
        }
        _ = try await phone.saveReceipt(draft(ReceiptSample.shop, day(-1), SampleHome.amount(27.65), .card, "groceries",
                                              rows: ReceiptSample.textRows))
        if let withdrawal = payments.last(where: { $0.counterparty?.contains("Geldautomat") == true }) {
            _ = try await phone.saveReceipt(draft("Café am Mohnbogen", day(2, from: withdrawal.bookingDate),
                                                  SampleHome.amount(8.40), .cash, "eating-out",
                                                  rows: ["CAFÉ AM MOHNBOGEN", "Cappuccino 3,40", "Croissant 2,20",
                                                         "Apfelschorle 2,80", "8,40"]))
        }
        if let nimbo = payments.first(where: { $0.bookingDate.hasPrefix(month) && $0.counterparty == "NIMBO Supermarkt GmbH" }) {
            let total = -nimbo.amountValue
            let amount = ReceiptAmount.field(total, currency: SampleHome.written, language: .german)
            _ = try await phone.saveReceipt(draft("NIMBO", nimbo.bookingDate, total, .card, "groceries",
                                                  rows: ["NIMBO Supermarkt GmbH", "Erlenknick 1", "SUMME EUR \(amount)",
                                                         "Geg. Mastercard EUR \(amount)"]))
        }
        // Always one in another currency.
        let (code, sign) = SampleHome.written.code == "GBP" ? ("USD", "$") : ("GBP", "£")
        _ = try await phone.saveReceipt(draft("Wrenstile Books", day(-3), 12.40, .card, nil, currency: code,
                                              rows: ["FICTIONAL BOOKSHOP", "1 Example Lane, Quarzstadt", "TOTAL \(sign)12.40",
                                                     "CARD PAYMENT"]))
    }

    static func addShopReceipt(_ phone: PhoneBackend, now: Date = .now) async throws {
        let calendar = ReceiptDay.calendar
        let start = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let date = min(ReceiptDay.day(calendar.date(byAdding: .day, value: 1, to: start) ?? start), ReceiptDay.day(now))
        _ = try await phone.saveReceipt(ReceiptDraft(
            date: date, shop: "Wolkora Supermarkt", total: SampleHome.amount(7.50), currency: SampleHome.written.code,
            method: .cash, category: "groceries", categorySource: .starter,
            rows: ["WOLKORA", "Brot 2,50", "Milch 1,00", "Äpfel 4,00", "SUMME 7,50"].map { SampleHome.text($0) }, from: "text"))
    }

    static func addCash(_ phone: PhoneBackend, now: Date = .now) async throws {
        let calendar = ReceiptDay.calendar
        let today = ReceiptDay.day(now)
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        func day(_ number: Int, monthsBack: Int = 0) -> String {
            let month = calendar.date(byAdding: .month, value: -monthsBack, to: thisMonth) ?? thisMonth
            let date = calendar.date(byAdding: .day, value: number - 1, to: month) ?? month
            return min(ReceiptDay.day(date), today)
        }
        @discardableResult
        func add(_ direction: ReceiptDirection, _ euros: Double, _ date: String, _ what: String, _ category: String? = nil,
                 paidFrom: String? = nil) async throws -> LedgerReceipt {
            try await phone.addCashEntry(CashEntryDraft(direction: direction, amount: SampleHome.amount(euros), date: date,
                                                        what: what, category: category, paidFrom: paidFrom,
                                                        currency: SampleHome.written.code))
        }
        let gift = try await add(.in, 50, day(3), "Basar", "selling-things")
        try await add(.out, 12, day(6), "Flohmarkt", "clothes", paidFrom: gift.id)
        try await add(.out, 6.50, day(20), "Eis mit Freunden", "eating-out")
        try await add(.in, 80, day(10, monthsBack: 1), "Fahrrad verkauft")
        try await add(.out, 11, day(12, monthsBack: 1), "Kino", "other")
    }

    static func addQuestionPayments(_ phone: PhoneBackend) async throws {
        let csv = """
            IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung
            ;26.10.2025;26.10.2025;MUSTERMARKT LINDE;Kartenzahlung;Girocard 4711;27,65;EUR;S;
            ;27.10.2025;27.10.2025;MUSTERMARKT LINDE;Kartenzahlung;Girocard 4712;27,65;EUR;S;
            ;27.10.2025;27.10.2025;MUSTERMARKT LINDE;Kartenzahlung;Girocard 4713;47,65;EUR;S;

            """
        try await phone.importMadeUp([SampleHome.file(ImportFile(name: "Umsaetze-Fragen.csv", data: Data(csv.utf8)))])
    }

    /// `-sampleImportQuestion`: two made-up card receipts wait for their bank payments, then a made-up bank file brings
    /// two payments of each one's amount, so after that import both are asked ("Is this the same payment?"), one after
    /// the other: Later on the first shows the second.
    /// Two fictional files with distinct purchases on the same day and for the same amount.
    static func importCheckOriginal(includeCounterparty: Bool = true) -> ImportFile {
        importCheckFile(name: "Umsaetze-Cafe.csv", shop: "Wolkencafé", includeCounterparty: includeCounterparty)
    }
    static var importCheckFile: ImportFile { importCheckFile(name: "Umsaetze-Buecher.csv", shop: "Mondbuchhandlung") }

    private static func importCheckFile(name: String, shop: String, includeCounterparty: Bool = true) -> ImportFile {
        let csv = """
        IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung
        ;07.02.2025;07.02.2025;\(includeCounterparty ? shop : "");Kartenzahlung;Kartenzahlung bei \(shop);20,00;EUR;S;
        """
        return SampleHome.file(ImportFile(name: name, data: Data(csv.utf8)))
    }

    static func addImportQuestions(_ phone: PhoneBackend, now: Date = .now) async throws {
        let calendar = ReceiptDay.calendar
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: now) ?? now }
        func bank(_ date: Date) -> String {
            let parts = ReceiptDay.day(date).split(separator: "-")
            return "\(parts[2]).\(parts[1]).\(parts[0])"
        }
        let receipts: [(shop: String, day: Int, total: Double, category: String)] = [
            ("Mustermarkt Linde", -3, 30.00, "groceries"), ("Pizzeria del Forno Rivoalto", -2, 20.00, "eating-out"),
        ]
        var rows = ["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
        for (index, receipt) in receipts.enumerated() {
            let amount = ReceiptAmount.field(receipt.total, currency: .euro, language: .german)
            _ = try await phone.saveReceipt(ReceiptDraft(
                date: ReceiptDay.day(day(receipt.day)), shop: receipt.shop, total: SampleHome.amount(receipt.total),
                currency: SampleHome.written.code, method: .card, category: receipt.category, categorySource: .starter,
                rows: [receipt.shop.uppercased(), "SUMME EUR \(amount)", "Geg. girocard EUR \(amount)"].map { SampleHome.text($0) },
                from: "text"))
            for (offset, card) in [(receipt.day, 4720 + 2 * index), (receipt.day + 1, 4721 + 2 * index)] {
                let date = bank(day(min(offset, 0)))
                rows.append(";\(date);\(date);\(receipt.shop.uppercased());Kartenzahlung;Girocard \(card);\(amount);EUR;S;")
            }
        }
        let csv = rows.joined(separator: "\n") + "\n"
        try await phone.importMadeUp([SampleHome.file(ImportFile(name: "Umsaetze-Belege.csv", data: Data(csv.utf8)))])
    }

    /// A made-up unknown bank's CSV (the engine's fixture), for the layout confirmation sheet (`-sampleLayout`).
    static func unknownBankFile() -> ImportFile? {
        guard let url = Bundle.main.url(forResource: "sample-unknown-bank", withExtension: "csv"),
              let data = try? Data(contentsOf: url) else { return nil }
        return SampleHome.file(ImportFile(name: "Erlensteg-Bank-Umsaetze.csv", data: data), keepsCents: true)
    }
}
#endif
