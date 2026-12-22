import Foundation
import SQLite3
import SwiftData
import Testing
@testable import Aresium

/// The made-up person whose data the euro golden and the restore tests read: `Fixtures/ledger-v10.store` and
/// `Fixtures/ledger-export12.json` hold the same payments. Both were written once, by the app whose newest store
/// version is 10 and whose export schema is 12; `write` refuses in any other.
@MainActor
enum EuroPathStore {
    static let today = "2025-10-30"
    static let bankIban = "DE79000000000000000002"
    static let secondIban = "DE09000000000000000001"
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appending(path: "Fixtures", directoryHint: .isDirectory)
    static let storeFile = folder.appending(path: "ledger-v10.store")
    static let exportFile = folder.appending(path: "ledger-export12.json")

    enum Problem: Error { case otherSchema, sqlite(String) }

    // MARK: writing the two files

    static func write() async throws {
        guard LedgerSchemaCurrent.versionIdentifier == Schema.Version(10, 0, 0), LedgerExport.currentSchema == 12
        else { throw Problem.otherSchema }
        let storage = PhoneTest.storage()
        let phone = try await AppLanguage.$scoped.withValue(.english) { try await fill(storage) }
        try fixTimes(in: phone.ledger.modelContainer)
        // A ledger of its own reads the times just saved; the first one still holds the old ones.
        let ledger = PhoneLedger(modelContainer: phone.ledger.modelContainer)
        let export = try await ledger.export(on: #require(ReceiptDay.date(today))).encoded()
        try export.write(to: exportFile)
        try copyAsOneFile(storage.storeURL, to: storeFile)
    }

    /// The import and entry times are the clock's; fixed ones keep their order.
    private static func fixTimes(in container: ModelContainer) throws {
        let context = ModelContext(container)
        let start = Date(timeIntervalSince1970: 1_761_800_000)
        for (index, item) in try context.fetch(FetchDescriptor<StoredImport>(sortBy: [SortDescriptor(\.importedAt)])).enumerated() {
            item.importedAt = start.addingTimeInterval(Double(index) * 60)
        }
        for (index, item) in try context.fetch(FetchDescriptor<StoredReceipt>(sortBy: [SortDescriptor(\.created)])).enumerated() {
            item.created = start.addingTimeInterval(3_600 + Double(index) * 60)
        }
        for item in try context.fetch(FetchDescriptor<StoredLayout>()) { item.savedAt = start }
        for item in try context.fetch(FetchDescriptor<StoredShopName>()) { item.saved = start }
        try context.save()
    }

    /// One file without a write-ahead log beside it.
    private static func copyAsOneFile(_ source: URL, to target: URL) throws {
        let files = FileManager.default
        let copy = source.deletingLastPathComponent().appending(path: "one-file.store")
        for ending in ["", "-wal", "-shm"] where files.fileExists(atPath: source.path + ending) {
            try files.copyItem(atPath: source.path + ending, toPath: copy.path + ending)
        }
        var database: OpaquePointer?
        guard sqlite3_open(copy.path, &database) == SQLITE_OK else { throw Problem.sqlite("open") }
        for step in ["PRAGMA wal_checkpoint(TRUNCATE)", "PRAGMA journal_mode=DELETE", "VACUUM"] {
            guard sqlite3_exec(database, step, nil, nil, nil) == SQLITE_OK else {
                sqlite3_close(database)
                throw Problem.sqlite(step)
            }
        }
        guard sqlite3_close(database) == SQLITE_OK else { throw Problem.sqlite("close") }
        if files.fileExists(atPath: target.path) { try files.removeItem(at: target) }
        try files.copyItem(at: copy, to: target)
    }

    // MARK: the made-up person

    static func fill(_ storage: PhoneStorage) async throws -> PhoneBackend {
        let phone = try await PhoneTest.backend(storage: storage, chosen: [
            "groceries", "drugstore", "eating-out", "coffee-snacks", "rent", "utilities", "internet-phone", "bus-train",
            "subscriptions", "insurance", "cash", "salary", "selling-things", "clothes", "other"])
        phone.today = { today }
        let ledger = phone.ledger
        let pottery = try await phone.addCustom(named: "Pottery", side: .spend)

        // Imports: June to September; an extra file sharing one payment with it (deleted below); May (left out); then,
        // after the corrections, an overlapping one, the second bank, PayPal and a bank only a confirmed layout reads.
        try await take(phone, [bank("Umsaetze-Juni-September.csv", summer)])
        try await take(phone, [bank("Umsaetze-Nachtrag.csv", extra)])
        try await take(phone, [bank("Umsaetze-Mai.csv", may)])
        try await sortByHand(phone, pottery: pottery)
        try await take(phone, [bank("Umsaetze-September-Oktober.csv", autumn)])
        try await take(phone, [camt(1), camt(2)])
        try await take(phone, [paypal])
        let first = try await phone.importFiles([fourth])
        try await phone.saveLayout(try #require(first.first?.readings.first?.layout))
        // It names no currency.
        let confirmed = try await phone.importConfirmed([fourth])
        #expect(confirmed.first?.added == 3)

        let imports = try await ledger.importRecords()
        let leftOut = try #require(imports.first { $0.fileName == "Umsaetze-Mai.csv" })
        try await phone.setImportLeftOut(leftOut.id, to: true)
        let deleted = try #require(imports.first { $0.fileName == "Umsaetze-Nachtrag.csv" })
        try await phone.deleteImport(deleted.id, plan: try await phone.deletionPlan(deleted.id))

        try await linkPaybacks(phone)
        try await addReceipts(phone)
        #expect(try await phone.setTypedBalance(TypedBalance(day: "2025-10-20", cents: 12_345), accountID: "paypal",
                                                matching: await ledger.batchObserver().token))
        try await takeOutFixedCost(phone)
        try await phone.refresh()
        return phone
    }

