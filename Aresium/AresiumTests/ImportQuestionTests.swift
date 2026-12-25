import Foundation
import Testing
@testable import Aresium

/// Files that leave a currency open, through the real engine: nothing is saved before the answer, and the answer changes
/// only what was open. Every file here is made up.
@MainActor
struct ImportQuestionTests {
    typealias T = HomeTest

    // MARK: files

    nonisolated static func table(_ rows: [String], header: String = "Datum;Name;Zweck;Betrag",
                                  name: String = "Fiktiv.csv") -> ImportFile {
        ImportFile(name: name, data: Data((([header] + rows).joined(separator: "\n") + "\n").utf8))
    }
    nonisolated static let german = CsvLayout(
        separator: ";", header: ["Datum", "Name", "Zweck", "Betrag"], dateFormat: "DD.MM.YYYY", numberFormat: "de",
        columns: .init(date: 0, amount: 3, counterparty: [1], text: [2]))
    /// With a currency column.
    nonisolated static let labelled: CsvLayout = {
        var layout = german
        layout.header.append("Währung")
        layout.columns.currency = 4
        return layout
    }()
    nonisolated static func english(_ more: [String] = [], _ change: (inout CsvLayout) -> Void = { _ in }) -> CsvLayout {
        var layout = CsvLayout(separator: ";", header: ["Date", "Name", "Text", "Amount"] + more, dateFormat: "YYYY-MM-DD",
                               numberFormat: "en", columns: .init(date: 0, amount: 3, counterparty: [1], text: [2]))
        change(&layout)
        return layout
    }
    /// Two payments that name no currency.
    static let open = table(["01.10.2025;Fiktiv Laden;Eins;-12,00", "02.10.2025;Fiktiv Kiosk;Zwei;-3,50"])
    /// The first of three names none; the other two are Swedish.
    static let mixed = table(["01.10.2025;Fiktiv Laden;Eins;-12,00;", "02.10.2025;Fiktiv Kiosk;Zwei;-3,50;SEK",
                              "03.10.2025;Fiktiv Kiosk;Drei;-4,50;SEK"], header: "Datum;Name;Zweck;Betrag;Währung")

    /// A recognised bank's file without an account number.
    nonisolated static func bank(_ rows: [(amount: String, currency: String)], name: String = "vr.csv") -> ImportFile {
        table(rows.enumerated().map { index, row in
            ";0\(index + 1).10.2025;0\(index + 1).10.2025;Fiktiv Laden \(index);Karte;Einkauf;\(row.amount);\(row.currency);S;"
        }, header: "IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;"
            + "Betrag;Währung;Soll/Haben;Saldo nach Buchung", name: name)
    }

    /// Its open payments are dinars like the stated one, or nobody can say whether `1,200` is 1.2 or 1,200.
    static let unclearInEuros = bank([("1,200", ""), ("13,00", ""), ("4,00", "KWD")])

    nonisolated static func camt(_ entries: [(id: String, currency: String?)]) -> ImportFile {
        let bookings = entries.map { entry in
            """
            <Ntry><Amt\(entry.currency.map { " Ccy=\"\($0)\"" } ?? "")>5.00</Amt><CdtDbtInd>DBIT</CdtDbtInd>
            <Sts><Cd>BOOK</Cd></Sts><BookgDt><Dt>2025-10-02</Dt></BookgDt><AcctSvcrRef>\(entry.id)</AcctSvcrRef>
            <NtryDtls><TxDtls><RmtInf><Ustrd>Einkauf \(entry.id)</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>
            """
        }.joined()
        return ImportFile(name: "camt.xml", data: Data("""
            <?xml version="1.0"?><Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.08"><BkToCstmrStmt><Stmt>
            <Id>1</Id><Acct><Id><IBAN>DE79000000000000000002</IBAN></Id></Acct>\(bookings)</Stmt></BkToCstmrStmt></Document>
            """.utf8))
    }

    /// A statement whose opening and closing balances name different currencies.
    static let mt940 = ImportFile(name: "auszug.sta", data: Data("""
        :20:STARTUMS
        :25:12345678/0000000000
        :28C:1/1
        :60F:C251001EUR100,00
        :61:2510011001D5,00NTRFNONREF//A1
        :86:Einkauf eins
        :61:2510021002D6,00NTRFNONREF//A2
        :86:Einkauf zwei
        :62F:C251002USD89,00
        -

        """.utf8))

