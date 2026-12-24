import Foundation
import Testing
@testable import Aresium

/// The currency in the window for a file that asks: its line, Change, and what a new store adds up in. Every file here is
/// made up and read by the real engine.
@MainActor
struct FileCheckCurrencyTests {
    typealias T = HomeTest
    typealias Q = ImportQuestionTests

    @MainActor struct Setup {
        let phone: PhoneBackend
        let imports: ImportStore
        let model: FileCheckModel
    }

    /// Imports the file and opens the window for what it asks. `decided`: into a store that adds up in this already.
    private func window(_ file: ImportFile, layouts: [CsvLayout] = [], decided: HomeCurrency? = nil) async throws -> Setup {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        for layout in layouts { try await phone.saveLayout(layout) }
        if let decided {
            _ = try await phone.ledger.add(T.file([T.row("own", decided.code)]), account: T.account, fileName: "own.csv", home: decided)
        }
        let imports = ImportStore(dashboard: DashboardStore(phone: phone, showsCurrency: false), background: PhoneActivity(),
                                  bannerScheduler: ImportTestTimer().schedule)
        imports.debugImport([file])
        await imports.importAndWait()
        let asked = try #require(imports.question)
        let model = FileCheckModel(asked: asked, phone: phone, imports: imports)
        await model.settled()
        return Setup(phone: phone, imports: imports, model: model)
    }

    /// As the window shows it, every line in its order.
    private func shown(_ lines: CurrencyLines, _ language: AppLanguage = .english) -> [String] {
        let change = " · " + language.string("Change")
        return [lines.rows.map { FileCheckWording.amounts(in: $0, language: language) + change }].compactMap(\.self)
            + lines.details(language: language)
            + [lines.home.map { FileCheckWording.addUp(in: $0.code, language: language) + change }].compactMap(\.self)
    }

    /// An unknown bank's table with a currency column; the first row's cell is empty.
    private static let mixed = Q.table(["01.10.2025;Fiktiv Laden;Eins;-12,00;", "02.10.2025;Fiktiv Kiosk;Zwei;-3,50;SEK",
                                        "03.10.2025;Fiktiv Kiosk;Drei;-4,50;EUR", "04.10.2025;Fiktiv Kiosk;Vier;-5,50;SEK"],
                                       header: "Datum;Name;Zweck;Betrag;Währung")
    private static let stated = Q.table(["01.10.2025;Fiktiv Laden;Eins;-12,00;EUR", "02.10.2025;Fiktiv Kiosk;Zwei;-3,50;EUR"],
                                        header: "Datum;Name;Zweck;Betrag;Währung")

    // MARK: the line

    @Test func aFileWithoutACurrencyShowsOneLineAndNothingElse() async throws {
        for decided in [nil, HomeCurrency.euro] {
            let s = try await window(Q.open, decided: decided)
            #expect(s.model.step == .reading(0) && s.model.canConfirm)
            #expect(shown(s.model.currency) == ["Amounts in EUR · Change"])
            #expect(shown(s.model.currency, .german) == ["Beträge in EUR · Ändern"])
        }
    }

    @Test func aFileThatStatesEveryCurrencyShowsNoLine() async throws {
        let s = try await window(Self.stated)
        #expect(s.model.step == .reading(0) && s.model.currency.isEmpty && shown(s.model.currency).isEmpty)
        for _ in s.model.readings { s.model.no(); await s.model.settled() }
        #expect(try #require(s.model.columns).currency.isEmpty)
    }

