import Foundation
import Testing
@testable import Aresium

/// What a file is read with stays the same from its first reading to its saving, and it is saved only while the store
/// still adds up in what it did then. Nobody tells the waiting files about a change: no test here has a listener. Every
/// file is made up and read by the real engine.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ReadBasisTests {
    private typealias T = HomeTest
    private typealias Q = ImportQuestionTests
    private static let yen = HomeCurrency("JPY")!, francs = HomeCurrency("CHF")!
    private static let iban = "DE79000000000000000002"

    @MainActor private struct Setup {
        let phone: PhoneBackend
        let imports: ImportStore

        func give(_ files: [ImportFile]) async {
            imports.debugImport(files)
            await imports.importAndWait()
        }

        /// The window of the first file that waits.
        func window() throws -> FileCheckModel {
            FileCheckModel(asked: try #require(imports.layoutQueue.first), phone: phone, imports: imports)
        }

        /// The person confirms the first file that waits, in this currency.
        func confirm(_ code: String) async throws {
            imports.confirmed(try #require(imports.layoutQueue.first), choice: ImportChoice(rows: code))
            await imports.importAndWait()
        }
    }

    /// `home`: what the store adds up in already; nil: nothing has decided it.
    private func setup(home: HomeCurrency? = nil, layouts: [CsvLayout] = []) async throws -> Setup {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        if let home { _ = try await phone.setHomeCurrency(home) }
        for layout in layouts { try await phone.saveLayout(layout) }
        let dashboard = DashboardStore(phone: phone, showsCurrency: false)
        let imports = ImportStore(dashboard: dashboard, background: PhoneActivity(), bannerScheduler: ImportTestTimer().schedule)
        dashboard.onHomeSettled = nil
        return Setup(phone: phone, imports: imports)
    }

    /// The same table with the name and the payment text the other way round, as another file's answer would save it.
    private static func swapped(_ layout: CsvLayout) -> CsvLayout {
        var layout = layout
        (layout.columns.counterparty, layout.columns.text) = (layout.columns.text, layout.columns.counterparty)
        return layout
    }

    // MARK: the save

    @Test func aFileIsStoredOnlyWhileTheStoreAddsUpInTheSame() async throws {
        try await T.open {
            let phone = try await PhoneTest.backend(), other = try await PhoneTest.backend()
            let ledger = phone.ledger, new = other.ledger, file = T.file([T.row("first", "EUR")])
            let undecided = try await ledger.readBasis()
            #expect(undecided.layouts.list.isEmpty && undecided.home == nil && undecided.counted == T.pounds)
            _ = try await ledger.setHomeCurrency(T.dollars)
            await #expect(throws: LedgerError.homeChanged(T.dollars)) {
                try await ledger.add(file, account: T.account, fileName: "a.csv", home: .euro, expecting: undecided, saving: Q.german)
            }
            #expect(try await ledger.payments().isEmpty)
            #expect(try await ledger.importRecords().isEmpty)
            #expect(try await ledger.layouts().isEmpty)
            #expect(try await ledger.settingsForTest() == ["USD"])
            let decided = try await ledger.readBasis()
            #expect(decided.home == T.dollars && decided.counted == T.dollars)
            #expect(try await ledger.add(file, account: T.account, fileName: "a.csv", home: .euro, expecting: decided).added == 1)

            await #expect(throws: LedgerError.homeChanged(T.pounds)) {
                try await new.add(file, account: T.account, fileName: "a.csv", home: .euro, expecting: decided)
            }
            #expect(try await new.settingsForTest().isEmpty)
            #expect(try await new.add(file, account: T.account, fileName: "a.csv", home: .euro, expecting: undecided).added == 1)
            #expect(try await new.settingsForTest() == ["EUR"], "undecided still: the file decides it")
        }
    }

    // MARK: the same reading

    enum Kind: CaseIterable { case savedLayout, bank, camt, mt940, twoTables, statementAndTable }

    private static func table(accountFirst: Bool) -> CsvLayout {
        accountFirst
            ? CsvLayout(separator: ";", header: ["Konto", "Datum", "Name", "Zweck", "Betrag"], dateFormat: "DD.MM.YYYY",
                        numberFormat: "de", columns: .init(date: 1, amount: 4, counterparty: [2], text: [3], accountIban: 0))
            : CsvLayout(separator: ";", header: ["Datum", "Name", "Zweck", "Betrag", "Konto"], dateFormat: "DD.MM.YYYY",
                        numberFormat: "de", columns: .init(date: 0, amount: 3, counterparty: [1], text: [2], accountIban: 4))
    }
    private static let one = Q.table(["\(iban);03.10.2025;Fiktiv Laden;Eins;-12,00", "\(iban);04.10.2025;Fiktiv Kiosk;Zwei;-3,50"],
                                     header: "Konto;Datum;Name;Zweck;Betrag")
    private static let two = Q.table(["05.10.2025;Fiktiv Laden;Drei;-13,00;\(iban)", "06.10.2025;Fiktiv Kiosk;Vier;-4,50;\(iban)"],
                                     header: "Datum;Name;Zweck;Betrag;Konto")

    /// While a file waits, another one's answers save other layouts for its tables, and the store adds up in yen for a while:
    /// it reads as at first, and is stored as it was shown.
    @Test(arguments: Kind.allCases) func whatWasShownIsWhatIsSaved(_ kind: Kind) async throws {
        // A recognised bank's table, read with a layout of the person's own.
        let ownForBank = CsvLayout(separator: ";", header: ["IBAN Auftragskonto", "Buchungstag", "Valutadatum",
                                                            "Name Zahlungsbeteiligter", "Buchungstext", "Verwendungszweck",
                                                            "Betrag", "Währung", "Soll/Haben", "Saldo nach Buchung"],
                                   dateFormat: "DD.MM.YYYY", numberFormat: "de",
                                   columns: .init(date: 1, amount: 6, counterparty: [5], text: [3], currency: 7))
        let layouts = [Q.german, Self.table(accountFirst: true), Self.table(accountFirst: false)]
        let file = switch kind {
        // In yen "1,200" would be unclear.
        case .savedLayout: Q.table(["01.10.2025;Fiktiv Laden;Eins;-1,200", "02.10.2025;Fiktiv Kiosk;Zwei;-3,50"])
        case .bank: Q.bank([("12,00", ""), ("13,00", "EUR")])
        case .camt: Q.camt([("A", nil), ("B", "SEK")])
        case .mt940: Q.mt940
        case .twoTables: Self.zip([("a.csv", Self.one.data), ("b.csv", Self.two.data)])
        case .statementAndTable: Self.zip([("a.xml", Q.camt([("A", nil)]).data), ("b.csv", Self.two.data)])
        }
        let phone = try await setup(home: .euro, layouts: layouts).phone
        var attempt = ImportAttempt(file: file)
        let asked = try #require(try await phone.importFiles(attempts: [attempt]).first)
        let question = try #require(asked.currencyQuestion)
        attempt.basis = asked.basis

        let newer = layouts.map(Self.swapped) + [ownForBank]
        for layout in newer { try await phone.saveLayout(layout) }
        _ = try await phone.setHomeCurrency(Self.yen)
        #expect(try await phone.answer(for: attempt, assuming: nil, layout: nil) == .question(question))

        _ = try await phone.setHomeCurrency(.euro)
        attempt.choice.rows = question.openCode
        let saved = try #require(try await phone.importFiles(attempts: [attempt]).first)
        #expect(!saved.asks && !saved.failed && saved.added == question.payments && saved.accountID == asked.askedAccount?.id)
        let stored = try await phone.ledger.payments().map { [$0.bookingDate, $0.amount, $0.currency, $0.counterparty ?? "", $0.text] }
        #expect(Set(stored) == Set(question.preview.map { [$0.day, $0.amount, $0.currency, $0.counterparty ?? "", $0.description] }))
        #expect(Set(try await phone.ledger.layouts().map { "\($0)" }) == Set(newer.map { "\($0)" }), "the newer ones stay")
    }

    // MARK: no events

    enum Writer: CaseIterable { case restore, cash, receipt, settings }

    /// The store's home currency is decided while a file waits, and nobody tells the file.
    @Test(arguments: Writer.allCases) func aYesAfterAChangeIsAskedAgain(_ writer: Writer) async throws {
        try await T.open {
            let s = try await setup()
            await s.give([Q.camt([("A", nil)])])
            #expect(s.imports.currencyRequest?.question.home == .decided(T.pounds))
            let home = switch writer {
            case .restore, .settings: T.dollars
            case .cash, .receipt: T.pounds
            }
            switch writer {
            case .restore:
                let other = try await PhoneTest.backend()
                _ = try await other.ledger.add(T.file([T.row("own", "USD")]), account: T.account, fileName: "own.csv", home: home)
                try await s.phone.restore(try await other.export().encoded())
            case .cash:
                let entry = CashEntryModel(phone: s.phone, today: ReceiptDay.date(T.day)!)
                await entry.load()
                entry.amountText = "7.00"
                _ = try #require(await entry.save())
            case .receipt:
                let check = ReceiptCheckModel(reading: .nothing(in: T.pounds), phone: s.phone, home: T.pounds, language: .english)
                await check.load()
                (check.totalText, check.method) = ("12.30", .cash)
                check.date = try #require(ReceiptDay.date("2025-10-20"))
                _ = try #require(await check.save())
            case .settings: _ = try await s.phone.setHomeCurrency(home)
            }
            #expect(try await s.phone.ledger.homeCurrency() == home)
            let before = try await s.phone.ledger.payments().count, records = try await s.phone.ledger.importRecords().count

            try await s.confirm("SEK")
            #expect(try await s.phone.ledger.payments().count == before)
            #expect(try await s.phone.ledger.importRecords().count == records && !s.imports.canRetry)
            #expect(s.imports.layoutQueue.count == 1)
            let question = try #require(s.imports.currencyRequest?.question)
            #expect(question.home == nil && question.counted == home && question.openCode == "SEK", "the answer is the proposal")
            let window = try s.window()
            #expect(window.homeChange == "Aresium now adds up in \(home.code). Please check this file again.")
            #expect(await window.appeared())
            #expect(window.currency.rows == "SEK" && window.payments.map(\.currency) == ["SEK"])
            #expect(await window.yes())
            await s.imports.importAndWait()
            #expect(s.imports.layoutQueue.isEmpty && !s.imports.canRetry)
            #expect(try await s.phone.ledger.payments().count { $0.currency == "SEK" } == 1)
            #expect(try await s.phone.ledger.homeCurrency() == home)
        }
    }

    @Test func theLineOnTopIsInTheAppsLanguage() {
        #expect(ImportWording.homeChanged(to: T.dollars, language: .english)
                == "Aresium now adds up in USD. Please check this file again.")
        #expect(ImportWording.homeChanged(to: T.dollars, language: .german)
                == "Aresium rechnet jetzt in USD. Bitte prüfe diese Datei noch einmal.")
    }

    // MARK: a change while files are read

    @Test func aChangeWhileFilesAreReadReachesEachOfThem() async throws {
        let s = try await setup(home: .euro, layouts: [Q.german])
        let phone = s.phone
        phone.beforeStore = { [unowned phone] in
            phone.beforeStore = nil
            _ = try await phone.setHomeCurrency(T.dollars)
        }
        await s.give([Q.open, Q.bank([("2,00", "EUR")])])
        #expect(try await phone.ledger.payments().map(\.homeAtImport) == ["USD"], "read once more, and stored")
        #expect(!s.imports.canRetry)
        // The other one had asked before: it says what it was read with.
        let request = try #require(s.imports.currencyRequest)
        let basis = try #require(request.attempt.basis)
        #expect(basis.layouts.list == [Q.german] && basis.home == .euro && basis.counted == .euro)
        #expect(request.question.openCode == "EUR" && request.question.counted == .euro)
        #expect(try await s.window().appeared() == false)
        await s.imports.importAndWait()
        #expect(s.imports.currencyRequest?.question.openCode == "USD" && s.imports.currencyRequest?.question.counted == T.dollars)
    }

    /// Two changes, each just before the file would be stored.
    @Test func aSecondChangeInTheSameMomentLeavesTheFileForRetry() async throws {
        let s = try await setup(home: .euro)
        let phone = s.phone
        var homes = [T.dollars, T.pounds]
        phone.beforeStore = { [unowned phone] in
            if !homes.isEmpty { _ = try await phone.setHomeCurrency(homes.removeFirst()) }
        }
        await s.give([Q.bank([("2,00", "EUR")], name: "a.csv")])
        #expect(try await phone.ledger.payments().isEmpty)
        #expect(s.imports.canRetry && s.imports.layoutQueue.isEmpty)
        #expect(s.imports.banner?.files == ["a.csv: Aresium now adds up in GBP. Please check this file again."])
        await s.imports.importAndWait()
        #expect(try await phone.ledger.payments().count == 1 && !s.imports.canRetry)
    }

    // MARK: the window comes on screen

    @Test func aWindowOfAnOlderReadingHasItsFileReadAgain() async throws {
        try await T.open {
            let s = try await setup()
            await s.give([Q.camt([("A", nil)]), Q.bank([("2,00", "CHF")])])
            let asked = try #require(s.imports.layoutQueue.first)
            #expect(s.imports.currencyRequest?.question.openCode == "GBP" && s.imports.waitingCount == 1)
            _ = try await s.phone.setHomeCurrency(Self.francs)
            let window = try s.window()
            #expect(await window.appeared() == false)
            #expect(s.imports.layoutQueue.isEmpty)
            #expect(await window.yes() == false, "it is on its way out")
            await s.imports.importAndWait()
            #expect(s.imports.layoutQueue.count == 1 && s.imports.layoutQueue.first?.id != asked.id)
            #expect(s.imports.currencyRequest?.question.openCode == "CHF")
            #expect(try s.window().homeChange == nil, "nothing was answered yet")
            #expect(s.imports.waitingCount == 0, "the other file no longer waits")
            #expect(try await s.phone.ledger.payments().map(\.currency) == ["CHF"])
        }
    }

    @Test func aWindowWhoseReadingStillHoldsStays() async throws {
        try await T.open {
            let s = try await setup()
            await s.give([Q.camt([("A", nil)]), Q.bank([("2,00", "CHF")])])
            let asked = try #require(s.imports.layoutQueue.first)
            #expect(try await s.window().appeared())
            // An empty backup decides nothing, so the question still holds the other file.
            try await s.phone.restore(try await PhoneTest.backend().export().encoded())
            #expect(try await s.window().appeared())
            await s.imports.pendingImportsFinished()
            #expect(s.imports.layoutQueue.map(\.id) == [asked.id] && s.imports.waitingCount == 1)
        }
    }

    // MARK: Retry

    /// The import is interrupted after the answer; meanwhile another file saves another layout for the same table.
    @Test(arguments: [false, true]) func retryKeepsTheReadingAndTheAnswer(homeChanges: Bool) async throws {
        let s = try await setup(home: .euro, layouts: [Q.german]), work = PhoneWork(s.phone)
        await s.give([Q.open])
        work.intercept[.importFiles] = { throw CancellationError() }
        s.imports.confirmed(try #require(s.imports.layoutQueue.first), choice: ImportChoice(rows: "SEK"))
        await s.imports.pendingImportsFinished()
        #expect(s.imports.canRetry && s.imports.layoutQueue.isEmpty)
        try await s.phone.saveLayout(Self.swapped(Q.german))
        if homeChanges { _ = try await s.phone.setHomeCurrency(T.dollars) }
        await s.imports.importAndWait()
        #expect(work.count(.importFiles) == 3)
        if homeChanges {
            #expect(try await s.phone.ledger.payments().isEmpty)
            let request = try #require(s.imports.currencyRequest)
            #expect(request.attempt.changed && request.question.openCode == "SEK" && request.question.counted == T.dollars)
        } else {
            #expect(s.imports.layoutQueue.isEmpty)
            #expect(try await s.phone.ledger.payments().compactMap(\.counterparty).sorted() == ["Fiktiv Kiosk", "Fiktiv Laden"])
            #expect(try await s.phone.ledger.payments().allSatisfy { $0.currency == "SEK" })
        }
    }

    /// The newer layout of the same table reads a currency on every row, so with it nothing would be open any more: the
    /// file still asks about the payments the person answered for. `twice`: once more while its window waits.
    @Test(arguments: [false, true]) func anAnswerBelongsToItsReading(twice: Bool) async throws {
        var layout = Q.german
        layout.header.append("Kennung")
        var newer = layout
        newer.columns.currency = 4
        let s = try await setup(home: .euro, layouts: [layout]), work = PhoneWork(s.phone)
        await s.give([Q.table(["01.10.2025;Fiktiv Laden;Eins;-12,00;NOK", "02.10.2025;Fiktiv Kiosk;Zwei;-3,50;NOK"],
                              header: "Datum;Name;Zweck;Betrag;Kennung")])
        #expect(s.imports.currencyRequest?.question.codes == ["EUR": 2])
        work.intercept[.importFiles] = { throw CancellationError() }
        s.imports.confirmed(try #require(s.imports.layoutQueue.first), choice: ImportChoice(rows: "SEK"))
        await s.imports.pendingImportsFinished()
        #expect(s.imports.canRetry && work.count(.importFiles) == 2)
        try await s.phone.saveLayout(newer)

        var homes = [T.dollars]
        if twice { homes.append(T.pounds) }
        for (index, home) in homes.enumerated() {
            _ = try await s.phone.setHomeCurrency(home)
            if index > 0 { #expect(try await s.window().appeared() == false) }
            await s.imports.importAndWait()
            #expect(try await s.phone.ledger.payments().isEmpty)
            let request = try #require(s.imports.currencyRequest)
            #expect(request.attempt.changed && request.question.codes == ["SEK": 2] && request.question.counted == home)
        }
        try await s.confirm("SEK")
        #expect(s.imports.layoutQueue.isEmpty)
        #expect(try await s.phone.ledger.payments().map(\.currency) == ["SEK", "SEK"])
        #expect(try await s.phone.ledger.layouts() == [newer])
    }

    /// Nobody answered yet, and a newer layout finds another account in the same table: the payments go there.
    @Test func aFileNobodyAnsweredForgetsTheAccountOfItsFirstReading() async throws {
        let other = "DE95000000000000000005"
        var layout = Q.german
        layout.header += ["Konto", "Zielkonto"]
        layout.columns.accountIban = 4
        var newer = layout
        newer.columns.accountIban = 5
        let s = try await setup(home: .euro, layouts: [layout])
        await s.give([Q.table(["01.10.2025;Fiktiv Laden;Eins;-12,00;\(Self.iban);\(other)",
                               "02.10.2025;Fiktiv Kiosk;Zwei;-3,50;\(Self.iban);\(other)"],
                              header: "Datum;Name;Zweck;Betrag;Konto;Zielkonto")])
        #expect(s.imports.currencyRequest?.attempt.choice.account?.iban == Self.iban)
        try await s.phone.saveLayout(newer)
        _ = try await s.phone.setHomeCurrency(T.dollars)
        #expect(try await s.window().appeared() == false)
        await s.imports.pendingImportsFinished()
        #expect(s.imports.currencyRequest?.attempt.choice.account?.iban == other)
        try await s.confirm("USD")
        #expect(try await s.phone.ledger.payments().count == 2)
        #expect(try await s.phone.ledger.accounts().map(\.iban) == [other])
    }

    // MARK: what is saved for the bank's next files

    private static let second = Q.table(["05.10.2025;Fiktiv Markt;Drei;-13,00"], name: "second.csv")
    private static let third = Q.table(["09.10.2025;Fiktiv Werke;Fuenf;-14,00"], name: "third.csv")

    private static func proposing(_ code: String, _ layout: CsvLayout) -> CsvLayout {
        var layout = layout
        layout.currency = code
        return layout
    }

    /// The person confirms the columns of the first file that waits, and the import is interrupted before it is stored.
    private func confirmInterrupted(_ layout: CsvLayout, _ code: String = "EUR", in s: Setup, _ work: PhoneWork) async throws {
        work.intercept[.importFiles] = { throw CancellationError() }
        s.imports.confirmed(try #require(s.imports.layoutQueue.first), choice: ImportChoice(rows: code, layout: layout))
        await s.imports.pendingImportsFinished()
        #expect(work.intercept.isEmpty && s.imports.canRetry)
    }

    /// Both files waited for their columns. The first one's answer is interrupted and saved on Retry, or the second one's.
    @Test(arguments: [(false, true), (true, true), (false, false), (true, false)])
    func onlyColumnsNobodyDisagreedAboutAreKept(isSecondInterrupted: Bool, disagree: Bool) async throws {
        let s = try await setup(home: .euro), work = PhoneWork(s.phone)
        await s.give([Q.open, Self.second])
        #expect(s.imports.layoutQueue.count == 2 && s.imports.layoutRequest != nil)
        let answers = [Q.german, disagree ? Self.swapped(Q.german) : Q.german]
        @MainActor func confirm(_ layout: CsvLayout) async throws {
            s.imports.confirmed(try #require(s.imports.layoutQueue.first), choice: ImportChoice(rows: "EUR", layout: layout))
            await s.imports.pendingImportsFinished()
        }
        if isSecondInterrupted {
            try await confirm(answers[0])
            try await confirmInterrupted(answers[1], in: s, work)
        } else {
            try await confirmInterrupted(answers[0], in: s, work)
            try await confirm(answers[1])
        }
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("EUR", answers[isSecondInterrupted ? 0 : 1])])
        await s.imports.importAndWait()
        #expect(!s.imports.canRetry && s.imports.layoutQueue.isEmpty)
        #expect(Set(try await s.phone.ledger.payments().compactMap(\.counterparty))
                == ["Fiktiv Laden", "Fiktiv Kiosk", disagree ? "Drei" : "Fiktiv Markt"], "each as it was confirmed")
        #expect(try await s.phone.ledger.layouts() == (disagree ? [] : [Self.proposing("EUR", Q.german)]))
        await s.give([Self.third])
        #expect((s.imports.layoutRequest != nil) == disagree && (s.imports.currencyRequest != nil) == !disagree)
    }

    /// Three files of a new bank: the answers to the first two disagreed, so nothing is saved, as when they were read. The
    /// third one's answer, right or wrong, started from there too and isn't kept: the next file asks, and that answer is.
    /// `queued`: the last two are answered while the first is imported; else the first is interrupted and comes last.
    @Test(arguments: [false, true]) func anOldAnswerDoesNotFillTheEmptyPlace(queued: Bool) async throws {
        let s = try await setup(home: .euro), work = PhoneWork(s.phone), other = Self.swapped(Q.german)
        await s.give([Q.open, Self.second, Self.third])
        let waiting = s.imports.layoutQueue
        try #require(waiting.count == 3)
        if queued {
            let entered = TestSignal(), resume = TestSignal()
            work.intercept[.importFiles] = { entered.send(); await resume.wait() }
            s.imports.confirmed(waiting[0], choice: ImportChoice(rows: "EUR", layout: other))
            let importing = Task { await s.imports.pendingImportsFinished() }
            await entered.wait()
            s.imports.confirmed(waiting[2], choice: ImportChoice(rows: "EUR", layout: other))
            s.imports.confirmed(waiting[1], choice: ImportChoice(rows: "EUR", layout: Q.german))
            resume.send()
            await importing.value
        } else {
            try await confirmInterrupted(other, in: s, work)
            for (question, layout) in [(waiting[1], other), (waiting[2], Q.german)] {
                s.imports.confirmed(question, choice: ImportChoice(rows: "EUR", layout: layout))
                await s.imports.pendingImportsFinished()
            }
            #expect(try await s.phone.ledger.layouts().isEmpty && s.imports.canRetry)
        }
        await s.imports.importAndWait()
        #expect(!s.imports.canRetry && s.imports.layoutQueue.isEmpty)
        #expect(try await s.phone.ledger.payments().count == 4)
        #expect(try await s.phone.ledger.layouts().isEmpty)

        await s.give([Q.table(["12.10.2025;Fiktiv Hafen;Sechs;-15,00"], name: "fourth.csv")])
        s.imports.confirmed(.layout(try #require(s.imports.layoutRequest)), choice: ImportChoice(rows: "EUR", layout: Q.german))
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("EUR", Q.german)])
    }

    /// The engine reads both tables with either layout, so there is one for them.
    @Test(arguments: [false, true]) func twoSpellingsOfAHeaderAreOneTable(disagree: Bool) async throws {
        var loud = disagree ? Self.swapped(Q.german) : Q.german
        loud.header = ["DATUM", "Name", "Zweck ", "Betrag"]
        #expect(PhoneLedger.tableKey(loud) == PhoneLedger.tableKey(Q.german))
        let s = try await setup(home: .euro)
        await s.give([Q.open, Q.table(["05.10.2025;Fiktiv Markt;Drei;-13,00"], header: "DATUM;Name;Zweck ;Betrag", name: "second.csv")])
        for layout in [Q.german, loud] {
            s.imports.confirmed(try #require(s.imports.layoutQueue.first), choice: ImportChoice(rows: "EUR", layout: layout))
            await s.imports.importAndWait()
        }
        #expect(try await s.phone.ledger.payments().count == 3)
        #expect(try await s.phone.ledger.layouts() == (disagree ? [] : [Self.proposing("EUR", loud)]))
        await s.give([Self.third])
        #expect((s.imports.layoutRequest != nil) == disagree)
    }

    /// Two headings are the same here exactly when the engine reads a file with the one by a layout with the other.
    @Test func aTableIsRecognisedAsTheEngineDoesIt() async throws {
        let engine = try PhoneTest.engine(), base = Q.german.header
        func layout(_ heading: String) -> CsvLayout {
            var layout = Q.german
            layout.header = base + [heading]
            return layout
        }
        let headings = ["\u{130}\u{15F}lem", "i\u{15F}lem", "ilem", "lem", "Größe", "GROESSE", "Gro\u{308}\u{1E9E}e",
                        "Gr\u{F6}\u{331}\u{DF}e", "Betrag (€)", "BetragEUR", "Café", "Cafe\u{301}", "caf", "cafe",
                        "Hall\u{212A}", "hallk", "\u{2460}", "-", "", "\u{FEFF}", "\u{85}", "\u{A0}", "\u{2028} "]
        var same = 0
        for file in headings {
            let data = Q.table(["01.10.2025;Fiktiv Laden;Eins;-12,00;x", "02.10.2025;Fiktiv Kiosk;Zwei;-3,50;x"],
                               header: (base + [file]).joined(separator: ";")).data
            for saved in headings {
                // Without a heading that fits, it asks or finds no table.
                let read = try? await engine.readBankFile(data, layouts: [layout(saved)], options: ReaderOptions(defaultCurrency: "EUR"))
                let isRead = read.map { $0.needsLayout == nil } ?? false
                #expect((PhoneLedger.tableKey(layout(file)) == PhoneLedger.tableKey(layout(saved))) == isRead,
                        "\(file.debugDescription) and \(saved.debugDescription)")
                if isRead { same += 1 }
            }
        }
        #expect(same > headings.count, "some are spelled differently and read alike")
        var other = Q.german
        other.separator = ","
        #expect(PhoneLedger.tableKey(other) != PhoneLedger.tableKey(Q.german))
    }

    /// The store was opened again over the same data, as after a deletion that failed: the new ledger knows of no change.
    @Test func aReadingFromAnotherLedgerCountsAsChanged() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let first = try await PhoneTest.backend(storage: storage)
        _ = try await first.ledger.setHomeCurrency(.euro)
        let basis = try await first.ledger.readBasis()
        try await first.ledger.saveLayout(Self.swapped(Q.german))
        await first.ledger.end()
        let second = try await PhoneTest.backend(storage: storage)
        let added = try await second.ledger.add(T.file([T.row("first", "EUR")]), account: T.account, fileName: "a.csv",
                                                expecting: basis, saving: Q.german)
        #expect(added.added == 1)
        #expect(try await second.ledger.layouts().isEmpty, "the two disagree")
    }

    /// The saved layout is still the one the file was read with, so its other columns take that one's place.
    @Test func otherColumnsForAFileReadWithASavedLayoutReplaceIt() async throws {
        let s = try await setup(home: .euro, layouts: [Q.german]), other = Self.swapped(Q.german)
        await s.give([Q.open])
        s.imports.confirmed(try #require(s.imports.layoutQueue.first), choice: ImportChoice(rows: "EUR", layout: other))
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("EUR", other)])
    }

    @Test func theLastCurrencyOfTwoFilesReadTogetherIsProposedNext() async throws {
        let s = try await setup(home: .euro, layouts: [Q.german])
        await s.give([Q.open, Self.second])
        try await s.confirm("SEK")
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("SEK", Q.german)])
        try await s.confirm("NOK")
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("NOK", Q.german)])
        await s.give([Self.third])
        #expect(s.imports.currencyRequest?.question.openCode == "NOK")
    }

    @Test func confirmedColumnsAreKeptOnceThroughAChangeOfTheHome() async throws {
        let s = try await setup(home: .euro), work = PhoneWork(s.phone)
        await s.give([Q.open])
        try await confirmInterrupted(Self.swapped(Q.german), in: s, work)
        _ = try await s.phone.setHomeCurrency(T.dollars)
        await s.imports.importAndWait()
        #expect(s.imports.currencyRequest?.attempt.changed == true)
        #expect(try await s.phone.ledger.layouts().isEmpty)
        try await s.confirm("SEK")
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("SEK", Self.swapped(Q.german))])
        #expect(Set(try await s.phone.ledger.payments().compactMap(\.counterparty)) == ["Eins", "Zwei"])
    }

    /// The backup's layout for the same table reads it differently: the older answer doesn't take its place.
    @Test func anAnswerFromBeforeARestoreIsNotKeptOverTheBackups() async throws {
        let backup = try await PhoneTest.backend()
        _ = try await backup.ledger.add(T.file([T.row("own", "EUR")]), account: T.account, fileName: "own.csv", home: .euro)
        try await backup.saveLayout(Self.swapped(Q.german))
        let s = try await setup(), work = PhoneWork(s.phone)
        await s.give([Q.open])
        try await confirmInterrupted(Q.german, in: s, work)
        try await s.phone.restore(try await backup.export().encoded())
        await s.imports.importAndWait()
        #expect(s.imports.currencyRequest?.attempt.changed == true)
        #expect(try await s.phone.ledger.layouts() == [Self.swapped(Q.german)])
        try await s.confirm("EUR")
        #expect(try await s.phone.ledger.payments().count == 3)
        #expect(try await s.phone.ledger.layouts().isEmpty, "the next file asks")
    }

    @Test func theChosenCurrencyIsProposedNextUnlessTheLayoutIsNewer() async throws {
        let s = try await setup(home: .euro, layouts: [Q.german])
        await s.give([Q.open, Q.table(["05.10.2025;Fiktiv Laden;Drei;-13,00"], name: "second.csv")])
        #expect(s.imports.layoutQueue.count == 2)
        try await s.confirm("SEK")
        var proposing = Q.german
        proposing.currency = "SEK"
        #expect(try await s.phone.ledger.layouts() == [proposing])
        let newer = Self.swapped(Q.german)
        try await s.phone.saveLayout(newer)
        try await s.confirm("NOK")
        #expect(s.imports.layoutQueue.isEmpty)
        #expect(try await s.phone.ledger.payments().count { $0.currency == "NOK" } == 1)
        #expect(try await s.phone.ledger.layouts() == [newer])
    }

    // MARK: a ZIP

    /// The files, stored as they are.
    private static func zip(_ files: [(name: String, data: Data)]) -> ImportFile {
        func number(_ value: Int, _ bytes: Int) -> [UInt8] { (0..<bytes).map { UInt8(value >> (8 * $0) & 0xFF) } }
        func checksum(_ data: Data) -> UInt32 {
            var value = UInt32.max
            for byte in data {
                value ^= UInt32(byte)
                for _ in 0..<8 { value = value & 1 == 1 ? value >> 1 ^ 0xEDB8_8320 : value >> 1 }
            }
            return ~value
        }
        var archive = Data(), directory = Data()
        for (name, data) in files {
            // Version, flags, method, time and date, checksum, both sizes, the lengths of the name and of what follows it.
            var entry = number(20, 2) + number(0, 8)
            entry += number(Int(checksum(data)), 4) + number(data.count, 4) + number(data.count, 4)
            entry += number(name.utf8.count, 2) + number(0, 2)
            directory.append(contentsOf: number(0x0201_4B50, 4) + number(20, 2))
            directory.append(contentsOf: entry)
            directory.append(contentsOf: number(0, 10) + number(archive.count, 4))
            directory.append(contentsOf: name.utf8)
            archive.append(contentsOf: number(0x0403_4B50, 4))
            archive.append(contentsOf: entry)
            archive.append(contentsOf: name.utf8)
            archive.append(data)
        }
        var end = number(0x0605_4B50, 4) + number(0, 4)
        end += number(files.count, 2) + number(files.count, 2)
        end += number(directory.count, 4) + number(archive.count, 4) + number(0, 2)
        return ImportFile(name: "fiktiv.zip", data: archive + directory + Data(end))
    }
}