    static let paypal = ImportFile(name: "paypal.csv", data: Data("""
        Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Absender E-Mail-Adresse
        03.02.2025,Laden,Allgemeine Zahlung,,"-20,00","-20,00",FICTIONAL-1,Debit,
        04.02.2025,Insel,Allgemeine Zahlung,SEK,"-3,50","-3,50",FICTIONAL-2,Debit,

        """.utf8))

    private func currencies(_ phone: PhoneBackend) async throws -> [String] {
        try await phone.ledger.payments().sorted { ($0.bookingDate, $0.sequence) < ($1.bookingDate, $1.sequence) }.map(\.currency)
    }

    /// Imports one attempt and gives its result. Answers that leave nothing open are confirmed as in its window.
    private func take(_ attempt: ImportAttempt, _ phone: PhoneBackend) async throws -> PhoneImportResult {
        var attempt = attempt
        if attempt.choice != ImportChoice() {
            let confirmed = try await phone.confirming(attempt)
            if attempt.choice.rows != nil || confirmed.choice.yes?.openCurrency == nil { attempt = confirmed }
        }
        return try #require(try await phone.importFiles(attempts: [attempt]).first)
    }

    private func attempt(_ file: ImportFile, _ choice: ImportChoice = ImportChoice()) -> ImportAttempt {
        ImportAttempt(file: file, choice: choice)
    }

    // MARK: nothing changes for files that say everything

