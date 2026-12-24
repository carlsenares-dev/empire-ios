import Foundation
import Testing
@testable import Aresium

// What the import tests written from outside share: made-up bookings, the files banks would write for them, and a desk that
// answers windows as a person does. What a test expects is always worked out from the bookings, never read from the app.

/// One made-up booking.
nonisolated struct OutsideBooking: Hashable, Sendable {
    let day: String
    let cents: Int
    var shop = "Quarz Kiosk"
    var text = "Purchase"
    /// Nil: its file doesn't say.
    var code: String? = "GBP"

    init(_ day: String, _ cents: Int, _ shop: String = "Quarz Kiosk", _ text: String = "Purchase", _ code: String? = "GBP") {
        (self.day, self.cents, self.shop, self.text, self.code) = (day, cents, shop, text, code)
    }

    /// `-1234.50`
    var amount: String { (cents < 0 ? "-" : "") + unsigned }
    var unsigned: String { "\(abs(cents) / 100)." + String(format: "%02d", abs(cents) % 100) }
    /// `04.03.2026`
    var germanDay: String { day.split(separator: "-").reversed().joined(separator: ".") }

    /// The booking as a line to compare; `open`: the currency answered for a booking that names none.
    func line(open: String = "GBP") -> String { Self.line(day, Decimal(cents) / 100, code ?? open) }
    static func line(_ day: String, _ amount: Decimal, _ currency: String) -> String { "\(day) \(amount) \(currency)" }
}

nonisolated enum OutsideFiles {
    static let iban = "DE79000000000000000002"

    /// A table the store knows by its saved layout. `hasCurrency`: with a column for it.
    static func layout(hasCurrency: Bool = true, hasNumber: Bool = false) -> CsvLayout {
        let header = (hasNumber ? ["Account"] : []) + ["Date", "Name", "Text", "Amount"] + (hasCurrency ? ["Currency"] : [])
        let first = hasNumber ? 1 : 0
        return CsvLayout(separator: ";", header: header, dateFormat: "YYYY-MM-DD", numberFormat: "en",
                         columns: .init(date: first, amount: first + 3, counterparty: [first + 1], text: [first + 2],
                                        accountIban: hasNumber ? 0 : nil, currency: hasCurrency ? first + 4 : nil))
    }

    static func quoted(_ cell: String) -> String { "\"" + cell.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }

    static func cells(_ bookings: [OutsideBooking], hasCurrency: Bool) -> [[String]] {
        bookings.map { [$0.day, $0.shop, $0.text, $0.amount] + (hasCurrency ? [$0.code ?? ""] : []) }
    }

    static func data(_ rows: [[String]], separator: String = ";") -> Data {
        Data((rows.map { $0.map(quoted).joined(separator: separator) }.joined(separator: "\n") + "\n").utf8)
    }

    /// The file for `layout(hasCurrency:hasNumber:)`.
    static func table(_ bookings: [OutsideBooking], hasCurrency: Bool = true, number: String? = nil, name: String = "table.csv") -> ImportFile {
        let rows = cells(bookings, hasCurrency: hasCurrency).map { (number.map { [$0] } ?? []) + $0 }
        return ImportFile(name: name, data: data([layout(hasCurrency: hasCurrency, hasNumber: number != nil).header] + rows))
    }

    /// The same bookings under headings no store knows yet.
    static func unknownRows(_ bookings: [OutsideBooking], hasCurrency: Bool) -> [[String]] {
        [["Date", "Name", "Description", "Amount"] + (hasCurrency ? ["Currency"] : [])] + cells(bookings, hasCurrency: hasCurrency)
    }
    static func unknown(_ bookings: [OutsideBooking], hasCurrency: Bool = true, name: String = "unknown.csv") -> ImportFile {
        ImportFile(name: name, data: data(unknownRows(bookings, hasCurrency: hasCurrency), separator: ","))
    }
    @MainActor static func excel(_ bookings: [OutsideBooking], hasCurrency: Bool = true, name: String = "unknown.xlsx") -> ImportFile {
        .workbook([unknownRows(bookings, hasCurrency: hasCurrency)], name: name)
    }

    /// A bank the engine recognises, with or without the account's number.
    static func bank(_ bookings: [OutsideBooking], number: String = "", name: String = "bank.csv") -> ImportFile {
        let header = "IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"
        let rows = bookings.map { booking in
            [number, booking.germanDay, booking.germanDay, booking.shop, "Karte", booking.text,
             booking.unsigned.replacingOccurrences(of: ".", with: ","), booking.code ?? "", booking.cents < 0 ? "S" : "H", ""].joined(separator: ";")
        }
        return ImportFile(name: name, data: Data((([header] + rows).joined(separator: "\n") + "\n").utf8))
    }

    static func camt(_ bookings: [OutsideBooking], number: String = iban, name: String = "statement.xml") -> ImportFile {
        let entries = bookings.enumerated().map { index, booking in
            let party = booking.cents < 0 ? "Cdtr" : "Dbtr"
            return """
            <Ntry><Amt\(booking.code.map { " Ccy=\"\($0)\"" } ?? "")>\(booking.unsigned)</Amt>
            <CdtDbtInd>\(booking.cents < 0 ? "DBIT" : "CRDT")</CdtDbtInd><Sts><Cd>BOOK</Cd></Sts>
            <BookgDt><Dt>\(booking.day)</Dt></BookgDt><ValDt><Dt>\(booking.day)</Dt></ValDt>
            <NtryDtls><TxDtls><RltdPties><\(party)><Nm>\(booking.shop)</Nm></\(party)></RltdPties>
            <RmtInf><Ustrd>\(booking.text)</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>
            """
        }.joined()
        return ImportFile(name: name, data: Data("""
            <?xml version="1.0"?><Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.08"><BkToCstmrStmt><Stmt>
            <Id>1</Id><Acct><Id><IBAN>\(number)</IBAN></Id></Acct>\(entries)</Stmt></BkToCstmrStmt></Document>
            """.utf8))
    }

    /// `closing`: another currency for the balance at the end, so nobody can say which one the bookings are in.
    static func mt940(_ bookings: [OutsideBooking], code: String = "GBP", closing: String? = nil, number: String = iban,
                      name: String = "statement.sta") -> ImportFile {
        func date(_ day: String) -> String { String(day.replacingOccurrences(of: "-", with: "").dropFirst(2)) }
        func amount(_ cents: Int) -> String { "\(abs(cents) / 100)," + String(format: "%02d", abs(cents) % 100) }
        let days = bookings.map(\.day).sorted(), end = 100_000 + bookings.reduce(0) { $0 + $1.cents }
        var lines = [":20:STARTUMS", ":25:\(number)", ":28C:1/1", ":60F:C\(date(days[0]))\(code)\(amount(100_000))"]
        for booking in bookings.sorted(by: { $0.day < $1.day }) {
            lines.append(":61:\(date(booking.day))\(date(booking.day).suffix(4))\(booking.cents < 0 ? "D" : "C")\(amount(booking.cents))NTRFNONREF")
            lines.append(":86:105?00Karte?20\(booking.text)?32\(booking.shop)")
        }
        lines += [":62F:\(end < 0 ? "D" : "C")\(date(days[days.count - 1]))\(closing ?? code)\(amount(end))", "-", ""]
        return ImportFile(name: name, data: Data(lines.joined(separator: "\n").utf8))
    }

    static let damaged = ImportFile(name: "damaged.zip", data: Data([0x50, 0x4B, 0x03, 0x04, 9, 9, 9]))
}