    @Test func oneOpenPaymentIsEnoughForTheLine() async throws {
        let s = try await window(Self.mixed, decided: .euro)
        // The open one takes the code most of the others have.
        #expect(shown(s.model.currency) == ["Amounts in SEK · Change", "1 of 4 payments doesn’t say its currency",
                                            "3 not in EUR, so in no total"])
        #expect(shown(s.model.currency, .german) == ["Beträge in SEK · Ändern", "Bei 1 von 4 Buchungen steht keine Währung",
                                                     "3 nicht in EUR, daher in keiner Summe"])
        #expect(s.model.payments.map(\.currency) == ["SEK", "SEK", "EUR"])
        // A new store adds up in what the file is mostly in.
        let new = try await window(Self.mixed)
        #expect(shown(new.model.currency) == ["Amounts in SEK · Change", "1 of 4 payments doesn’t say its currency",
                                              "1 not in SEK, so in no total"])
    }

    @Test func theSmallLinesHaveTheirNumbers() {
        #expect(FileCheckWording.open(12, of: 30, language: .english) == "12 of 30 payments don’t say their currency")
        #expect(FileCheckWording.open(12, of: 30, language: .german) == "Bei 12 von 30 Buchungen steht keine Währung")
        #expect(FileCheckWording.outside(5, home: "GBP", language: .english) == "5 not in GBP, so in no total")
        #expect(FileCheckWording.outside(5, home: "GBP", language: .german) == "5 nicht in GBP, daher in keiner Summe")
        #expect(FileCheckWording.changeLabel("GBP", language: .english) == "Change the currency, GBP")
        #expect(FileCheckWording.changeLabel("GBP", language: .german) == "Währung ändern, GBP")
        #expect(FileCheckWording.addUp(in: "GBP", language: .german) == "Summen in GBP")
        let check = CurrencyCheck(votes: [:], fileCurrency: nil, proposed: "EUR", proposedFrom: .unknown, proposedRows: 1)
        let open = FileQuestion(check: check, codes: ["EUR": 1], preview: [], basis: ReadBasis())
        #expect(ImportWording.asks(open, language: .german) == "In dieser Datei steht nicht bei jeder Buchung eine Währung.")
    }

    // MARK: Change

    @Test func changeRedrawsOnlyTheOpenPayments() async throws {
        let s = try await window(Self.mixed, decided: .euro)
        let layout = s.model.reading?.layout
        s.model.changeRows(to: "USD")
        // Nothing is mixed up on the way: the old line stays with its payments, and nothing can be confirmed.
        #expect(s.model.isReading && !s.model.canConfirm && s.model.currency.rows == "SEK")
        #expect(await s.model.yes() == false)
        await s.model.settled()
        #expect(s.model.canConfirm && s.model.step == .reading(0) && s.model.reading?.layout == layout)
        #expect(s.model.payments.map(\.currency) == ["USD", "SEK", "EUR"])
        #expect(shown(s.model.currency) == ["Amounts in USD · Change", "1 of 4 payments doesn’t say its currency",
                                            "3 not in EUR, so in no total"])
        #expect(s.model.currency.suggested.prefix(3) == ["USD", "EUR", "SEK"])
        #expect(await s.model.confirms())
        await s.imports.importAndWait()
        #expect(s.imports.question == nil, "answered in one window")
        let stored = try await s.phone.ledger.payments().filter { $0.externalId != "own" }.sorted { $0.bookingDate < $1.bookingDate }
        #expect(stored.map(\.currency) == ["USD", "SEK", "EUR", "SEK"])
    }

    @Test func theNewestChangeCounts() async throws {
        let s = try await window(Q.open)
        s.model.changeRows(to: "SEK")
        s.model.changeRows(to: "NOK")
        await s.model.settled()
        #expect(s.model.currency.rows == "NOK" && s.model.payments.allSatisfy { $0.currency == "NOK" })
    }

    @Test func theChoiceStaysThroughTheReadingsAndTheColumns() async throws {
        let s = try await window(FileCheckTests.cardFile)
        s.model.changeRows(to: "CHF")
        await s.model.settled()
        s.model.no()
        await s.model.settled()
        #expect(s.model.step == .reading(1) && s.model.change == "Day and month swapped")
        #expect(s.model.payments.map(\.day) == ["2025-03-04", "2025-05-04", "2025-07-04"])
        #expect(s.model.payments.allSatisfy { $0.currency == "CHF" } && s.model.currency.rows == "CHF")
        s.model.back()
        await s.model.settled()
        #expect(s.model.step == .reading(0) && s.model.currency.rows == "CHF")
        for _ in s.model.readings { s.model.no(); await s.model.settled() }
        let columns = try #require(s.model.columns)
        #expect(s.model.step == .columns && columns.currency.rows == "CHF" && columns.preview.allSatisfy { $0.currency == "CHF" })
        // Changed there, it is the readings' too.
        columns.changeRows(to: "SEK")
        #expect(!columns.canImport)
        await columns.settled()
        #expect(columns.canImport && columns.currency.rows == "SEK")
        s.model.back()
        await s.model.settled()
        #expect(s.model.step == .reading(s.model.readings.count - 1) && s.model.currency.rows == "SEK")
        #expect(await s.model.confirms())
        await s.imports.importAndWait()
        #expect(Set(try await s.phone.ledger.payments().map(\.currency)) == ["SEK"])
    }

    @Test func yesTwiceImportsOnce() async throws {
        let s = try await window(Q.open)
        #expect(await s.model.confirms())
        #expect(await s.model.yes() == false)
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.importRecords().count == 1 && s.phone.summary.payments == 2)
        #expect(await s.model.yes() == false)
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.importRecords().count == 1)
    }

    // MARK: the short sheet

    @Test func aFileThatOnlyLeavesItsCurrencyOpenHasTheShortSheet() async throws {
        let s = try await window(Q.bank([("12,00", ""), ("13,00", ""), ("14,00", ""), ("15,00", "")]), decided: .euro)
        #expect(s.model.step == .confirm && s.model.readings.isEmpty && !s.model.canGoBack)
        #expect(s.model.payments.count == FileCheckModel.shownPayments)
        #expect(shown(s.model.currency) == ["Amounts in EUR · Change"])
        #expect(s.imports.banner?.success == true && !s.imports.canRetry, "it waits, it didn’t fail")
        s.model.no()
        s.model.back()
        #expect(s.model.step == .confirm, "there is nothing else to look at")
        s.model.changeRows(to: "SEK")
        await s.model.settled()
        #expect(shown(s.model.currency) == ["Amounts in SEK · Change", "4 not in EUR, so in no total"])
        #expect(await s.model.confirms())
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.payments().count { $0.currency == "SEK" } == 4)
    }

    @Test func cancelLeavesTheFileOut() async throws {
        let s = try await window(Q.bank([("12,00", "")]), decided: .euro)
        s.model.changeRows(to: "SEK")
        s.model.cancel()
        await s.imports.importAndWait()
        #expect(s.imports.question == nil && s.phone.summary.payments == 1 && s.imports.waitingCount == 0)
    }

    /// `1,200` is 1.2 dinars but could be 1,200 euros: the columns are asked about, and Back takes the euros back.
    @Test func aCurrencyThatMakesTheFileUnclearOpensTheColumnCheck() async throws {
        let s = try await window(Q.unclearInEuros, decided: .euro)
        s.model.changeRows(to: "EUR")
        await s.model.settled()
        #expect(s.model.step == .columns && s.model.canGoBack && !s.model.canConfirm)
        #expect(try #require(s.model.columns).currency.rows == "EUR")
        s.model.back()
        await s.model.settled()
        #expect(s.model.step == .confirm && s.model.currency.rows == "KWD" && s.model.canConfirm)
        #expect(s.model.payments.map(\.amount) == ["-1.20", "-13.00", "-4.00"])

        s.model.changeRows(to: "EUR")
        await s.model.settled()
        let columns = try #require(s.model.columns)
        #expect(columns.canImport && !columns.asksCurrencyColumn)
        #expect(await columns.confirm())
        await s.imports.importAndWait()
        #expect(s.imports.question == nil, "nothing is asked again")
        let euros = try await s.phone.ledger.payments().filter { $0.currency == "EUR" && $0.externalId != "own" }
        #expect(euros.map(\.amount).sorted() == ["-1.20", "-13.00"])
        #expect(Set(euros.map(\.account)) == ["bank:volksbank:VR Bank"], "still the bank's account")
        #expect(try await s.phone.ledger.layouts().isEmpty, "and its own layout isn't saved")
    }

    /// A fee in euros can't be added to a payment in pounds.
    @Test func aRefusalShowsItsWordsAndLeavesChange() async throws {
        let layout = Q.english(["Fee", "Fee currency"]) { $0.columns.fees = [4] }
        let file = Q.table(["2025-10-01;Fictional Shop;One;-12.00;0.50;EUR"], header: layout.header.joined(separator: ";"))
        let s = try await window(file, layouts: [layout], decided: .euro)
        #expect(s.model.step == .confirm)
        s.model.changeRows(to: "GBP")
        await s.model.settled()
        #expect(s.model.problem == "A fee in this file can’t be added to its payment. Nothing was imported.")
        #expect(shown(s.model.currency) == ["Amounts in GBP · Change"] && s.model.payments.isEmpty)
        #expect(!s.model.canConfirm)
        #expect(await s.model.yes() == false)
        s.model.changeRows(to: "EUR")
        await s.model.settled()
        #expect(s.model.problem == nil && s.model.canConfirm && s.model.payments.count == 1)
        #expect(await s.model.confirms())
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.payments().count == 2)
    }

    // MARK: "Add up in"

    @Test func aFileWhoseOpenPaymentsCannotBeHomeAsksWhatToAddUpIn() async throws {
        try await T.open {
            let s = try await window(Q.open)
            #expect(shown(s.model.currency) == ["Amounts in GBP · Change"], "the region's, and nothing else to ask")
            s.model.changeRows(to: "BHD")
            await s.model.settled()
            #expect(shown(s.model.currency) == ["Amounts in BHD · Change", "2 not in GBP, so in no total", "Add up in GBP · Change"])
            #expect(shown(s.model.currency, .german).last == "Summen in GBP · Ändern")
            #expect(s.model.currency.homeChoices == HomeCurrency.all)
            s.model.changeHome(to: T.dollars)
            await s.model.settled()
            #expect(shown(s.model.currency) == ["Amounts in BHD · Change", "2 not in USD, so in no total", "Add up in USD · Change"])
            #expect(await s.model.confirms())
            await s.imports.importAndWait()
            #expect(try await s.phone.ledger.homeCurrency() == T.dollars)
            #expect(s.imports.banner?.home == nil, "asked once")
        }
    }

    @Test func thePresetIsAnAnswerOnceItWasShown() async throws {
        try await T.open {
            let s = try await window(Q.open)
            s.model.changeRows(to: "BHD")
            await s.model.settled()
            #expect(await s.model.confirms())
            await s.imports.importAndWait()
            #expect(try await s.phone.ledger.homeCurrency() == T.pounds)
            #expect(s.imports.banner?.home == nil)
        }
    }

    /// An unknown bank's file that states as many payments in one currency as in the other.
    @Test func aTieInAnUnknownFileAsksOnlyWhatToAddUpIn() async throws {
        let rows = ["GBP", "GBP", "GBP", "USD", "USD", "USD"].enumerated().map {
            "0\($0 + 1).10.2025;Fiktiv Laden \($0);Einkauf;-\($0 + 1),00;\($1)"
        }
        let file = Q.table(rows, header: "Datum;Name;Zweck;Betrag;Währung")
        for (region, preset) in [("GB", "GBP"), ("US", "USD"), ("DE", "GBP")] {
            try await T.open(region) {
                let s = try await window(file)
                #expect(shown(s.model.currency) == ["Add up in \(preset) · Change"])
                #expect(s.model.currency.homeChoices.map(\.code) == ["GBP", "USD"])
                s.model.changeHome(to: T.dollars)
            await s.model.settled()
                s.model.no()
                #expect(s.model.step == .columns || s.model.currency.home == T.dollars, "it stays through the readings")
            }
        }
        // A store that adds up in something already asks nothing.
        try await T.open {
            let s = try await window(file, decided: .euro)
            #expect(s.model.currency.isEmpty)
        }
    }

    @Test func eurosBesideDinarsDecideByThemselves() async throws {
        try await T.open {
            let file = Q.table(["01.10.2025;Fiktiv Laden;Eins;-12,00;EUR", "02.10.2025;Fiktiv Kiosk;Zwei;-3,500;BHD"],
                               header: "Datum;Name;Zweck;Betrag;Währung")
            let s = try await window(file)
            #expect(s.model.currency.home == nil)
        }
    }

    // MARK: the result

    /// A result that offers to change what the store adds up in, after a file that showed no window. `decided`: into a
    /// store that adds up in this already.
    private func result(_ file: ImportFile, decided: HomeCurrency? = nil) async throws
        -> (DashboardStore, ImportStore, PhoneBackend, ImportTestTimer) {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        if let decided { _ = try await phone.setHomeCurrency(decided) }
        let dashboard = DashboardStore(phone: phone), timer = ImportTestTimer()
        let imports = ImportStore(dashboard: dashboard, background: PhoneActivity(), bannerScheduler: timer.schedule)
        imports.debugImport([file])
        await imports.importAndWait()
        return (dashboard, imports, phone, timer)
    }

    @Test func changeInTheResultWritesOnlyTheHome() async throws {
        try await T.open {
            try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
                let (dashboard, imports, phone, _) = try await result(Q.camt([("A", "GBP"), ("B", "USD")]))
                let offer = try #require(imports.banner?.home)
                #expect(offer.among == [T.pounds, T.dollars] && offer.chosen == T.pounds)
                #expect(dashboard.dashboard?.homeCurrency == T.pounds)
                let before = try await phone.ledger.payments(), records = try await phone.ledger.importRecords()
                let banner = imports.banner?.id
                await imports.changeHome(to: T.dollars)
                #expect(try await phone.ledger.homeCurrency() == T.dollars)
                #expect(try await phone.ledger.payments() == before, "the payments stay as they are")
                #expect(try await phone.ledger.importRecords() == records, "nothing is imported again")
                #expect(dashboard.dashboard?.homeCurrency == T.dollars && HomeCurrency.current == T.dollars)
                // The line stays with its new answer until the result closes.
                #expect(imports.banner?.id == banner && imports.banner?.home?.chosen == T.dollars)
                imports.close()
                #expect(imports.banner == nil)
                await imports.changeHome(to: T.pounds)
                #expect(try await phone.ledger.homeCurrency() == T.dollars, "gone with the result")
            }
        }
    }

    @Test func aResultThatOffersAChoiceWaitsForClose() async throws {
        try await T.open {
            try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
                let (_, imports, _, timer) = try await result(Q.camt([("A", "GBP"), ("B", "USD")]))
                #expect(imports.banner?.home != nil && timer.delays.isEmpty)
                let (_, plain, _, other) = try await result(Q.camt([("A", "GBP")]))
                #expect(plain.banner?.home == nil && other.delays.count == 1)
            }
        }
    }

    @Test func dinarsAloneOfferEveryHomeCurrencyInTheResult() async throws {
        try await T.open {
            try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
                let (_, imports, _, _) = try await result(Q.camt([("A", "BHD")]))
                #expect(imports.banner?.home?.among == HomeCurrency.all && imports.banner?.home?.chosen == T.pounds)
            }
        }
    }

    @Test func aStoreInEurosIsNeverAsked() async throws {
        let (_, imports, phone, _) = try await result(Q.camt([("A", "GBP"), ("B", "USD")]), decided: .euro)
        #expect(imports.banner?.home == nil && imports.banner?.results.first?.added == 2)
        #expect(try await phone.ledger.homeCurrency() == .euro)
    }

    // MARK: "Which column is the currency?"

    private static let two = Q.table(["2025-10-01;Fictional Shop;One;-12.00;EUR;GBP", "2025-10-02;Fictional Shop;Two;-12.50;EUR;EUR"],
                                     header: "Date;Name;Text;Amount;Currency;Transaction currency")

    @Test func twoCurrencyColumnsAreAskedAbout() async throws {
        let s = try await window(Self.two, decided: .euro)
        for _ in s.model.readings { s.model.no(); await s.model.settled() }
        let columns = try #require(s.model.columns)
        #expect(columns.asksCurrencyColumn && !columns.allowsNoCurrency)
        #expect(columns.chosen(.currency)?.name == "Currency")
        #expect(columns.preview.map(\.currency) == ["EUR", "EUR"])
        columns.choose(.currency, column: 5)
        await columns.settled()
        #expect(columns.chosen(.currency)?.name == "Transaction currency" && columns.preview.map(\.currency) == ["GBP", "EUR"])
        #expect(await columns.confirm())
        await s.imports.importAndWait()
        #expect(s.imports.question == nil, "it isn't asked again")
        let saved = try #require(try await s.phone.ledger.layouts().first)
        #expect(saved.columns.currency == 5 && saved.currencyColumnConfirmed == true)
        #expect(try await s.phone.ledger.payments().map(\.currency).sorted() == ["EUR", "EUR", "GBP"])
    }

    /// A column that names another currency isn't offered, and the one shown is the one the payments were read with.
    @Test func thePickerLeavesOutColumnsOfAnotherCurrency() async throws {
        for heading in ["Original currency", "Balance currency", "Saldo Währung", "Fee currency", "Balance currency (EUR)"] {
            let file = Q.table(["2025-10-01;Fictional Shop;One;-12.00;EUR;GBP;SEK", "2025-10-02;Fictional Shop;Two;-12.50;EUR;EUR;SEK"],
                               header: "Date;Name;Text;Amount;Currency;Transaction currency;\(heading)")
            let s = try await window(file, decided: .euro)
            while s.model.step != .columns { s.model.no(); await s.model.settled() }
            let columns = try #require(s.model.columns)
            #expect(columns.asksCurrencyColumn && !columns.choices(for: .currency).contains { $0.name == heading }, "\(heading)")
            #expect(columns.choices(for: .currency).contains { $0.name == "Transaction currency" })
            #expect(columns.choices(for: .text).contains { $0.name == heading }, "only the currency's menu")
            // Chosen all the same: the payments keep the engine's column, and the menu says so.
            columns.choose(.currency, column: 6)
            await columns.settled()
            #expect(columns.preview.map(\.currency) == ["EUR", "EUR"] && columns.chosen(.currency)?.name == "Currency", "\(heading)")
        }
    }

    /// A column of codes under a name that needn't be the payment's currency.
    @Test func aColumnThatMayNotBeTheCurrencyCanBeNone() async throws {
        let file = Q.table(["2025-10-01;Fictional Shop;One;-12.00;USD", "2025-10-02;Fictional Shop;Two;-12.50;CHF"],
                           header: "Date;Name;Text;Amount;Unit")
        let s = try await window(file, decided: .euro)
        #expect(shown(s.model.currency) == ["Amounts in EUR · Change"])
        for _ in s.model.readings { s.model.no(); await s.model.settled() }
        let columns = try #require(s.model.columns)
        #expect(columns.asksCurrencyColumn && columns.allowsNoCurrency && columns.chosen(.currency) == nil)
        columns.choose(.currency, column: 4)
        await columns.settled()
        #expect(columns.preview.map(\.currency) == ["USD", "CHF"] && columns.currency.isEmpty)
        columns.choose(.currency, column: nil)
        await columns.settled()
        #expect(columns.chosen(.currency) == nil && shown(columns.currency) == ["Amounts in EUR · Change"])
        #expect(columns.canImport)
    }

    /// Whole amounts could be anything: the engine finds no layout until the date and the amount are picked. Then the codes
    /// are asked about like in any other file.
    @Test func codesUnderAnUnknownHeadingAreAskedAboutOnceTheFileReads() async throws {
        func file(_ heading: String) -> ImportFile {
            Q.table(["2025-10-01;Fictional Shop;One;-12;GBP", "2025-10-02;Fictional Shop;Two;-23;USD",
                     "2025-10-03;Fictional Shop;Three;-34;GBP"], header: "Date;Name;Text;Amount;\(heading)")
        }
        let s = try await window(file("Units"), decided: .euro)
        let units = try #require(s.model.columns)
        #expect(units.draft.guess.layout == nil && !units.asksCurrencyColumn)
        units.choose(.date, column: 0)
        units.choose(.amount, column: 3)
        await units.settled()
        #expect(units.asksCurrencyColumn && units.allowsNoCurrency && units.chosen(.currency) == nil)
        units.choose(.currency, column: 4)
        await units.settled()
        #expect(units.preview.map(\.currency) == ["GBP", "USD", "GBP"] && units.currency.isEmpty)
        #expect(await units.confirm())
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.payments().map(\.currency).sorted() == ["EUR", "GBP", "GBP", "USD"])

        // A heading the engine knows needs no question: it finds the amount beside it by itself.
        let control = try await window(file("Currency"), decided: .euro)
        while control.model.step != .columns { control.model.no(); await control.model.settled() }
        let known = try #require(control.model.columns)
        known.choose(.text, column: nil)
        await known.settled()
        #expect(!known.asksCurrencyColumn && known.preview.map(\.currency) == ["GBP", "USD", "GBP"])
    }

    /// The engine takes these for something else, also when they are picked, so the question would have no answer.
    @Test func aColumnTheEngineNeverTakesIsNotAskedAbout() async throws {
        for heading in ["Original currency", "Account Currency", "channel"] {
            let s = try await window(Q.table(["2025-10-01;Fictional Shop;One;-12.00;USD", "2025-10-02;Fictional Shop;Two;-12.50;CHF"],
                                             header: "Date;Name;Text;Amount;\(heading)"), decided: .euro)
            for _ in s.model.readings { s.model.no(); await s.model.settled() }
            let columns = try #require(s.model.columns)
            #expect(!columns.asksCurrencyColumn, "\(heading)")
            columns.choose(.currency, column: 4)
            await columns.settled()
            #expect(columns.preview.map(\.currency) == ["EUR", "EUR"], "\(heading): the engine takes it now, so ask")
        }
    }

    @Test func aFileWithoutACurrencyColumnIsNotAskedForOne() async throws {
        for file in [Q.open, Self.stated] {
            let s = try await window(file)
            for _ in s.model.readings { s.model.no(); await s.model.settled() }
            #expect(try #require(s.model.columns).asksCurrencyColumn == false)
        }
    }

    @Test func importInTheColumnCheckWaitsForTheNewestAnswer() async throws {
        let s = try await window(Q.open)
        for _ in s.model.readings { s.model.no(); await s.model.settled() }
        let columns = try #require(s.model.columns)
        #expect(columns.canImport)
        columns.choose(.text, column: nil)
        #expect(columns.canConfirm && !columns.canImport)
        #expect(await columns.confirm() == false)
        await columns.settled()
        #expect(columns.canImport)
        #expect(await columns.confirm())
        #expect(await columns.confirm() == false)
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.importRecords().count == 1 && s.imports.question == nil)
    }

    /// Two files with the same columns: the first one's answer saves another currency column for them. The second one is read
    /// only then, and saved as its window shows it.
    @Test(arguments: [nil, "SEK"]) func aFileIsSavedTheWayItWasShown(_ change: String?) async throws {
        let s = try await window(Self.two, layouts: [Q.english(["Currency", "Transaction currency"])], decided: .euro)
        s.imports.debugImport([Q.table(["2025-10-03;Fictional Shop;Three;-3.00;;", "2025-10-04;Fictional Shop;Four;-4.00;;GBP",
                                        "2025-10-05;Fictional Shop;Five;-5.00;;USD"],
                                       header: "Date;Name;Text;Amount;Currency;Transaction currency", name: "second.csv")])
        await s.imports.importAndWait()
        #expect(s.imports.question?.id == s.model.asked.id && s.imports.waitingCount == 1)

        while s.model.step != .columns { s.model.no(); await s.model.settled() }
        let columns = try #require(s.model.columns)
        columns.choose(.currency, column: 5)
        await columns.settled()
        #expect(await columns.confirm())
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.layouts().first?.columns.currency == 5)

        let second = s.imports.window(for: try #require(s.imports.question), phone: s.phone)
        #expect(second.step == .confirm && second.payments.map(\.currency) == ["EUR", "GBP", "USD"])
        if let change {
            second.changeRows(to: change)
            await second.settled()
        }
        let shown = [change ?? "EUR", "GBP", "USD"]
        #expect(second.payments.map(\.currency) == shown)
        #expect(await second.confirms())
        await s.imports.importAndWait()
        #expect(s.imports.question == nil)
        let stored = try await s.phone.ledger.payments().filter { $0.bookingDate >= "2025-10-03" && $0.externalId != "own" }
            .sorted { $0.bookingDate < $1.bookingDate }
        #expect(stored.map(\.currency) == shown && stored.map(\.bookingDate) == ["2025-10-03", "2025-10-04", "2025-10-05"])
        #expect(try await s.phone.ledger.layouts().first?.columns.currency == 5)
    }

    /// The app closes the window and opens it again: it is the same one, as it was left.
    @Test func theWindowComesBackAsItWasLeft() async throws {
        let s = try await window(Q.open, decided: .euro)
        let asked = try #require(s.imports.question)
        let window = s.imports.window(for: asked, phone: s.phone)
        window.changeRows(to: "SEK")
        await window.settled()
        let again = s.imports.window(for: try #require(s.imports.question), phone: s.phone)
        #expect(again === window && again.currency.rows == "SEK")
        #expect(await again.confirms())
        await s.imports.importAndWait()
        #expect(try await s.phone.ledger.payments().map(\.currency).sorted() == ["EUR", "SEK", "SEK"])
    }

    /// Two banks' files without a header row and with the same separator: neither is ever read by the other's layout, and
    /// each keeps its own.
    @Test func twoFilesWithoutAHeaderRowKeepTheirOwnAnswers() async throws {
        let phone = try await PhoneTest.backend()
        let one = Q.table(["02.10.2025;Fiktiv Laden;-12,00"], header: "01.10.2025;Fiktiv Kiosk;-3,50", name: "one.csv")
        let two = Q.table(["12.10.2025;Fiktiv Markt;Eins;Karte;-22,00"], header: "11.10.2025;Fiktiv Werke;Zwei;Karte;-33,50",
                          name: "two.csv")
        for (index, (file, currency)) in [(one, "SEK"), (two, "NOK")].enumerated() {
            var attempt = ImportAttempt(file: file)
            let asked = try #require(try await phone.importFiles(attempts: [attempt]).first)
            attempt.choice = ImportChoice(rows: currency, layout: try #require(asked.layoutGuess?.layout))
            attempt = try await phone.confirming(attempt)
            let saved = try #require(try await phone.importFiles(attempts: [attempt]).first)
            #expect(!saved.asks && !saved.failed && saved.added + saved.already == 2, "\(file.name)")
            #expect(try await phone.ledger.layouts().count == index + 1)
        }
        // Later neither asks about its columns again, and each proposes its own currency.
        for (file, currency) in [(one, "SEK"), (two, "NOK")] {
            var attempt = ImportAttempt(file: file)
            let again = try #require(try await phone.importFiles(attempts: [attempt]).first)
            #expect(again.layoutGuess == nil && again.question?.codes == [currency: 2], "\(file.name)")
            attempt.choice = ImportChoice(rows: currency)
            attempt = try await phone.confirming(attempt)
            let known = try #require(try await phone.importFiles(attempts: [attempt]).first)
            #expect(!known.asks && known.already == 2 && known.keptOtherCurrency == 0, "\(file.name)")
        }
        #expect(try await phone.ledger.layouts().count == 2)
        #expect(try await phone.ledger.payments().map(\.currency).sorted() == ["NOK", "NOK", "SEK", "SEK"])
    }

    // MARK: the samples

    @Test func theSampleFilesAskWhatTheyAreFor() async throws {
        for (kind, step) in [("open", FileCheckModel.Step.reading(0)), ("known", .confirm)] {
            let s = try await window(try #require(OpenCurrencySample.file(kind)))
            #expect(s.model.step == step && s.model.currency.rows == "EUR", "\(kind)")
        }
        try await T.open {
            for kind in ["tie", "bhd"] {
                try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
                    let (_, imports, _, _) = try await result(try #require(OpenCurrencySample.file(kind)))
                    #expect(imports.banner?.home != nil, "\(kind)")
                }
            }
        }
        #expect(OpenCurrencySample.file("other") == nil)
    }
}
