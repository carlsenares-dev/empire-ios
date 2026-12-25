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

        /// A window of the file that asks.
        func window() throws -> FileCheckModel {
            FileCheckModel(asked: try #require(imports.question), phone: phone, imports: imports)
        }

        /// The person confirms the first file that waits, in this currency.
        func confirm(_ code: String) async throws {
            await imports.confirm(try #require(imports.question), ImportChoice(rows: code))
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
            #expect(undecided.layouts.isEmpty && undecided.home == nil && undecided.counted == T.pounds)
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
            await #expect(throws: LedgerError.readingOutdated, "it is another store") {
                try await new.add(file, account: T.account, fileName: "a.csv", home: .euro, expecting: undecided)
            }
            #expect(try await new.payments().isEmpty)
            let own = try await new.readBasis()
            #expect(try await new.add(file, account: T.account, fileName: "a.csv", home: .euro, expecting: own).added == 1)
            #expect(try await new.settingsForTest() == ["EUR"], "undecided still: the file decides it")
        }
    }

    // MARK: the same reading

    enum Kind: CaseIterable { case savedLayout, bank, camt, mt940, zippedTables, zippedStatements }

    private static func table(accountFirst: Bool) -> CsvLayout {
        accountFirst
            ? CsvLayout(separator: ";", header: ["Konto", "Datum", "Name", "Zweck", "Betrag"], dateFormat: "DD.MM.YYYY",
                        numberFormat: "de", columns: .init(date: 1, amount: 4, counterparty: [2], text: [3], accountIban: 0))
            : CsvLayout(separator: ";", header: ["Datum", "Name", "Zweck", "Betrag", "Konto"], dateFormat: "DD.MM.YYYY",
                        numberFormat: "de", columns: .init(date: 0, amount: 3, counterparty: [1], text: [2], accountIban: 4))
    }
    private static let one = Q.table(["\(iban);03.10.2025;Fiktiv Laden;Eins;-12,00", "\(iban);04.10.2025;Fiktiv Kiosk;Zwei;-3,50"],
                                     header: "Konto;Datum;Name;Zweck;Betrag")
    private static let two = Q.table(["\(iban);05.10.2025;Fiktiv Laden;Drei;-13,00", "\(iban);06.10.2025;Fiktiv Kiosk;Vier;-4,50"],
                                     header: "Konto;Datum;Name;Zweck;Betrag")

    /// While a file's window is open, other layouts are saved for its tables, and the store adds up in yen for a while. Its
    /// Yes writes nothing, and the window comes back with the file as it reads now. A statement has no tables, so nothing is
    /// different for it.
    @Test(arguments: Kind.allCases) func whatWasShownIsWhatIsSaved(_ kind: Kind) async throws {
        // A recognised bank's table, read with a layout of the person's own.
        let ownForBank = CsvLayout(separator: ";", header: ["IBAN Auftragskonto", "Buchungstag", "Valutadatum",
                                                            "Name Zahlungsbeteiligter", "Buchungstext", "Verwendungszweck",
                                                            "Betrag", "Währung", "Soll/Haben", "Saldo nach Buchung"],
                                   dateFormat: "DD.MM.YYYY", numberFormat: "de",
                                   columns: .init(date: 1, amount: 6, counterparty: [5], text: [3], currency: 7))
        let layouts = [Q.german, Self.table(accountFirst: true), Self.table(accountFirst: false)]
        let file = switch kind {
        case .savedLayout: Q.open
        case .bank: Q.bank([("12,00", ""), ("13,00", "EUR")])
        case .camt: Q.camt([("A", nil), ("B", "SEK")])
        case .mt940: Q.mt940
        case .zippedTables: ImportFile.zip([("a.csv", Self.one.data), ("b.csv", Self.two.data)])
        case .zippedStatements: ImportFile.zip([("a.xml", Q.camt([("A", nil)]).data), ("b.xml", Q.camt([("B", nil)]).data)])
        }
        let s = try await setup(home: .euro, layouts: layouts), phone = s.phone
        await s.give([file])
        var window = try s.window()
        #expect(window.payments.count == min(window.question?.payments ?? 0, FileCheckModel.shownPayments))

        let newer = layouts.map(Self.swapped) + [ownForBank]
        for layout in newer { try await phone.saveLayout(layout) }
        _ = try await phone.setHomeCurrency(Self.yen)
        _ = try await phone.setHomeCurrency(.euro)
        let before = try await phone.export(), hasTables = ![.camt, .mt940, .zippedStatements].contains(kind)
        #expect(await window.confirms())
        await s.imports.importAndWait()
        #expect((s.imports.question != nil) == hasTables && !s.imports.canRetry)
        if hasTables {
            #expect(try await phone.export() == before)
            window = try s.window()
            #expect(window.whatChanged != nil)
            if kind == .savedLayout {
                #expect(window.whatChanged == "The saved columns of this bank have changed. Please check this file again.")
                #expect(window.payments.map(\.counterparty) == ["Eins", "Zwei"])
            }
            #expect(await window.confirms())
            await s.imports.importAndWait()
        }
        let question = try #require(window.question)
        #expect(s.imports.question == nil && s.imports.banner?.results.first?.added == question.payments)
        let stored = try await phone.ledger.payments().map { [$0.bookingDate, $0.amount, $0.currency, $0.counterparty ?? "", $0.text] }
        #expect(Set(stored) == Set(question.preview.map { [$0.day, $0.amount, $0.currency, $0.counterparty ?? "", $0.description] }))
        let kept = try await phone.ledger.layouts().map { "\($0.withoutChosenCurrency)" }
        #expect(Set(kept) == Set(newer.map { "\($0)" }), "the newer ones stay")
    }

    // MARK: no events

    enum Writer: CaseIterable { case restore, cash, receipt, settings }

    /// The store's home currency is decided while a file's window is open, and nobody tells the file. Where it is what the
    /// window showed, the Yes still holds.
    @Test(arguments: Writer.allCases) func aYesAfterAChangeIsAskedAgain(_ writer: Writer) async throws {
        try await T.open {
            let s = try await setup()
            await s.give([Q.camt([("A", nil)])])
            #expect(s.imports.currencyRequest?.question.home == .decided(T.pounds))
            let shown = try s.window()
            shown.changeRows(to: writer == .cash || writer == .receipt ? "GBP" : "SEK")
            await shown.settled()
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

            #expect(await shown.yes())
            await s.imports.importAndWait()
            if home == T.pounds {
                #expect(s.imports.question == nil && !s.imports.canRetry)
                #expect(try await s.phone.ledger.importRecords().count == records + 1)
                #expect(try await s.phone.ledger.payments().contains { $0.externalId == "A" && $0.currency == "GBP" })
                return
            }
            #expect(try await s.phone.ledger.payments().count == before)
            #expect(try await s.phone.ledger.importRecords().count == records && !s.imports.canRetry)
            #expect(s.imports.question != nil)
            let question = try #require(s.imports.currencyRequest?.question)
            #expect(question.home == nil && question.counted == home && question.openCode == "SEK", "the answer is the proposal")
            let window = try s.window()
            #expect(window.whatChanged == "Aresium now adds up in \(home.code). Please check this file again.")
            #expect(await window.appeared())
            #expect(window.currency.rows == "SEK" && window.payments.map(\.currency) == ["SEK"])
            #expect(await window.confirms())
            await s.imports.importAndWait()
            #expect(s.imports.question == nil && !s.imports.canRetry)
            #expect(try await s.phone.ledger.payments().count { $0.currency == "SEK" } == 1)
            #expect(try await s.phone.ledger.homeCurrency() == home)
        }
    }

    @Test func theLineOnTopIsInTheAppsLanguage() {
        #expect(ImportWording.changed(.home(T.dollars), language: .english)
                == "Aresium now adds up in USD. Please check this file again.")
        #expect(ImportWording.changed(.home(T.dollars), language: .german)
                == "Aresium rechnet jetzt in USD. Bitte prüfe diese Datei noch einmal.")
    }

    // MARK: a change while files are read

    @Test func aChangeWhileFilesAreReadReachesEachOfThem() async throws {
        let s = try await setup(home: .euro, layouts: [Q.german])
        let phone = s.phone
        phone.beforeStore = { [unowned phone] in
            phone.beforeStore = nil
            _ = try await phone.setHomeCurrency(Self.francs)
        }
        await s.give([Q.bank([("2,00", "EUR")]), Q.open])
        #expect(try await phone.ledger.payments().map(\.homeAtImport) == ["CHF"], "read once more, and stored")
        #expect(!s.imports.canRetry)
        let request = try #require(s.imports.currencyRequest)
        let basis = try #require(request.attempt.basis)
        #expect(basis.layouts == [Q.german] && basis.home == Self.francs && basis.counted == Self.francs)
        #expect(request.question.openCode == "CHF" && request.question.counted == Self.francs)
    }

    /// Two changes, each just before the file would be stored.
    @Test func aSecondChangeInTheSameMomentLeavesTheFileForRetry() async throws {
        let s = try await setup(home: .euro)
        let phone = s.phone
        var homes = [T.dollars, Self.francs]
        phone.beforeStore = { [unowned phone] in
            if !homes.isEmpty { _ = try await phone.setHomeCurrency(homes.removeFirst()) }
        }
        await s.give([Q.bank([("2,00", "EUR")], name: "a.csv")])
        #expect(try await phone.ledger.payments().isEmpty)
        #expect(s.imports.canRetry && s.imports.question == nil)
        #expect(s.imports.banner?.files == ["a.csv: Aresium now adds up in CHF. Please check this file again."])
        await s.imports.importAndWait()
        #expect(try await phone.ledger.payments().count == 1 && !s.imports.canRetry)
    }

    // MARK: the window comes on screen

    @Test func aWindowOfAnOlderReadingHasItsFileReadAgain() async throws {
        try await T.open {
            let s = try await setup()
            await s.give([Q.camt([("A", nil)]), Q.bank([("2,00", "CHF")])])
            let asked = try #require(s.imports.question)
            #expect(s.imports.currencyRequest?.question.openCode == "GBP" && s.imports.waitingCount == 1)
            _ = try await s.phone.setHomeCurrency(Self.francs)
            let window = try s.window()
            #expect(await window.appeared() == false)
            #expect(s.imports.question == nil)
            #expect(await window.yes() == false, "it is on its way out")
            await s.imports.importAndWait()
            #expect(s.imports.question != nil && s.imports.question?.id != asked.id)
            #expect(s.imports.currencyRequest?.question.openCode == "CHF")
            #expect(try s.window().whatChanged == nil, "nothing was answered yet")
            #expect(s.imports.waitingCount == 1, "the other file still waits for it")
            #expect(try await s.phone.ledger.payments().isEmpty)
        }
    }

    @Test func aWindowWhoseReadingStillHoldsStays() async throws {
        try await T.open {
            let s = try await setup()
            await s.give([Q.camt([("A", nil)]), Q.bank([("2,00", "CHF")])])
            let asked = try #require(s.imports.question)
            #expect(try await s.window().appeared())
            // An empty backup decides nothing, so the question still holds the other file.
            try await s.phone.restore(try await PhoneTest.backend().export().encoded())
            #expect(try await s.window().appeared())
            await s.imports.pendingImportsFinished()
            #expect(s.imports.question?.id == asked.id && s.imports.waitingCount == 1)
        }
    }

    // MARK: Retry

    /// The import is interrupted after the answer; meanwhile another layout is saved for the same table. The answer stays, and
    /// is asked about again.
    @Test(arguments: [false, true]) func retryKeepsTheAnswerAndShowsWhatIsDifferent(homeChanges: Bool) async throws {
        let s = try await setup(home: .euro, layouts: [Q.german]), work = PhoneWork(s.phone)
        await s.give([Q.open])
        work.intercept[.importFiles] = { throw CancellationError() }
        try await s.confirm("SEK")
        #expect(work.count(.importFiles) == 2 && s.imports.canRetry && s.imports.question == nil)
        try await s.phone.saveLayout(Self.swapped(Q.german))
        if homeChanges { _ = try await s.phone.setHomeCurrency(T.dollars) }
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.payments().isEmpty)
        let request = try #require(s.imports.currencyRequest)
        #expect(request.attempt.change == (homeChanges ? .home(T.dollars) : .columns))
        #expect(request.question.openCode == "SEK" && request.question.counted == (homeChanges ? T.dollars : .euro))
        try await s.confirm("SEK")
        #expect(s.imports.question == nil)
        #expect(try await s.phone.ledger.payments().compactMap(\.counterparty).sorted() == ["Eins", "Zwei"])
        #expect(try await s.phone.ledger.payments().allSatisfy { $0.currency == "SEK" })
    }

    /// The newer layout of the same table reads a currency on every row, so nothing is open any more: the file is shown as it
    /// reads now before it is saved, not in the currency the person answered.
    @Test func anAnswerBelongsToItsReading() async throws {
        var layout = Q.german
        layout.header.append("Kennung")
        var newer = layout
        newer.columns.currency = 4
        let s = try await setup(home: .euro, layouts: [layout]), work = PhoneWork(s.phone)
        await s.give([Q.table(["01.10.2025;Fiktiv Laden;Eins;-12,00;NOK", "02.10.2025;Fiktiv Kiosk;Zwei;-3,50;NOK"],
                              header: "Datum;Name;Zweck;Betrag;Kennung")])
        #expect(s.imports.currencyRequest?.question.codes == ["EUR": 2])
        work.intercept[.importFiles] = { throw CancellationError() }
        try await s.confirm("SEK")
        #expect(s.imports.canRetry && work.count(.importFiles) == 2)
        try await s.phone.saveLayout(newer)
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.payments().isEmpty)
        let window = try s.window()
        #expect(window.whatChanged != nil && window.question?.codes == ["NOK": 2] && window.currency.isEmpty)
        #expect(await window.confirms())
        await s.imports.importAndWait()
        #expect(s.imports.question == nil)
        #expect(try await s.phone.ledger.payments().map(\.currency) == ["NOK", "NOK"])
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
        await s.imports.confirm(try #require(s.imports.question), ImportChoice(rows: code, layout: layout))
        await s.imports.pendingImportsFinished()
        #expect(work.intercept.isEmpty && s.imports.canRetry)
    }

    /// What the window of the file that asks shows with these columns.
    private func shown(_ layout: CsvLayout, in s: Setup) async throws -> FileQuestion {
        guard let asked = s.imports.question, case let .question(question) = try await s.phone.answer(
            for: asked.attempt, with: ImportChoice(rows: "EUR", layout: layout))
        else { throw EngineError.invalidAnswer("no question") }
        return question
    }

    /// Two files of a new bank, confirmed alike or with other columns, the first or the second one interrupted and saved on
    /// Retry: the second one's window says how the first was read, and its columns are the ones that stay.
    @Test(arguments: [(false, true), (true, true), (false, false), (true, false)])
    func theLastFilesColumnsAreKept(isSecondInterrupted: Bool, disagree: Bool) async throws {
        let s = try await setup(home: .euro), work = PhoneWork(s.phone)
        await s.give([Q.open, Self.second])
        let answers = [Q.german, disagree ? Self.swapped(Q.german) : Q.german]
        #expect(try await shown(answers[0], in: s).earlier == nil)
        if isSecondInterrupted {
            await s.imports.confirm(try #require(s.imports.question), ImportChoice(rows: "EUR", layout: answers[0]))
        } else {
            try await confirmInterrupted(answers[0], in: s, work)
        }
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("EUR", answers[0])])
        let question = try await shown(answers[1], in: s)
        #expect(question.earlier == (disagree ? .name("Name") : nil) && question.stop == nil && question.content?.newCount == 1)
        if isSecondInterrupted {
            try await confirmInterrupted(answers[1], in: s, work)
        } else {
            await s.imports.confirm(try #require(s.imports.question), ImportChoice(rows: "EUR", layout: answers[1]))
        }
        await s.imports.importAndWait()
        #expect(!s.imports.canRetry && s.imports.question == nil)
        #expect(Set(try await s.phone.ledger.payments().compactMap(\.counterparty))
                == ["Fiktiv Laden", "Fiktiv Kiosk", disagree ? "Drei" : "Fiktiv Markt"], "each as it was confirmed")
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("EUR", answers[1])])
        await s.give([Self.third])
        #expect(s.imports.currencyRequest?.question.layout?.columns == answers[1].columns)
    }

    /// Three files of a new bank whose answers disagree: each window says how the ones before were read, and the last answer
    /// stays for the fourth, also when the first one had to be tried again.
    @Test func anOlderAnswerNeverReplacesTheLastOne() async throws {
        let s = try await setup(home: .euro), work = PhoneWork(s.phone), other = Self.swapped(Q.german)
        await s.give([Q.open, Self.second, Self.third])
        try await confirmInterrupted(other, in: s, work)
        #expect(try await s.phone.ledger.layouts().isEmpty)
        await s.imports.importAndWait()
        for (layout, earlier) in [(other, nil), (Q.german, EarlierReading.name("Zweck"))] {
            #expect(try await shown(layout, in: s).earlier == earlier)
            await s.imports.confirm(try #require(s.imports.question), ImportChoice(rows: "EUR", layout: layout))
            await s.imports.importAndWait()
            #expect(try await s.phone.ledger.layouts() == [Self.proposing("EUR", layout)])
        }
        #expect(!s.imports.canRetry && s.imports.question == nil)
        #expect(try await s.phone.ledger.payments().count == 4)
        await s.give([Q.table(["12.10.2025;Fiktiv Hafen;Sechs;-15,00"], name: "fourth.csv")])
        #expect(try await shown(Q.german, in: s).earlier == nil)
        try await s.confirm("EUR")
        #expect(try await s.phone.ledger.payments().contains { $0.counterparty == "Fiktiv Hafen" })
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("EUR", Q.german)])
    }

    /// The engine reads both tables with either layout, so there is one for them: the last file's columns, under the first
    /// file's headings while both read alike.
    @Test(arguments: [false, true]) func twoSpellingsOfAHeaderAreOneTable(otherColumns: Bool) async throws {
        var loud = otherColumns ? Self.swapped(Q.german) : Q.german
        loud.header = ["DATUM", "Name", "Zweck ", "Betrag"]
        #expect(PhoneLedger.tableKey(loud) == PhoneLedger.tableKey(Q.german))
        let s = try await setup(home: .euro)
        await s.give([Q.open, Q.table(["05.10.2025;Fiktiv Markt;Drei;-13,00"], header: "DATUM;Name;Zweck ;Betrag", name: "second.csv")])
        for layout in [Q.german, loud] {
            await s.imports.confirm(try #require(s.imports.question), ImportChoice(rows: "EUR", layout: layout))
            await s.imports.importAndWait()
        }
        #expect(try await s.phone.ledger.payments().count == 3)
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("EUR", otherColumns ? loud : Q.german)])
        await s.give([Self.third])
        #expect(s.imports.currencyRequest != nil)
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
        await #expect(throws: LedgerError.readingOutdated) {
            try await second.ledger.add(T.file([T.row("first", "EUR")]), account: T.account, fileName: "a.csv",
                                        expecting: basis, saving: Q.german)
        }
        #expect(try await second.ledger.payments().isEmpty)
        #expect(try await second.ledger.layouts() == [Self.swapped(Q.german)])
    }

    /// The saved layout is still the one the file was read with, so its other columns take that one's place.
    @Test func otherColumnsForAFileReadWithASavedLayoutReplaceIt() async throws {
        let s = try await setup(home: .euro, layouts: [Q.german]), other = Self.swapped(Q.german)
        await s.give([Q.open])
        await s.imports.confirm(try #require(s.imports.question), ImportChoice(rows: "EUR", layout: other))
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
        #expect(s.imports.currencyRequest?.attempt.change != nil)
        #expect(try await s.phone.ledger.layouts().isEmpty)
        try await s.confirm("SEK")
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("SEK", Self.swapped(Q.german))])
        #expect(Set(try await s.phone.ledger.payments().compactMap(\.counterparty)) == ["Eins", "Zwei"])
    }

    /// The backup's layout for the same table reads it differently: the older answer takes its place only once the person
    /// gave it again.
    @Test func anAnswerFromBeforeARestoreIsShownAgain() async throws {
        let backup = try await PhoneTest.backend()
        _ = try await backup.ledger.add(T.file([T.row("own", "EUR")]), account: T.account, fileName: "own.csv", home: .euro)
        try await backup.saveLayout(Self.swapped(Q.german))
        let s = try await setup(), work = PhoneWork(s.phone)
        await s.give([Q.open])
        try await confirmInterrupted(Q.german, in: s, work)
        try await s.phone.restore(try await backup.export().encoded())
        await s.imports.importAndWait()
        #expect(s.imports.currencyRequest?.attempt.change != nil)
        #expect(try await s.phone.ledger.layouts() == [Self.swapped(Q.german)])
        try await s.confirm("EUR")
        #expect(try await s.phone.ledger.payments().count == 3)
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("EUR", Q.german)])
    }

    @Test func theChosenCurrencyIsProposedNextAlsoWithANewerLayout() async throws {
        let s = try await setup(home: .euro, layouts: [Q.german])
        await s.give([Q.open, Self.second])
        try await s.confirm("SEK")
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("SEK", Q.german)])
        #expect(s.imports.currencyRequest?.question.openCode == "SEK")
        let newer = Self.swapped(Q.german)
        try await s.phone.saveLayout(newer)
        try await s.confirm("NOK")
        #expect(s.imports.currencyRequest?.question.openCode == "NOK", "it reads differently now, so it is shown first")
        try await s.confirm("NOK")
        #expect(s.imports.question == nil)
        #expect(try await s.phone.ledger.payments().count { $0.currency == "NOK" } == 1)
        #expect(try await s.phone.ledger.layouts() == [Self.proposing("NOK", newer)])
    }
}
