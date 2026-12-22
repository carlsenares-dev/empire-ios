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
            #expect(undecided == ReadBasis(home: nil, counted: T.pounds))
            _ = try await ledger.setHomeCurrency(T.dollars)
            await #expect(throws: LedgerError.homeChanged(T.dollars)) {
                try await ledger.add(file, account: T.account, fileName: "a.csv", home: .euro, expecting: undecided, saving: Q.german)
            }
            #expect(try await ledger.payments().isEmpty)
            #expect(try await ledger.importRecords().isEmpty)
            #expect(try await ledger.layouts().isEmpty)
            #expect(try await ledger.settingsForTest() == ["USD"])
            let decided = try await ledger.readBasis()
            #expect(decided == ReadBasis(home: T.dollars, counted: T.dollars))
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
        #expect(request.attempt.basis == ReadBasis(layouts: [Q.german], home: .euro, counted: .euro))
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

    // MARK: what is saved for the bank's next files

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
