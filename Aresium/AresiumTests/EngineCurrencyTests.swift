import Foundation
import Testing
@testable import Aresium

/// The engine's currency options and evidence through the bridge: what the app passes, what comes back, and that
/// nothing changes while the app passes nothing. Every file here is made up.
@MainActor
struct EngineCurrencyTests {
    private let pounds = ReaderOptions(defaultCurrency: "GBP")
    private let chosen = ReaderOptions(defaultCurrency: "GBP", assumedCurrency: "CHF")

    // MARK: the bundle

    /// A folder with only an engine script, as a bundle.
    private func stubBundle(version: String) throws -> Bundle {
        let folder = PhoneTest.storage().root.appending(path: "Stub.bundle", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "globalThis.AresiumEngine = { version: \"\(version)\" };"
            .write(to: folder.appending(path: "aresium-engine.js"), atomically: true, encoding: .utf8)
        return try #require(Bundle(url: folder))
    }

    @Test func onlyTheExpectedEngineVersionIsTaken() async throws {
        let other = try stubBundle(version: "0.1.0"), same = try stubBundle(version: AresiumEngine.expectedVersion)
        #expect(throws: EngineError.missingBundle) { try AresiumEngine.bundled(in: other) }
        #expect(try await AresiumEngine.bundled(in: same).version() == AresiumEngine.expectedVersion)
        #expect(try await PhoneTest.engine().version() == AresiumEngine.expectedVersion)
        // A script on its own may be any version.
        _ = try AresiumEngine(script: "globalThis.AresiumEngine = { version: '9' }")
    }

    @Test func homeCurrenciesComeWithTheirDecimals() async throws {
        let homes = try await PhoneTest.engine().homeCurrencies()
        #expect(homes["EUR"] == 2 && homes["GBP"] == 2 && homes["JPY"] == 0)
        #expect(homes["BHD"] == nil && homes.values.allSatisfy { $0 == 0 || $0 == 2 })
    }

    // MARK: options

    /// The readers of a stub that only say how many arguments they got and what the last one was.
    @Test func withoutACurrencyTheReadersGetNoOptionsAtAll() async throws {
        let engine = try AresiumEngine(script: """
        const echo = (args) => ({ format: String(args.length), transactions: [], encoding: JSON.stringify(args[args.length - 1]) });
        globalThis.AresiumEngine = { decodeBankFile: (bytes) => "text",
          readBankFile: (...args) => echo(args), readCsv: (...args) => echo(args),
          readingsOfUnknownFile: (...args) => { throw new Error(String(args.length)); } };
        """)
        let layout = BankFormatTests.layout
        for options in [nil, ReaderOptions()] {
            #expect(try await engine.readBankFile(Data(), layouts: [], options: options).format == "2")
            #expect(try await engine.read(Data(), with: layout, options: options).format == "2")
            await #expect(throws: EngineError.javascript("2")) { try await engine.readings(Data(), layouts: [], options: options) }
        }
        let file = try await engine.readBankFile(Data(), layouts: [], options: pounds)
        #expect(file.format == "3" && file.encoding == #"{"defaultCurrency":"GBP"}"#)
        #expect(try await engine.read(Data(), with: layout, options: pounds).format == "3")
        await #expect(throws: EngineError.javascript("3")) { try await engine.readings(Data(), layouts: [], options: pounds) }
    }

    @Test(arguments: ["vrbank.csv", "paypal.csv", "camt.xml", "dkb.csv", "xlsx-dkb.xlsx", "zip-camt.zip"])
    func withoutOptionsAFileSaysNothingAboutItsCurrency(name: String) async throws {
        let engine = try PhoneTest.engine()
        let data = try PhoneTest.fixture(name).data
        let plain = try await engine.readBankFile(data, layouts: [])
        #expect(plain.currencyCheck == nil && !plain.transactions.isEmpty)
        #expect(plain.transactions.allSatisfy { $0.currencyEvidence == nil && $0.currency == "EUR" })
        // These files all state euros, so a pound default changes nothing but the evidence.
        var read = try await engine.readBankFile(data, layouts: [], options: pounds).transactions
        #expect(read.allSatisfy { $0.currencyEvidence == .stated })
        for index in read.indices { read[index].currencyEvidence = nil }
        #expect(read == plain.transactions)
    }

    /// What a file's payments say about their currency.
    private func codes(_ file: BankFile) -> [String] {
        file.transactions.map { "\($0.currency) \($0.currencyEvidence?.rawValue ?? "-")" }
    }

    @Test func aTableWithoutACurrencyGetsTheDefaultOrTheChoice() async throws {
        let engine = try PhoneTest.engine()
        let data = try PhoneTest.fixture("unknown-fiktivbank.csv").data
        let guess = try #require(try await engine.readBankFile(data, layouts: [], options: pounds).needsLayout)
        let check = CurrencyCheck(votes: [:], fileCurrency: nil, proposed: "GBP", proposedFrom: .default, proposedRows: 4)
        #expect(guess.currencyCheck == check)
        let readings = try await engine.readings(data, layouts: [], options: pounds)
        #expect(!readings.isEmpty && readings.allSatisfy { $0.currencyCheck == check })
        #expect(try await engine.readings(data, layouts: []).allSatisfy { $0.currencyCheck == nil })

        let layout = try #require(guess.layout)
        let plain = try await engine.read(data, with: layout)
        #expect(codes(plain) == Array(repeating: "EUR -", count: 4) && plain.currencyCheck == nil)
        let file = try await engine.read(data, with: layout, options: pounds)
        #expect(codes(file) == Array(repeating: "GBP proposed", count: 4) && file.currencyCheck == check)
        let picked = try await engine.readBankFile(data, layouts: [layout], options: chosen)
        #expect(codes(picked) == Array(repeating: "CHF proposed", count: 4))
        #expect(picked.currencyCheck?.proposedFrom == .choice)
        // The currency is never part of a payment's identity.
        #expect(plain.transactions.map(\.externalId) == picked.transactions.map(\.externalId))
    }

    @Test func aMixedTablesOwnCurrencyWinsAndAChoiceChangesOnlyItsOpenRows() async throws {
        let engine = try PhoneTest.engine()
        let data = vrBank(currencies: ["", "SEK"])
        let file = try await engine.readBankFile(data, layouts: [], options: pounds)
        #expect(codes(file) == ["SEK proposed", "SEK stated"])
        #expect(file.currencyCheck == CurrencyCheck(votes: ["SEK": 1], fileCurrency: "SEK", proposed: "SEK",
                                                    proposedFrom: .file, proposedRows: 1))
        #expect(codes(try await engine.readBankFile(data, layouts: [], options: chosen)) == ["CHF proposed", "SEK stated"])
    }

    @Test func aStatementEntryWithoutItsCurrencyIsOpen() async throws {
        func entry(_ id: String, _ currency: String) -> String {
            "<Ntry><Amt\(currency)>1.00</Amt><CdtDbtInd>DBIT</CdtDbtInd><AcctSvcrRef>\(id)</AcctSvcrRef>"
                + "<BookgDt><Dt>2025-02-03</Dt></BookgDt></Ntry>"
        }
        func statement(_ entries: String) -> Data {
            Data(("<?xml version=\"1.0\" encoding=\"UTF-8\"?><Document xmlns=\"urn:iso:std:iso:20022:tech:xsd:camt.053.001.02\">"
                  + "<BkToCstmrStmt><Stmt><Id>S</Id><Acct></Acct>\(entries)</Stmt></BkToCstmrStmt></Document>").utf8)
        }
        let engine = try PhoneTest.engine()
        #expect(codes(try await engine.readBankFile(statement(entry("Q1", "")), layouts: [], options: pounds)) == ["GBP proposed"])
        let mixed = statement(entry("Q1", " Ccy=\"SEK\"") + entry("Q2", ""))
        #expect(codes(try await engine.readBankFile(mixed, layouts: [], options: pounds)) == ["SEK stated", "SEK proposed"])
        #expect(codes(try await engine.readBankFile(mixed, layouts: [], options: chosen)) == ["SEK stated", "CHF proposed"])
    }

    @Test func aStatementWhoseBalancesDisagreeIsOpenAndNamesTheBrokenBalances() async throws {
        let data = Data("""
        :20:STMT
        :25:10000000/123456
        :28C:1/1
        :60F:C250201EUR100,00
        :61:2502030203D10,00NMSCNONREF
        :86:Card payment
        :62F:C250203SEK90,00
        -

        """.utf8)
        let engine = try PhoneTest.engine()
        #expect(codes(try await engine.readBankFile(data, layouts: [])) == ["EUR -"])
        let file = try await engine.readBankFile(data, layouts: [], options: pounds)
        #expect(codes(file) == ["GBP proposed"])
        #expect(file.statementProblems?.map(\.currencies) == [["GBP"]])
        #expect(codes(try await engine.readBankFile(data, layouts: [], options: chosen)) == ["CHF proposed"])
    }

    @Test func blankPaypalCurrenciesAreOpen() async throws {
        let engine = try PhoneTest.engine()
        let data = Data("""
        Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Absender E-Mail-Adresse
        03.02.2025,Laden,Allgemeine Zahlung,,"-20,00","-20,00",FICTIONAL-1,Debit,
        04.02.2025,Insel,Allgemeine Zahlung,,"-3,50","-3,50",FICTIONAL-2,Debit,

        """.utf8)
        #expect(codes(try await engine.readBankFile(data, layouts: [])) == ["EUR -", "EUR -"])
        #expect(codes(try await engine.readBankFile(data, layouts: [], options: pounds)) == ["GBP proposed", "GBP proposed"])
        #expect(codes(try await engine.readBankFile(data, layouts: [], options: chosen)) == ["CHF proposed", "CHF proposed"])
    }

    /// Money out of 1,00, 2,00, … with these currency cells.
    private func vrBank(currencies: [String]) -> Data {
        let rows = currencies.enumerated().map { index, currency in
            ";0\(index + 1).02.2025;0\(index + 1).02.2025;Fiktiv Laden;Karte;Einkauf;\(index + 1),00;\(currency);S;"
        }
        return Data(([Self.vrHeader] + rows).joined(separator: "\n").appending("\n").utf8)
    }

    private static let vrHeader = "IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;"
        + "Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"

    // MARK: evidence from another engine

    @Test func evidenceTheAppDoesNotKnowNeverFailsAFile() throws {
        func file(evidence: String, check: String) throws -> BankFile {
            let json = """
            {"format":"csv","transactions":[{"externalId":"a","bookingDate":"2025-02-03T00:00:00.000Z","amount":"-1.00",
             "currency":"EUR","description":"a","currencyEvidence":\(evidence)}],"currencyCheck":\(check)}
            """
            return try JSONDecoder().decode(BankFile.self, from: Data(json.utf8))
        }
        let known = try file(evidence: #""proposed""#, check: #"{"votes":{"EUR":2},"fileCurrency":"EUR","proposed":"EUR","proposedFrom":"file","proposedRows":1}"#)
        #expect(known.transactions.first?.currencyEvidence == .proposed && known.currencyCheck?.votes == ["EUR": 2])
        let newer = try file(evidence: #""guessed""#, check: #"{"proposed":"EUR","proposedFrom":"region"}"#)
        #expect(newer.transactions.first?.currencyEvidence == nil)
        #expect(newer.currencyCheck == CurrencyCheck(votes: [:], fileCurrency: nil, proposed: "EUR", proposedFrom: .unknown,
                                                     proposedRows: 0))
        for check in ["null", "{}", "7", #""EUR""#] {
            let odd = try file(evidence: "3", check: check)
            #expect(odd.transactions.first?.currencyEvidence == nil && odd.currencyCheck == nil)
        }
    }

    // MARK: layouts

    @Test func theLayoutsNewFieldsSurviveSavingAndABackup() async throws {
        var layout = BankFormatTests.layout
        let plain = try JSONEncoder().encode(layout)
        for name in ["idNumberFormat", "commaGrouping", "currencyByAmount", "currencyColumnConfirmed"] {
            #expect(!String(decoding: plain, as: UTF8.self).contains(name))
        }
        #expect(try JSONDecoder().decode(CsvLayout.self, from: plain) == layout)

        layout.idNumberFormat = "en"
        layout.commaGrouping = "a newer word"
        layout.currencyByAmount = ["2": 5, "4": 6]
        layout.currencyColumnConfirmed = true
        let phone = try await PhoneTest.backend()
        try await phone.saveLayout(layout)
        #expect(try await phone.ledger.layouts() == [layout])
        let fresh = try await PhoneTest.backend()
        try await fresh.restore(try await phone.export().encoded())
        #expect(try await fresh.ledger.layouts() == [layout])
        // Handed back to the engine, the columns are an object with number keys.
        let engine = try AresiumEngine(script: """
        globalThis.AresiumEngine = { decodeBankFile: () => "",
          readCsv: (text, layout) => ({ format: "csv", transactions: [], layout }) };
        """)
        #expect(try await engine.read(Data(), with: layout).layout == layout)
    }

    @Test func aFeeInItsOwnCurrencyColumnIsReadThroughTheSavedLayout() async throws {
        let engine = try PhoneTest.engine()
        let layout = Self.feeLayout
        let file = try await engine.read(Self.fee("0.50", "GBP"), with: layout, options: ReaderOptions(defaultCurrency: "EUR"))
        #expect(file.transactions.map(\.amount) == ["-1.50"] && codes(file) == ["GBP stated"])
    }

    private static var feeLayout: CsvLayout {
        var columns = CsvLayout.Columns(date: 0, amount: 2)
        columns.text = [1]
        columns.currency = 3
        columns.fees = [4]
        var layout = CsvLayout(separator: ",", header: ["Date", "Text", "Amount", "Currency", "Fee", "Fee Currency"],
                               dateFormat: "YYYY-MM-DD", numberFormat: "en", columns: columns)
        layout.currencyByAmount = ["4": 5]
        return layout
    }

    private static func fee(_ amount: String, _ currency: String) -> Data {
        Data("Date,Text,Amount,Currency,Fee,Fee Currency\n2025-02-03,a,-1.00,GBP,\(amount),\(currency)\n".utf8)
    }

    // MARK: receipts

    private func receipt(_ total: String) -> ReceiptCapture {
        ReceiptCapture(observations: [.init(text: "MUSTERMARKT", x: 0.1, y: 0.05, width: 0.5, height: 0.03),
                                      .init(text: "TOTAL", x: 0.1, y: 0.25, width: 0.2, height: 0.03),
                                      .init(text: total, x: 0.7, y: 0.25, width: 0.2, height: 0.03)], codes: [])
    }

    @Test(arguments: [("£12.34", "GBP", ReceiptReading.CurrencySource.stated), ("$12.34", "USD", .symbol),
                      ("12.34", "GBP", .assumed), ("EUR 12.34 GBP 10.00", "EUR", .ambiguous)])
    func aReceiptSaysWhereItsCurrencyCameFrom(total: String, currency: String,
                                              source: ReceiptReading.CurrencySource) async throws {
        let engine = try PhoneTest.engine()
        let reading = try await engine.readReceipt(receipt(total), assumedCurrency: "GBP")
        #expect(reading.currency == currency && reading.currencySource == source && reading.total == 12.34)
        #expect(try await engine.readReceipt(receipt(total)).currencySource == nil)
    }

    @Test func aReceiptWithoutACurrencyStaysInEurosWhenNoneIsAssumed() async throws {
        #expect(try await PhoneTest.engine().readReceipt(receipt("12.34")).currency == "EUR")
    }

    @Test func aReceiptsUnknownSourceIsNotAnError() throws {
        let json = #"{"from":"text","rows":[],"sure":{"shop":false,"date":false,"total":true,"method":false},"currencySource":"#
        #expect(try JSONDecoder().decode(ReceiptReading.self, from: Data((json + "\"stars\"}").utf8)).currencySource == .unknown)
        #expect(try JSONDecoder().decode(ReceiptReading.self, from: Data((json + "7}").utf8)).currencySource == nil)
    }

    // MARK: sorting and counting

    @Test func aPaymentsHomeAtImportOpensTheShopsFromThere() async throws {
        let engine = try PhoneTest.engine()
        let categories = try await engine.catalog().defaults.map(\.id)
        let plain = SortingPayment(counterparty: "Sainsbury's", description: "", source: "bank", account: "a", amount: -12,
                                   currency: "GBP", date: "2025-02-03")
        var stamped = plain, euro = plain
        stamped.homeAtImport = "GBP"
        euro.homeAtImport = "EUR"
        let sorted = try await engine.sortPayments([plain, stamped, euro], categories: categories, learned: [:])
        #expect(sorted.map(\.categoryId) == [nil, "groceries", nil])
        #expect(!String(decoding: try JSONEncoder().encode(plain), as: UTF8.self).contains("homeAtImport"))
    }

    @Test func theDashboardCountsInTheHomeCurrencyItIsGiven() async throws {
        let engine = try PhoneTest.engine()
        var input = DashboardSourceInput(
            transactions: [
                SourcePayment(id: "p1", externalId: "e1", date: "2025-10-03", amount: -40, currency: "EUR", description: "a", tags: []),
                SourcePayment(id: "p2", externalId: "e2", date: "2025-10-04", amount: -7, currency: "GBP", description: "b", tags: []),
            ], categories: [], today: "2025-10-27")
        #expect(!String(decoding: try JSONEncoder().encode(input), as: UTF8.self).contains("homeCurrency"))
        #expect(try await engine.dashboard(input).total.expense == 40)
        input.homeCurrency = "GBP"
        #expect(try await engine.dashboard(input).total.expense == 7)
    }

    // MARK: odd input

    private func vrBank(amount: String, name: String = "Fiktiv Laden") -> Data {
        Data("\(Self.vrHeader)\n;03.02.2025;03.02.2025;\(name);Kartenzahlung;Einkauf;\(amount);EUR;S;\n".utf8)
    }

    @Test func anAmountThatCannotBeCountedIsRefusedInItsWords() async throws {
        let engine = try PhoneTest.engine()
        #expect(try await engine.readBankFile(vrBank(amount: "999.999.999,99"), layouts: []).transactions.map(\.amount)
                == ["-999999999.99"])
        for (amount, code, words) in [
            ("1.000.000.000,00", "amountLimit", "An amount in this file is too large to count. Nothing was imported."),
            ("1,2345", "amountDecimals", "An amount in this file has more than three decimals. Nothing was imported."),
        ] {
            let error = await #expect(throws: EngineError.self) {
                try await engine.readBankFile(vrBank(amount: amount), layouts: [])
            }
            guard case .bankFile(code, _, nil)? = error else { Issue.record("\(amount): \(String(describing: error))"); continue }
            #expect(error?.description(language: .english) == words)
        }
    }

    @Test func aNameIsCleanedAndThePaymentKeepsItsIdentity() async throws {
        let read = try await PhoneTest.engine().readBankFile(vrBank(amount: "1,00", name: "\"Fiktiv\nMar\u{200B}kt\""), layouts: [])
        #expect(read.transactions.map(\.counterparty) == ["Fiktiv Markt"])
        // The id the engine before the cleaning gave the same row.
        #expect(read.transactions.map(\.externalId) == ["e2958fd377d4d2657dc9c6d4"])
    }

    @Test func aPaypalExportWithADayAboveTwelveIsReadDayFirst() async throws {
        let data = Data("""
        Date,Name,Type,Currency,Gross,Net,Transaction ID,Balance Impact,From Email Address
        30/11/2026,Shop,General Payment,EUR,"-20.00","-20.00",FICTIONAL-1,Debit,
        05/12/2026,Isle,General Payment,EUR,"-3.50","-3.50",FICTIONAL-2,Debit,

        """.utf8)
        let read = try await PhoneTest.engine().readBankFile(data, layouts: [])
        #expect(read.transactions.map(\.day) == ["2026-11-30", "2026-12-05"])
    }

    // MARK: refusals

    @Test func aRefusalSaysWhatItIsAbout() async throws {
        let engine = try PhoneTest.engine()
        let error = await #expect(throws: EngineError.self) {
            try await engine.read(Self.fee("0.50", "EUR"), with: Self.feeLayout, options: pounds)
        }
        guard case let .bankFile(code, _, details)? = error else { Issue.record("not a bank-file error"); return }
        #expect(code == "unknown")
        #expect(details == RefusalDetails(reason: .componentCurrency, column: "Fee Currency", row: 1, component: "fee"))
        // What the file check shows when a preview or a save fails.
        #expect(error?.localizedDescription == "A fee in this file can’t be added to its payment. Nothing was imported.")
    }

    @Test(arguments: [
        ("amountLimit", nil, "An amount in this file is too large to count. Nothing was imported.",
         "Ein Betrag in dieser Datei ist zu groß zum Zählen. Nichts wurde importiert."),
        ("amountDecimals", nil, "An amount in this file has more than three decimals. Nothing was imported.",
         "Ein Betrag in dieser Datei hat mehr als drei Nachkommastellen. Nichts wurde importiert."),
        ("unknown", .mixedHeader, "This file names two currencies for one amount. Nothing was imported.",
         "Diese Datei nennt zwei Währungen für einen Betrag. Nichts wurde importiert."),
        ("unknown", .conflictingUnit, "This file names two currencies for one amount. Nothing was imported.",
         "Diese Datei nennt zwei Währungen für einen Betrag. Nichts wurde importiert."),
        ("unknown", .componentCurrency, "A fee in this file can’t be added to its payment. Nothing was imported.",
         "Eine Gebühr in dieser Datei passt nicht zu ihrer Buchung. Nichts wurde importiert."),
        ("unknown", .componentAmount, "A fee in this file can’t be added to its payment. Nothing was imported.",
         "Eine Gebühr in dieser Datei passt nicht zu ihrer Buchung. Nichts wurde importiert."),
        ("zipAccounts", .accountCurrency,
         "Aresium can’t tell that all files in this ZIP are from one account in one currency. Nothing was imported. Unzip it and import them one by one.",
         "Aresium kann nicht erkennen, dass alle Dateien in dieser ZIP-Datei von einem Konto in einer Währung sind. Nichts wurde importiert. Entpacke sie und importiere die Dateien einzeln."),
        ("unknown", .accountCurrency, "This file has payments from several accounts. Nothing was imported. Export one account at a time.",
         "Diese Datei enthält Buchungen von mehreren Konten. Nichts wurde importiert. Exportiere ein Konto nach dem anderen."),
        ("unknown", .duplicateBooking, "Two files in this archive disagree about the same payment. Import them one by one.",
         "Zwei Dateien in diesem Archiv widersprechen sich bei einer Buchung. Importiere sie einzeln."),
        // A reason the app does not know leaves the code's words.
        ("zipAccounts", .unknown, "This ZIP file holds more than one account. Export one account at a time.",
         "Diese ZIP-Datei enthält mehr als ein Konto. Exportiere ein Konto nach dem anderen."),
    ] as [(String, RefusalDetails.Reason?, String, String)])
    func everyRefusalIsWorded(code: String, reason: RefusalDetails.Reason?, english: String, german: String) {
        let details = reason.map { RefusalDetails(reason: $0, column: "Betrag", row: 3, booking: "FICTIONAL", member: "b.xml") }
        let error = EngineError.bankFile(code: code, message: "the engine's own text", details: details)
        #expect(error.description(language: .english) == english)
        #expect(error.description(language: .german) == german)
    }

    /// The row is the one a spreadsheet shows, and a ZIP's file is named where the refusal is about one of several.
    @Test(arguments: [
        (.paypalShortLayout,
         "b.csv: This is PayPal’s short file, without transaction IDs or net amounts. Get the full one as CSV: “How do I get my file?” → PayPal.",
         "b.csv: Das ist PayPals kurze Datei, ohne Transaktionscodes oder Nettobeträge. Hol dir die vollständige als CSV: „Wie komme ich an meine Datei?“ → PayPal."),
        (.paypalDate,
         "b.csv: The date in row 4 (“Datum”) can’t be read or doesn’t fit the others. Nothing was imported. Download the file from PayPal again.",
         "b.csv: Das Datum in Zeile 4 („Datum“) ist nicht lesbar oder passt nicht zu den anderen. Nichts wurde importiert. Lade die Datei bei PayPal neu herunter."),
        (.paypalAmount,
         "b.csv: The amount in row 4 (“Datum”) can’t be read. Nothing was imported. Download the file from PayPal again.",
         "b.csv: Der Betrag in Zeile 4 („Datum“) ist nicht lesbar. Nichts wurde importiert. Lade die Datei bei PayPal neu herunter."),
        (.mixedArchive, "This ZIP file holds PayPal’s file and a bank’s. Unzip it and import them one by one.",
         "Diese ZIP-Datei enthält die Datei von PayPal und die einer Bank. Entpacke sie und importiere beide einzeln."),
        (.severalFormats, "This ZIP file has files in different formats. Nothing was imported. Unzip it and import the files one by one.",
         "In dieser ZIP-Datei sind Dateien in verschiedenen Formaten. Nichts wurde importiert. Entpacke sie und importiere die Dateien einzeln."),
        (.paypalDateInArchive,
         "The dates in “b.csv” can be read in two ways. Unzip this file and import that one on its own.",
         "Die Daten in „b.csv“ lassen sich auf zwei Arten lesen. Entpacke die ZIP-Datei und importiere diese Datei einzeln."),
        (.severalSheets,
         "This Excel file has payments on several sheets. Save each sheet as its own file and import them one by one.",
         "Diese Excel-Datei hat Buchungen auf mehreren Blättern. Speichere jedes Blatt als eigene Datei und importiere sie einzeln."),
    ] as [(RefusalDetails.Reason, String, String)])
    func aRefusalOfPaypalsFileSaysWhere(reason: RefusalDetails.Reason, english: String, german: String) {
        let details = RefusalDetails(reason: reason, column: "Datum", row: 3, booking: "FICTIONAL", member: "b.csv")
        let error = EngineError.bankFile(code: "unknown", message: "the engine's own text", details: details)
        #expect(error.description(language: .english) == english)
        #expect(error.description(language: .german) == german)
    }

    /// Without the place it is about, a sentence with a gap would come out: the code's words then.
    @Test(arguments: [RefusalDetails.Reason.paypalDate, .paypalAmount, .paypalDateInArchive])
    func aRefusalWithoutItsPlaceHasTheCodesWords(reason: RefusalDetails.Reason) {
        for language in [AppLanguage.english, .german] {
            #expect(EngineError.bankFile(code: "zipLayout", message: "", details: RefusalDetails(reason: reason)).description(language: language)
                    == EngineError.bankFile(code: "zipLayout", message: "").description(language: language))
        }
    }

    @Test func detailsFromANewerEngineLeaveTheCode() async throws {
        func refusal(_ details: String) async throws -> EngineError? {
            let engine = try AresiumEngine(script: """
            globalThis.AresiumEngine = { readBankFile: () => {
              throw Object.assign(new Error("no"), { name: "BankFileError", code: "camt", details: \(details) }); } };
            """)
            return await #expect(throws: EngineError.self) { try await engine.readBankFile(Data(), layouts: []) }
        }
        #expect(try await refusal(#"{ reason: "tooOdd" }"#)
                == .bankFile(code: "camt", message: "no", details: RefusalDetails(reason: .unknown)))
        #expect(try await refusal(#"{ row: "x" }"#) == .bankFile(code: "camt", message: "no"))
        #expect(try await refusal("undefined") == .bankFile(code: "camt", message: "no"))
    }
}