    private static func take(_ phone: PhoneBackend, _ files: [ImportFile]) async throws {
        for result in try await phone.importFiles(files) {
            #expect(!result.failed && result.layoutGuess == nil && result.added > 0, "\(result.name): \(result)")
        }
    }

    private static func find(_ phone: PhoneBackend, _ place: String, _ month: String) async throws -> LedgerPayment {
        let payments = try await phone.ledger.allStoredPayments()
        return try #require(payments.first { ($0.counterparty ?? "").contains(place) && $0.bookingDate.hasPrefix(month) },
                            "\(place) \(month)")
    }

    /// Manual with what its shop learns, single (the question about the shop stays unanswered), an extra category, an own
    /// name, a shop's name.
    private static func sortByHand(_ phone: PhoneBackend, pottery: String) async throws {
        let studio = try await find(phone, "Keramikatelier Lehmwinkel", "2025-06")
        let learned = try await phone.switchCategory(id: studio.id, to: "Pottery")
        try await learned.followUp?.apply(.all)
        let book = try await find(phone, "Tintenwinkel Schreibwaren", "2025-07")
        try await phone.ledger.setCategory(book.id, category: "other", source: .single)
        let dinner = try await find(phone, "Bistro am Lindenknick", "2025-08")
        if dinner.category == nil { _ = try await phone.switchCategory(id: dinner.id, to: "Eating out") }
        _ = try await phone.saveTags(id: dinner.id, categories: ["Pottery"], dropCurrent: false)
        _ = try await phone.rename(id: dinner.id, name: "Geburtstag im Bistro", scope: .payment)
        let bakery = try await find(phone, "Baeckerei Mohnbogen", "2025-06")
        _ = try await phone.rename(id: bakery.id, name: "Mohnbogen", scope: .shop)
    }

    private static func linkPaybacks(_ phone: PhoneBackend) async throws {
        let trip = try await find(phone, "Atelier Glasfarn", "2025-09")
        let half = try await find(phone, "Timo Bruchweide", "2025-10")
        _ = try await phone.setPayback(from: half.id, to: trip.id, amount: 64)
        let shoes = try await find(phone, "Fadenweide Mode", "2025-08")
        let back = try await find(phone, "Fadenweide Mode", "2025-10")
        _ = try await phone.setPayback(from: back.id, to: shoes.id, amount: 19.5)
    }

    private static func receipt(_ date: String, _ shop: String, _ total: Double, currency: String = "EUR",
                                euros: Double? = nil, method: ReceiptMethod, category: String?,
                                asRead: String? = nil) -> ReceiptDraft {
        ReceiptDraft(date: date, time: "12:15", shop: shop, total: total, currency: currency, euroAmount: euros,
                     method: method, category: category, categorySource: category == nil ? .none : .manual,
                     rows: ["Fictional row 1,00"], from: "text", shopAsRead: asRead)
    }

    private static func addReceipts(_ phone: PhoneBackend) async throws {
        let joined = try await phone.saveReceipt(receipt("2025-10-13", "Drogerie Lindenhain", 18.35, method: .card,
                                                         category: "drugstore", asRead: "DROGERIE LINDENH."))
        guard case .joined = joined else { Issue.record("not joined: \(joined)"); return }
        let waiting = try await phone.saveReceipt(receipt("2025-10-29", "Wolkora Supermarkt", 31.07, method: .card,
                                                          category: "groceries"))
        guard case .waiting = waiting else { Issue.record("not waiting: \(waiting)"); return }
        let asked = try await phone.saveReceipt(receipt("2025-10-20", "Bistro am Lindenknick", 40, method: .card,
                                                        category: "eating-out"))
        guard case let .question(question) = asked else { Issue.record("not asked: \(asked)"); return }
        #expect(try await phone.answer(question, with: nil) == .declined)
        let francs = try await phone.saveReceipt(receipt("2025-10-19", "Kiosk am Spindelrain", 12.5, currency: "CHF",
                                                         euros: 13.35, method: .cash, category: "coffee-snacks"))
        #expect(francs == .cash)
        let withdrawal = try await find(phone, "Geldautomat", "2025-10")
        try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 22.4, date: "2025-10-21",
                                                    what: "Flohmarkt am Lehmwinkel", category: "other",
                                                    paidFrom: withdrawal.id))
        try await phone.addCashEntry(CashEntryDraft(direction: .in, amount: 45, date: "2025-10-22",
                                                    what: "Verkauf Fahrradkorb", category: "selling-things"))
        try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 7.8, date: "2025-09-20",
                                                    what: "Eisdiele", category: "coffee-snacks"))
    }

    private static func takeOutFixedCost(_ phone: PhoneBackend) async throws {
        let store = DashboardStore(phone: phone)
        await store.reload()
        #expect(store.error == nil)
        let entry = try #require(store.fixedCosts(side: .expenses)?.running.first { $0.name.contains("Farnwelle") })
        _ = try await store.setNotFixed(entry, true)
    }

    // MARK: its files

    /// Day (`MM-dd`), other party, text, cents, then the other party's IBAN and the currency where they matter.
    struct Row {
        let day: String, who: String, text: String, amount: String, cents: Int, iban: String, currency: String
        init(_ day: String, _ who: String, _ text: String, _ cents: Int, iban: String = "", currency: String = "EUR",
             amount: String? = nil) {
            (self.day, self.who, self.text, self.cents, self.iban, self.currency) = (day, who, text, cents, iban, currency)
            self.amount = amount ?? String(format: "%d,%02d", abs(cents) / 100, abs(cents) % 100)
        }
    }

    private static func monthly(_ months: ClosedRange<Int>) -> [Row] {
        months.flatMap { month -> [Row] in
            func day(_ day: Int) -> String { String(format: "%02d-%02d", month, day) }
            let drift = (month * 37) % 11
            return [
                Row(day(1), "Flintbogen Maschinenbau GmbH", "Gehalt", 265_000),
                Row(day(2), "Hausverwaltung Dahlienwinkel", "Miete", -78_000),
                Row(day(4), "NIMBO Supermarkt GmbH", "NIMBO Supermarkt", -(4_310 + drift * 137)),
                Row(day(5), "Stadtwerke Dornfleth", "Abschlag Strom", -4_500),
                Row(day(6), "Farnwelle Mobilfunk GmbH", "Mobilfunk", -1_999),
                Row(day(8), "Nadeltakt Musikabo", "Nadeltakt Musikabo Premium", -1_099),
                Row(day(9), "Baeckerei Mohnbogen", "Brot", -(385 + drift * 15)),
                Row(day(11), "Tintenwinkel Schreibwaren", "Einkauf", -(950 + drift * 55)),
                Row(day(12), "Keramikatelier Lehmwinkel", "Eintritt", -(1_250 + drift * 25)),
                Row(day(13), "Bistro am Lindenknick", "Bistro am Lindenknick", -(2_640 + drift * 91)),
                Row(day(16), "Wolkora Supermarkt", "Wolkora sagt Danke", -(2_275 + drift * 83)),
                Row(day(18), "Geldautomat Erlensteg Bank", "Bargeldauszahlung", -10_000)
            ]
        }
    }

    private static let summer = (monthly(6...9) + [
        Row("06-20", "Zweites Konto", "Umbuchung", -20_000, iban: secondIban),
        Row("08-14", "Fadenweide Mode SE", "Bestellung", -7_990),
        Row("08-21", "Museum am Spindelrain AG", "Eintritt", -8_050, currency: "CHF"),
        Row("09-15", "Fictional Diner", "Card payment", -2_500, currency: "USD"),
        Row("09-26", "Atelier Glasfarn", "Material", -12_800)
    ]).sorted { $0.day < $1.day }

    private static let extra = [
        Row("07-20", "Gebrauchtwaren am Erlenbogen", "Verkauf Regal", 6_000),
        Row("07-22", "Kartenkasse Klangfarn", "Zwei Karten", -5_400),
        summer.first { $0.day == "07-18" }!
    ].sorted { $0.day < $1.day }

    private static let may = [
        Row("05-02", "Hausverwaltung Dahlienwinkel", "Miete", -78_000),
        Row("05-13", "NIMBO Supermarkt GmbH", "NIMBO Supermarkt", -5_120)
    ]

    /// Starts within September again: those payments are in the store already.
    private static let autumn = (summer.filter { $0.day >= "09-12" } + monthly(10...10) + [
        Row("10-03", "Timo Bruchweide", "Anteil Atelier", 6_400),
        Row("10-14", "Drogerie Lindenhain", "Drogerie Lindenhain Dornfleth", -1_835),
        Row("10-15", "Zweites Konto", "Umbuchung", -15_000, iban: secondIban),
        Row("10-17", "Fadenweide Mode SE", "Erstattung", 1_950),
        Row("10-21", "Bistro am Lindenknick", "Bistro am Lindenknick", -4_400),
        Row("10-16", "Kantine am Kellenrain", "Mittagessen", -4_000, currency: "CHF"),
        Row("10-19", "Fictional Souk Bahrain", "Card payment", -1_234, currency: "BHD", amount: "12,345")
    ]).sorted { $0.day < $1.day }

    private static let balances: [String: Int] = {
        var balance = 150_000
        var known = Set<String>()
        var after: [String: Int] = [:]
        for row in (may + summer + autumn).sorted(by: { $0.day < $1.day }) where row.currency == "EUR" {
            guard known.insert(key(row)).inserted else { continue }
            balance += row.cents
            after[key(row)] = balance
        }
        return after
    }()

    private static func key(_ row: Row) -> String { "\(row.day) \(row.who) \(row.cents)" }

    private static func bank(_ name: String, _ rows: [Row]) -> ImportFile {
        var lines = ["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;IBAN Zahlungsbeteiligter;"
                     + "Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
        for row in rows {
            let day = row.day.split(separator: "-").reversed().joined(separator: ".") + ".2025"
            let balance = balances[key(row)].map { String(format: "%@%d,%02d", $0 < 0 ? "-" : "", abs($0) / 100, abs($0) % 100) }
            lines.append([bankIban, day, day, row.who, row.iban, "Kartenzahlung", row.text, row.amount, row.currency,
                          row.cents < 0 ? "S" : "H", row.currency == "EUR" ? balance ?? "" : ""].joined(separator: ";"))
        }
        return ImportFile(name: name, data: Data((lines.joined(separator: "\n") + "\n").utf8))
    }

    /// The second bank: June to September adds up; October's closing balance does not (the statement break).
    private static func camt(_ number: Int) -> ImportFile {
        let rows = number == 1
            ? [("06-20", "Zweites Konto", 20_000, bankIban), ("07-07", "Depotbank Weidensteg", -5_000, ""),
               ("08-07", "Morgensteg Versicherung AG", -2_345, ""), ("09-30", "Erlensteg Bank", 17, "")]
            : [("10-07", "Morgensteg Versicherung AG", -2_345, ""), ("10-15", "Zweites Konto", 15_000, bankIban)]
        let (from, to) = number == 1 ? ("2025-06-01", "2025-09-30") : ("2025-10-01", "2025-10-28")
        let opening = number == 1 ? 50_000 : 62_672
        let closing = rows.reduce(opening) { $0 + $1.2 } - (number == 1 ? 0 : 1_000)
        func amount(_ cents: Int) -> String { String(format: "%d.%02d", abs(cents) / 100, abs(cents) % 100) }
        func balance(_ code: String, _ cents: Int) -> String {
            "<Bal><Tp><CdOrPrtry><Cd>\(code)</Cd></CdOrPrtry></Tp><Amt Ccy=\"EUR\">\(amount(cents))</Amt><CdtDbtInd>CRDT</CdtDbtInd></Bal>"
        }
        let entries = rows.enumerated().map { index, row in
            let (day, who, cents, iban) = row
            let party = cents < 0 ? "Cdtr" : "Dbtr"
            let account = iban.isEmpty ? "" : "<\(party)Acct><Id><IBAN>\(iban)</IBAN></Id></\(party)Acct>"
            return """
                <Ntry><Amt Ccy="EUR">\(amount(cents))</Amt><CdtDbtInd>\(cents < 0 ? "DBIT" : "CRDT")</CdtDbtInd>
                <BookgDt><Dt>2025-\(day)</Dt></BookgDt><AcctSvcrRef>FICTIONAL-SECOND-\(number)-\(index)</AcctSvcrRef>
                <NtryDtls><TxDtls><RltdPties><\(party)><Nm>\(who)</Nm></\(party)>\(account)</RltdPties>
                <RmtInf><Ustrd>\(iban.isEmpty ? "Fictional booking" : "Umbuchung")</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>
                """
        }.joined(separator: "\n")
        return ImportFile(name: "Kontoauszug-\(number).xml", data: Data("""
            <?xml version="1.0" encoding="UTF-8"?>
            <Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.02"><BkToCstmrStmt><Stmt><Id>FICTIONAL-\(number)</Id>
            <Acct><Id><IBAN>\(secondIban)</IBAN></Id><Ccy>EUR</Ccy><Svcr><FinInstnId><Nm>Erlensteg Bank</Nm></FinInstnId></Svcr></Acct>
            <FrToDt><FrDtTm>\(from)T00:00:00</FrDtTm><ToDtTm>\(to)T23:59:59</ToDtTm></FrToDt>
            \(balance("OPBD", opening))\(balance("CLBD", closing))
            \(entries)</Stmt></BkToCstmrStmt></Document>
            """.utf8))
    }

    /// One purchase in dollars with its conversion to euros, one without.
    private static let paypal = ImportFile(name: "PayPal-Aktivitaeten.csv", data: Data("""
        Datum,Name,Typ,Status,Währung,Brutto,Netto,Transaktionscode,Zugehöriger Transaktionscode,Auswirkung auf Guthaben
        03.10.2025,Fictional US Shop,Website-Zahlung,Abgeschlossen,USD,"-10,00","-10,00",FICT-USD,,Soll
        03.10.2025,,Allgemeine Währungsumrechnung,Abgeschlossen,USD,"10,00","10,00",FICT-CONV-1,FICT-USD,Haben
        03.10.2025,,Allgemeine Währungsumrechnung,Abgeschlossen,EUR,"-9,20","-9,20",FICT-CONV-2,FICT-USD,Soll
        09.10.2025,Fictional Map Shop,Website-Zahlung,Abgeschlossen,USD,"-17,25","-17,25",FICT-USD-2,,Soll
        12.09.2025,Wrenstile Books,Website-Zahlung,Abgeschlossen,EUR,"-14,90","-14,90",FICT-BOOK,,Soll

        """.utf8))

    /// A bank no reader knows: read with the layout the person confirmed.
    private static let fourth = ImportFile(name: "Fiktivbank-Oktober.csv", data: Data("""
        "Fiktivbank eG";"Kontoumsätze"
        "Konto";"DE95 0000 0000 0000 0000 05"
        "Zeitraum";"01.10.2025 - 07.10.2025"

        "Buchungsdatum";"Valuta";"Gegenseite";"Buchungsinformation";"Lastschrift";"Gutschrift";"Kontostand"
        "07.10.2025";"07.10.2025";"Fiktiv Markt";"Einkauf Lebensmittel";"12,34";"";"182,66"
        "05.10.2025";"05.10.2025";"Märchenbäckerei";"Brötchen und Kuchen";"5,00";"";"195,00"
        "02.10.2025";"02.10.2025";"Fiktiv Werke GmbH";"Erstattung";"";"200,00";"200,00"

        """.utf8))
}