/// The app's import with a store of its own, and a person in front of it.
@MainActor
struct OutsideDesk {
    let phone: PhoneBackend
    let imports: ImportStore
    let work: PhoneWork

    /// `home`: what the store adds up in already; nil: nothing has decided it.
    static func open(_ home: String?, layouts: [CsvLayout] = [], activity: (any ImportBackgroundActivity)? = nil) async throws -> OutsideDesk {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        if let home { _ = try await phone.setHomeCurrency(try #require(HomeCurrency(home))) }
        for layout in layouts { try await phone.saveLayout(layout) }
        return OutsideDesk(phone, activity: activity)
    }

    /// With this store.
    init(_ phone: PhoneBackend, activity: (any ImportBackgroundActivity)? = nil) {
        phone.today = { "2026-12-31" }
        self.phone = phone
        work = PhoneWork(phone)
        imports = ImportStore(dashboard: DashboardStore(phone: phone, showsCurrency: false), background: activity ?? PhoneActivity(),
                                  bannerScheduler: ImportTestTimer().schedule, batchSleep: {})
    }

    /// The files arrive. A file that failed before is not tried again.
    func give(_ files: ImportFile...) async { await give(files) }
    func give(_ files: [ImportFile]) async {
        imports.debugImport(files)
        await imports.pendingImportsFinished()
    }

    func retry() async {
        await imports.importPendingFiles()
        await imports.pendingImportsFinished()
    }

    /// The window of the file that asks, once it shows what a Yes does.
    func window() async throws -> FileCheckModel {
        let window = imports.window(for: try #require(imports.question, "no file asks"), phone: phone)
        await window.settled()
        return window
    }

    func yes(_ window: FileCheckModel) async throws {
        await window.settled()
        try #require(await window.yes(), "it can’t be confirmed: \(window.problem ?? "")")
        await imports.pendingImportsFinished()
    }

    func skip() async throws {
        imports.skipped(try #require(imports.question, "no file asks"))
        await imports.pendingImportsFinished()
    }

    /// The person picks these where the window asks.
    func pick(rows: String? = nil, account: AccountPick? = nil, in window: FileCheckModel) async {
        if let rows, window.currency.rows != nil { window.changeRows(to: rows) }
        await window.settled()
        if let account, window.account != nil { window.changeAccount(to: account) }
        await window.settled()
    }

    /// Gives one file and answers its window, if there is one, with Yes.
    @discardableResult
    func take(_ file: ImportFile, rows: String? = nil, to account: AccountPick? = nil) async throws -> PhoneImportResult {
        await give(file)
        if imports.question != nil {
            let window = try await window()
            await pick(rows: rows, account: account, in: window)
            try await yes(window)
        }
        #expect(imports.question == nil, "\(file.name) still asks")
        return try #require(result(of: file.name))
    }

    func result(of name: String) -> PhoneImportResult? { imports.banner?.results.last { $0.name == name } }

    /// Why the reader refused a file.
    func reason(of name: String) -> RefusalDetails.Reason? {
        guard case let .bankFile(_, _, details)? = result(of: name)?.error else { return nil }
        return details?.reason
    }

    // MARK: the store

    func payments() async throws -> [LedgerPayment] { try await phone.ledger.payments() }

    /// The stored payments as lines, sorted; `account`: only that one's.
    func lines(in account: String? = nil) async throws -> [String] {
        try await payments().filter { account == nil || $0.account == account }.map { payment in
            OutsideBooking.line(String(payment.bookingDate.prefix(10)), try #require(Decimal(string: payment.amount)), payment.currency)
        }.sorted()
    }

    /// Which account each stored payment belongs to.
    func homes() async throws -> [String: String] {
        Dictionary(uniqueKeysWithValues: try await payments().map { ($0.id, $0.account) })
    }

    /// The account with this name.
    func account(_ name: String) async throws -> String {
        try #require(try await phone.ledger.accounts().first { $0.name == name }, "no account \(name)").id
    }

    func fileNames() async throws -> [String] { try await phone.ledger.importRecords().compactMap(\.fileName).sorted() }

    func deleteImport(of name: String) async throws {
        let record = try #require(try await phone.ledger.importRecords().first { $0.fileName == name }, "no import \(name)")
        try await phone.deleteImport(record.id, plan: try await phone.deletionPlan(record.id))
    }
}

extension [OutsideBooking] {
    func lines(open: String = "GBP") -> [String] { map { $0.line(open: open) }.sorted() }
}

/// The builders above say what they should: read by the engine alone, each file has exactly its bookings.
@MainActor
@Suite(.ownHomeCurrency)
struct ImportDeskOutsideTests {
    @Test func theMadeUpFilesHoldTheirBookings() async throws {
        let engine = try PhoneTest.engine()
        let bookings = [OutsideBooking("2026-03-04", -1_250, "Quarz Cafe", "Two coffees"), OutsideBooking("2026-03-17", 123_456, "Lumen Works", "Salary"),
                        OutsideBooking("2026-03-28", -5, "Tavrix", "Fee")]
        try await HomeTest.open("GB") {
            for file in [OutsideFiles.table(bookings), OutsideFiles.table(bookings, number: OutsideFiles.iban), OutsideFiles.bank(bookings),
                         OutsideFiles.camt(bookings), OutsideFiles.mt940(bookings), OutsideFiles.unknown(bookings), OutsideFiles.excel(bookings)] {
                let options = ReadBasis().options()
                let known = [OutsideFiles.layout(), OutsideFiles.layout(hasNumber: true)]
                var read = try await engine.readBankFile(file.data, layouts: known, options: options)
                if read.needsLayout != nil {
                    let first = try #require(try await engine.readings(file.data, layouts: [], options: options).first, "\(file.name)")
                    read = try await engine.readBankFile(file.data, layouts: [first.layout], options: options)
                }
                let lines = read.transactions.map { OutsideBooking.line($0.day, Decimal(string: $0.amount) ?? 0, $0.currency) }.sorted()
                #expect(lines == bookings.lines(), "\(file.name)")
                #expect(read.transactions.contains { $0.counterparty == "Lumen Works" }, "\(file.name)")
            }
        }
    }
}