    @Test(arguments: ["vrbank.csv", "paypal.csv", "camt.xml", "dkb.csv", "xlsx-dkb.xlsx", "zip-camt.zip"])
    func aEuroFileReadsAsBeforeAndAsksNothing(name: String) async throws {
        let file = try PhoneTest.fixture(name)
        let phone = try await PhoneTest.backend()
        let plain = try await phone.engine.readBankFile(file.data, layouts: [])
        let result = try #require(try await phone.importFiles([file]).first)
        #expect(!result.asks && !result.failed && result.added == plain.transactions.count && result.homeQuestion == nil)
        let stored = try await phone.ledger.payments()
        #expect(Set(stored.map { [$0.externalId, $0.bookingDate, $0.amount, $0.currency, $0.text, $0.counterparty ?? "", $0.balance ?? ""] })
                == Set(plain.transactions.map { [$0.externalId, $0.day, $0.amount, $0.currency, $0.description, $0.counterparty ?? "", $0.balance ?? ""] }))
        #expect(result.accountID == AccountKey.account(for: plain).id && result.account == plain.account?.name)
        #expect(stored.map(\.raw) == stored.compactMap { row in plain.transactions.first { $0.externalId == row.externalId }?.raw })
    }

    // MARK: open payments

    enum Kind: CaseIterable { case savedLayout, bank, camt, mt940, paypal, mixed }

    /// Each with what is stored after the answer USD.
    @Test(arguments: [(Kind.savedLayout, ["USD", "USD"]), (.bank, ["USD", "EUR"]), (.camt, ["USD", "SEK"]),
                      (.mt940, ["USD", "USD"]), (.paypal, ["USD", "SEK"]), (.mixed, ["USD", "SEK", "SEK"])])
    func openPaymentsWaitForTheAnswerAndTakeIt(kind: Kind, stored: [String]) async throws {
        let phone = try await PhoneTest.backend()
        for layout in [Self.german, Self.labelled] { try await phone.saveLayout(layout) }
        let file = switch kind {
        case .savedLayout: Self.open
        case .bank: Self.bank([("12,00", ""), ("13,00", "EUR")])
        case .camt: Self.camt([("A", nil), ("B", "SEK")])
        case .mt940: Self.mt940
        case .paypal: Self.paypal
        case .mixed: Self.mixed
        }
        var attempt = attempt(file)
        let asked = try await take(attempt, phone)
        let question = try #require(asked.question)
        #expect(asked.asks && !asked.failed && asked.added == 0 && asked.accountID == nil && asked.layoutGuess == nil)
        #expect(question.check.proposedRows == stored.count { $0 == "USD" } && question.payments == stored.count)
        #expect(question.preview.count == stored.count)
        #expect(try await phone.ledger.payments().isEmpty)
        #expect(try await phone.ledger.importRecords().isEmpty)
        #expect(try await phone.ledger.homeCurrency() == nil, "nothing has decided it")
        #expect(asked.displayMessage == "\(file.name): This file doesn’t say the currency of every payment.")
        #expect(!ImportWording.summary([asked]).contains("failed"), "it waits, it didn’t fail")

        attempt.choice.rows = "USD"
        let saved = try await take(attempt, phone)
        #expect(saved.question == nil && saved.added == stored.count)
        #expect(try await currencies(phone) == stored)
        // Recorded now: the same attempt is replayed, also without its answer.
        attempt.choice = ImportChoice()
        let again = try await take(attempt, phone)
        #expect(again.replayedAttempt && !again.asks && again.added == stored.count)
    }

    /// A file whose currency evidence can't be read must not pass for one that states everything.
    @Test func missingEvidenceIsNoConsent() throws {
        func file(_ evidence: [CurrencyEvidence?], check: CurrencyCheck?) -> BankFile {
            BankFile(format: "csv", transactions: evidence.enumerated().map { index, evidence in
                BankTxn(externalId: "\(index)", bookingDate: "2025-10-01", amount: "-1.00", currency: "EUR",
                        description: "Fictional", currencyEvidence: evidence)
            }, currencyCheck: check)
        }
        let check = CurrencyCheck(votes: ["EUR": 1], fileCurrency: "EUR", proposed: "EUR", proposedFrom: .file, proposedRows: 0)
        #expect(try file([.stated], check: check).checkedCurrencies() == check)
        #expect(try file([.stated, .stated], check: nil).checkedCurrencies().proposedRows == 0)
        #expect(try file([.stated, .proposed], check: check).checkedCurrencies().proposedRows == 1, "the payments count")
        for unreadable in [file([.stated, nil], check: check), file([nil], check: nil), file([.proposed], check: nil)] {
            #expect(throws: EngineError.self) { try unreadable.checkedCurrencies() }
        }
    }

    // MARK: the order of proposals

    @Test func eachProposalBeatsTheNext() async throws {
        try await T.open {
            let phone = try await PhoneTest.backend()
            func asked(_ file: ImportFile, assuming: String? = nil) async throws -> CurrencyCheck {
                guard case let .question(question) = try await phone.answer(for: attempt(file), assuming: assuming, layout: nil)
                else { throw EngineError.invalidAnswer("no question") }
                return question.check
            }
            try await phone.saveLayout(Self.german)
            #expect(try await asked(Self.open).proposed == "GBP", "the region's")
            _ = try await phone.ledger.add(T.file([T.row("first", "USD")]), account: T.account, fileName: "a.csv", home: T.dollars)
            #expect(try await asked(Self.open).proposed == "USD", "the store's home")
            var suggesting = Self.german
            suggesting.currency = "CHF"
            try await phone.saveLayout(suggesting)
            #expect(try await asked(Self.open).proposed == "CHF", "the saved layout's")
            suggesting = Self.labelled
            suggesting.currency = "CHF"
            try await phone.saveLayout(suggesting)
            #expect(try await asked(Self.mixed).proposed == "SEK", "the file's own")
            let chosen = try await asked(Self.mixed, assuming: "NOK")
            #expect(chosen.proposed == "NOK" && chosen.proposedFrom == .choice && chosen.proposedRows == 1)
        }
    }

    /// The app's own made-up files name every currency, so the tour, Look around and the samples never ask.
    @Test func theSampleFilesAskNothing() async throws {
        let now = Date.now
        let files = [TourData.bankFile(now: now), ForeignCurrencySample.file(now: now), PhoneSample.importCheckOriginal(),
                     PhoneSample.sizedFile(size: 20)]
            + [.known, .partial, .break, .failure].flatMap { AccountsSample.files($0, now: now) }
        for file in files {
            let result = try await take(attempt(file), try await PhoneTest.backend())
            #expect(!result.asks && result.added > 0 && result.homeQuestion == nil, "\(file.name)")
        }
        let imported = try await PhoneSample.backend(empty: false, storage: PhoneTest.storage()).backend.ledger.importRecords()
        #expect(Set(imported.compactMap(\.fileName)).isSuperset(of: ["Umsaetze-Girokonto.csv", "Umsaetze-Girokonto-Februar.csv",
                                                                     "sample-paypal.csv", "sample-camt.xml"]))
    }

    // MARK: the first file and the home currency

    @Test func aFirstFileThatStatesNothingTakesTheConfirmedCurrency() async throws {
        try await T.open {
            let phone = try await PhoneTest.backend()
            try await phone.saveLayout(Self.german)
            #expect(try await phone.ledger.homeCurrency() == nil, "a layout decides nothing")
            var attempt = attempt(Self.open)
            let asked = try await take(attempt, phone)
            #expect(asked.question?.home == .decided(T.pounds) && asked.asks)
            #expect(try await phone.ledger.homeCurrency() == nil)
            attempt.choice.rows = "GBP"
            let saved = try await take(attempt, phone)
            #expect(saved.added == 2 && saved.homeQuestion == nil && !saved.asks)
            #expect(try await phone.ledger.homeCurrency() == T.pounds)
            #expect(try await phone.ledger.payments().allSatisfy { $0.homeAtImport == "GBP" })
        }
    }

    @Test func aFirstFileThatStatesItsCurrencyDecidesWithoutAQuestion() async throws {
        try await T.open("DE") {
            let phone = try await PhoneTest.backend()
            let result = try await take(attempt(Self.camt([("A", "CHF")])), phone)
            #expect(result.added == 1 && result.homeQuestion == nil)
            #expect(try await phone.ledger.homeCurrency()?.code == "CHF")
        }
    }

    @Test func aTieIsSavedWithItsPresetAndCanBeChanged() async throws {
        try await T.open {
            let tie = Self.camt([("A", "SEK"), ("B", "CHF")])
            let phone = try await PhoneTest.backend()
            let result = try await take(attempt(tie), phone)
            let asked = FirstHome.ask(among: [HomeCurrency("CHF")!, HomeCurrency("SEK")!], preset: HomeCurrency("CHF")!)
            #expect(result.added == 2 && result.homeQuestion == asked)
            #expect(try await phone.ledger.homeCurrency()?.code == "CHF")
            // The next one finds a home and asks nothing.
            let next = try await take(attempt(Self.camt([("C", "SEK"), ("D", "CHF")])), phone)
            #expect(next.added == 2 && next.homeQuestion == nil)

            // Answered beforehand: that one, and nothing left to ask.
            let other = try await PhoneTest.backend()
            let answered = try await take(attempt(tie, ImportChoice(home: HomeCurrency("SEK"))), other)
            #expect(answered.homeQuestion == nil)
            #expect(try await other.ledger.homeCurrency()?.code == "SEK")
        }
    }

    /// An import that was interrupted after its save says the same on the next try.
    @Test func aReplayedImportStillSaysWhatItSaved() async throws {
        try await T.open {
            let phone = try await PhoneTest.backend()
            let tie = attempt(Self.camt([("A", "SEK"), ("B", "CHF")]))
            let question = try #require(try await take(tie, phone).homeQuestion)
            let again = try await take(tie, phone)
            #expect(again.replayedAttempt && again.added == 2 && again.homeQuestion == question)
            // The person has chosen since: nothing is left to ask.
            #expect(try await phone.setHomeCurrency(HomeCurrency("SEK")!))
            #expect(try await take(tie, phone).homeQuestion == nil)

            let other = attempt(Self.camt([("A", "CHF"), ("B", "CHF")]))
            let counted = try await take(other, phone), replayed = try await take(other, phone)
            #expect(counted.keptOtherCurrency == 1 && !counted.replayedAttempt)
            #expect(replayed.keptOtherCurrency == 1 && replayed.replayedAttempt)
        }
    }

    @Test func aCurrencyThatCannotBeHomeLeavesTheChoice() async throws {
        try await T.open {
            let phone = try await PhoneTest.backend()
            try await phone.saveLayout(Self.german)
            guard case let .question(question) = try await phone.answer(for: attempt(Self.open), assuming: "BGN", layout: nil)
            else { throw EngineError.invalidAnswer("no question") }
            #expect(question.check.votes.isEmpty && question.home == .ask(among: HomeCurrency.all, preset: T.pounds))
            #expect(question.outside(T.pounds) == 2 && question.codes == ["BGN": 2])
            let saved = try await take(attempt(Self.open, ImportChoice(rows: "BGN", home: T.dollars)), phone)
            #expect(saved.added == 2 && saved.homeQuestion == nil)
            #expect(try await phone.ledger.homeCurrency() == T.dollars)
            #expect(try await currencies(phone) == ["BGN", "BGN"])
        }
    }

    @Test func aRefusedFileDecidesNothing() async throws {
        try await T.open {
            let phone = try await PhoneTest.backend()
            let result = try await take(attempt(ImportFile(name: "leer.csv", data: Data())), phone)
            #expect(result.failed && !result.asks)
            #expect(try await phone.ledger.homeCurrency() == nil)
        }
    }

    @Test func theFilesAfterAQuestionAreNotRead() async throws {
        let phone = try await PhoneTest.backend()
        try await phone.saveLayout(Self.german)
        let first = attempt(Self.bank([("12,00", "EUR")])), asking = attempt(Self.open), last = attempt(Self.bank([("7,00", "EUR")]))
        #expect(try await phone.importFiles(attempts: [asking, first, last]).map(\.attemptID) == [asking.id])
        #expect(try await phone.ledger.payments().isEmpty)
        // Nor once the first one decided what the store adds up in.
        #expect(try await phone.importFiles(attempts: [first, asking, last]).map(\.attemptID) == [first.id, asking.id])
        #expect(phone.summary.payments == 1)
    }

    // MARK: layouts

    @Test func aConfirmedLayoutIsSavedWithItsPaymentsAndProposesItsCurrency() async throws {
        let phone = try await PhoneTest.backend()
        let first = try await take(attempt(Self.open), phone)
        let layout = try #require(first.readings.first?.layout)
        // The layout alone answers only half of it.
        let half = try await take(attempt(Self.open, ImportChoice(layout: layout)), phone)
        #expect(half.layoutGuess == nil && half.question != nil)
        #expect(try await phone.ledger.layouts().isEmpty)
        let saved = try await take(attempt(Self.open, ImportChoice(rows: "SEK", layout: layout)), phone)
        #expect(saved.added == 2)
        var kept = layout
        kept.currency = "SEK"
        #expect(try await phone.ledger.layouts() == [kept])

        // The bank's next file asks again, with that currency as its proposal, and remembers another answer.
        let next = Self.table(["09.10.2025;Fiktiv Laden;Neun;-9,00"], name: "next.csv")
        let asked = try await take(attempt(next), phone)
        #expect(asked.question?.check.proposed == "SEK" && asked.question?.check.proposedFrom == .layout)
        #expect(try await take(attempt(next, ImportChoice(rows: "NOK")), phone).added == 1)
        kept.currency = "NOK"
        #expect(try await phone.ledger.layouts() == [kept])
    }

    @Test func aLayoutForAFileThatStatesItsCurrencyKeepsNone() async throws {
        let phone = try await PhoneTest.backend()
        let file = Self.table(["01.10.2025;Fiktiv Laden;Eins;-12,00;SEK"], header: "Datum;Name;Zweck;Betrag;Währung")
        let saved = try await take(attempt(file, ImportChoice(rows: "USD", layout: Self.labelled)), phone)
        #expect(saved.added == 1)
        #expect(try await phone.ledger.layouts() == [Self.labelled])
        #expect(try await currencies(phone) == ["SEK"])
    }

    /// A fee in euros can't be added to a payment in pounds.
    @Test func anImportThatFailsAfterConfirmingSavesNothing() async throws {
        let phone = try await PhoneTest.backend()
        let layout = Self.english(["Fee", "Fee currency"]) { $0.columns.fees = [4] }
        let file = Self.table(["2025-10-01;Fictional Shop;One;-12.00;0.50;EUR"], header: layout.header.joined(separator: ";"))
        #expect(try await take(attempt(file, ImportChoice(layout: layout)), phone).question != nil)
        guard case .refused = try await phone.answer(for: attempt(file), assuming: "GBP", layout: layout)
        else { throw EngineError.invalidAnswer("not refused") }
        let failed = try await take(attempt(file, ImportChoice(rows: "GBP", layout: layout)), phone)
        #expect(failed.failed && failed.added == 0)
        #expect(try await phone.ledger.payments().isEmpty)
        #expect(try await phone.ledger.layouts().isEmpty)
    }

    /// `1,200` is 1.2 dinars, but could be 1,200 euros.
    @Test func anotherCurrencyCanMakeAFileUnclearAndBack() async throws {
        let phone = try await PhoneTest.backend()
        let attempt = attempt(Self.unclearInEuros)
        #expect(try await take(attempt, phone).question?.codes == ["KWD": 3])
        guard case let .layout(guess, readings) = try await phone.answer(for: attempt, assuming: "EUR", layout: nil)
        else { throw EngineError.invalidAnswer("no layout question") }
        #expect(guess.unsure == ["numberFormat"] && !readings.isEmpty)
        guard case let .question(back) = try await phone.answer(for: attempt, assuming: "BHD", layout: nil)
        else { throw EngineError.invalidAnswer("no question") }
        #expect(back.codes == ["BHD": 2, "KWD": 1] && back.preview.map(\.amount) == ["-1.20", "-13.00", "-4.00"])
        #expect(try await phone.ledger.payments().isEmpty)
        #expect(try await phone.ledger.layouts().isEmpty)
    }

    @Test func aRecognisedBanksFileKeepsItsAccountThroughTheColumnCheck() async throws {
        let phone = try await PhoneTest.backend()
        let before = try await take(attempt(Self.bank([("4,00", "EUR")], name: "before.csv")), phone)
        // Read in euros its amounts are unclear, so its columns are asked about.
        let file = Self.unclearInEuros
        let asked = try await take(attempt(file, ImportChoice(rows: "EUR")), phone)
        let layout = try #require(asked.readings.first?.layout)
        #expect(layout.profile != nil && asked.askedAccount?.id == before.accountID)
        for account in [asked.askedAccount, nil] {
            let choice = ImportChoice(rows: "EUR", layout: layout, account: account)
            let saved = try await take(attempt(file, choice), phone)
            #expect(!saved.asks && !saved.failed && saved.added + saved.already == 3)
            #expect(saved.accountID == before.accountID && saved.bankFormat == nil)
        }
        #expect(try await phone.ledger.accounts().map(\.id) == [before.accountID])
        #expect(try await phone.ledger.layouts().isEmpty, "the bank's own layout is not frozen")
        #expect(try await phone.ledger.payments().filter { $0.currency == "EUR" }.map(\.amount).sorted() == ["-1.20", "-13.00", "-4.00"])
        // Its next file reads as always.
        #expect(try await take(attempt(Self.bank([("4,00", "EUR")])), phone).already == 1)
    }

    /// A file of a saved layout that names two currency columns, and one with a point that reads two ways.
    @Test(arguments: [0, 1]) func anUnclearSavedLayoutIsCheckedOnce(kind: Int) async throws {
        let phone = try await PhoneTest.backend()
        let layout = kind == 0 ? Self.english(["Currency", "Transaction currency"])
            : Self.english(["Currency", "Fee"]) { $0.columns.currency = 4; $0.columns.fees = [5] }
        let rows = kind == 0 ? ["2025-10-01;Fictional Shop;One;-12.00;EUR;GBP", "2025-10-02;Fictional Shop;Two;-12.50;EUR;EUR"]
            : ["2025-10-01;Fictional Shop;One;-1.200;EUR;5", "2025-10-02;Fictional Shop;Two;-12.50;EUR;0.50"]
        try await phone.saveLayout(layout)
        let file = Self.table(rows, header: layout.header.joined(separator: ";"))
        let asked = try await take(attempt(file), phone)
        let guess = try #require(asked.layoutGuess)
        #expect(guess.unsure == [kind == 0 ? "currency" : "numberFormat"] && asked.readings.count > 1)
        // Both ways to confirm it read the file through.
        let checked = try #require(LayoutDraft(guess: guess).layout)
        #expect(checked == guess.layout && checked == asked.readings.first?.layout)
        let saved = try await take(attempt(file, ImportChoice(layout: checked)), phone)
        #expect(!saved.asks && saved.added == 2)
        #expect(try await phone.ledger.layouts() == [checked])
        #expect(try await phone.ledger.payments().map(\.amount).sorted() == (kind == 0 ? ["-12.00", "-12.50"] : ["-13.00", "-6.20"]))
        #expect(try await take(attempt(file), phone).already == 2, "the next file asks nothing")
    }

    @Test func aFormatIsSentWithoutThePersonsCurrency() async throws {
        let phone = try await PhoneTest.backend()
        let result = try await take(attempt(Self.open, ImportChoice(rows: "SEK", layout: Self.german)), phone)
        #expect(try await phone.ledger.layouts().first?.currency == "SEK")
        #expect(result.bankFormat?.layout.currency == nil && result.bankFormat?.layout.columns == Self.german.columns)
    }

    // MARK: what a question knows

    @Test func theQuestionCountsTheWholeFile() async throws {
        let phone = try await PhoneTest.backend()
        try await phone.saveLayout(Self.labelled)
        let rows = (1...40).map { "0\($0 % 9 + 1).10.2025;Fiktiv Laden \($0);Einkauf;-\($0),00;\($0 < 6 ? "" : $0 == 6 ? "SEK" : "EUR")" }
        let asked = try await take(attempt(Self.table(rows, header: "Datum;Name;Zweck;Betrag;Währung")), phone)
        let question = try #require(asked.question)
        #expect(question.codes == ["EUR": 39, "SEK": 1] && question.payments == 40 && question.outside(.euro) == 1)
        #expect(question.preview.count == 5 && question.preview.allSatisfy { $0.currency == "EUR" })
        #expect(question.check.proposedRows == 5)
    }

    @Test func theCountsOfOtherCurrenciesReachTheResult() {
        var result = PhoneImportResult(name: "a.csv")
        result.record(AddedPayments(accountName: "Fictional Bank", keptOtherCurrency: 3, sameDayOtherCurrency: 2, changedAmount: 1),
                      account: "bank:fictional")
        #expect(result.keptOtherCurrency == 3 && result.sameDayOtherCurrency == 2 && result.changedAmount == 1)
    }

    // MARK: the column check changes only what the person changed

    private func guess(_ layout: CsvLayout) -> LayoutGuess {
        LayoutGuess(layout: layout, confidence: 0.7, unsure: [], missing: [], separator: layout.separator, header: layout.header,
                    headerRow: 0, columns: layout.header.indices.map {
                        ColumnInfo(index: $0, header: layout.header[$0], kind: "text", samples: [])
                    }, preview: [])
    }

    private static let rich = english(["Currency", "Fee", "Extra", "Payer", "Payee", "Status", "Balance", "Balance currency"]) {
        $0.profile = "fictional"
        $0.columns.currency = 4
        $0.columns.fees = [5]
        $0.columns.addAmounts = [6]
        $0.columns.payer = 7
        $0.columns.payee = 8
        $0.columns.status = 9
        $0.columns.balance = 10
        // In the bank's own order, one column twice.
        $0.columns.text = [2, 1]
        $0.keepStatus = ["booked"]
        $0.currencyByAmount = ["3": 4, "10": 11]
        $0.currencyColumnConfirmed = true
        $0.commaGrouping = "currency"
    }

    @Test func anUntouchedCheckGivesTheEnginesLayout() {
        #expect(LayoutDraft(guess: guess(Self.rich)).layout == Self.rich)
    }

    @Test func aPickedNameWinsOverPayerAndPayee() {
        var draft = LayoutDraft(guess: guess(Self.rich))
        draft.choose(.counterparty, column: 8)
        var expected = Self.rich
        expected.columns.counterparty = [8]
        expected.columns.payer = nil
        expected.columns.payee = nil
        #expect(draft.layout == expected)
    }

    @Test func aColumnGivenAnotherMeaningLosesItsOldOne() {
        var draft = LayoutDraft(guess: guess(Self.rich))
        draft.choose(.reference, column: 5)
        var expected = Self.rich
        expected.columns.reference = 5
        expected.columns.fees = nil
        #expect(draft.layout == expected)
    }

    @Test func aPickedCurrencyColumnIsConfirmedForThePayments() {
        var draft = LayoutDraft(guess: guess(Self.rich))
        draft.choose(.currency, column: 11)
        var expected = Self.rich
        expected.columns.currency = 11
        expected.currencyByAmount = ["10": 11]
        #expect(draft.layout == expected)
    }

    /// "Two columns" and back to one: the column that marks money in and out still counts, so the payments read as before.
    @Test func theMarkComesBackWithTheOneAmountColumn() async throws {
        let marked = Self.english(["Mark", "Paid in"]) { $0.columns.sign = 4 }
        let file = Self.table(["2025-10-01;Fictional Shop;One;12.34;S;", "2025-10-02;Fictional Shop;Two;4.56;H;"], header: marked.header.joined(separator: ";"))
        let engine = try AresiumEngine.bundled()
        var draft = LayoutDraft(guess: guess(marked))
        draft.useTwoAmountColumns()
        draft.choose(.credit, column: 5)
        #expect(draft.layout?.columns.debit == 3 && draft.layout?.columns.credit == 5 && draft.layout?.columns.sign == nil)
        draft.choose(.amount, column: 3)
        #expect(draft.layout == marked)
        let read = try await engine.readBankFile(file.data, layouts: [try #require(draft.layout)])
        #expect(read.transactions.map(\.amount) == ["-12.34", "4.56"])
    }

    /// Reversed signs belong to one amount column. Money out and money in read as they are called, and back in one column the signs
    /// are reversed as before.
    @Test func twoAmountColumnsAreNeverReversed() async throws {
        let reversed = Self.english(["Paid in"]) { $0.invertSign = true }
        let file = Self.table(["2025-10-01;Fictional Shop;One;12.34;", "2025-10-02;Fictional Shop;Two;;4.56"], header: reversed.header.joined(separator: ";"))
        var draft = LayoutDraft(guess: guess(reversed))
        draft.useTwoAmountColumns()
        draft.choose(.credit, column: 4)
        let read = try await AresiumEngine.bundled().readBankFile(file.data, layouts: [try #require(draft.layout)])
        #expect(read.transactions.map(\.amount) == ["-12.34", "4.56"])
        draft.choose(.amount, column: 3)
        #expect(draft.layout == reversed)
    }

    /// The labels inside a bank's text say nothing about another column.
    @Test func anotherTextColumnHasNoLabels() {
        let labelled = Self.english(["Details"]) { $0.labelledText = .init(labels: ["Ref"], counterparty: [], text: ["Ref"]) }
        var draft = LayoutDraft(guess: guess(labelled))
        draft.choose(.counterparty, column: 4)
        #expect(draft.layout?.labelledText == labelled.labelledText)
        draft.choose(.text, column: 1)
        #expect(draft.layout?.labelledText == nil)
        draft.choose(.text, column: 2)
        #expect(draft.layout?.labelledText == labelled.labelledText)
    }

    @Test func anotherNumberFormatKeepsTheIdsFormat() async throws {
        var draft = LayoutDraft(guess: guess(Self.rich))
        draft.numberFormat = "de"
        var expected = Self.rich
        expected.numberFormat = "de"
        expected.commaGrouping = "currency"
        expected.idNumberFormat = "en"
        #expect(draft.layout == expected)

        // Nothing named a format before.
        var unnamed = guess(Self.rich)
        unnamed.layout = nil
        draft = LayoutDraft(guess: unnamed)
        draft.choose(.date, column: 0)
        draft.choose(.amount, column: 3)
        #expect(draft.layout?.numberFormat == "de" && draft.layout?.commaGrouping == nil)
        draft.numberFormat = "en"
        #expect(draft.layout?.numberFormat == "en" && draft.layout?.commaGrouping == "currency" && draft.layout?.idNumberFormat == nil)
    }

    /// A file whose commas read two ways isn't asked about again once the person named the format, whatever its payments
    /// show, and its payments keep their ids. `mixed`: one of them shows the other format.
    @Test(arguments: [true, false]) func aNumberFormatPickedByHandIsAskedOnce(mixed: Bool) async throws {
        let phone = try await PhoneTest.backend()
        let layout = Self.english(["Currency"]) { $0.columns.currency = 4; $0.numberFormat = "de" }
        try await phone.saveLayout(layout)
        let rows = ["2025-10-01;Fictional Shop;One;-1,200;EUR", "2025-10-03;Fictional Shop;Three;-2,500;EUR"]
        let file = Self.table(rows + (mixed ? ["2025-10-05;Fictional Shop;Two;-12,50;EUR"] : []), header: layout.header.joined(separator: ";"))
        let asked = try #require(try await take(attempt(file), phone).layoutGuess)
        #expect(asked.unsure == ["numberFormat"] && asked.layout?.numberFormat == (mixed ? "de" : "en"))
        var draft = LayoutDraft(guess: asked)
        draft.numberFormat = mixed ? "en" : "de"
        let saved = try await take(attempt(file, ImportChoice(layout: draft.layout)), phone)
        #expect(!saved.asks && saved.added == 2)
        let payments = try await phone.ledger.payments()
        #expect(payments.map(\.amount) == (mixed ? ["-1200.00", "-2500.00"] : ["-1.20", "-2.50"]))
        #expect(payments.map(\.externalId) == [0, 1].map { asked.preview[$0].externalId })
        let again = try await take(attempt(file), phone)
        #expect(!again.asks && again.already == 2, "the next file asks nothing")
    }

    /// The account's own currency is kept as it always was: the last payment's.
    @Test func aFileInSeveralCurrenciesNamesItsAccountsAsBefore() async throws {
        let engine = try AresiumEngine.bundled()
        for (codes, currency) in [(["EUR", "EUR", "USD"], "USD"), (["CHF", "CHF", "EUR"], "EUR"), (["USD", "USD"], "USD")] {
            let file = Self.bank(codes.enumerated().map { ("\($0 + 1),00", $1) })
            let before = try await engine.readBankFile(file.data, layouts: [])
            let read = try await engine.readBankFile(file.data, layouts: [], options: ReaderOptions(defaultCurrency: "EUR"))
            #expect(AccountKey.account(for: before).currency == currency && AccountKey.account(for: read).currency == currency)
        }
    }
}
