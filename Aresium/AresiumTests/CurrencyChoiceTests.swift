import Foundation
import Testing
@testable import Aresium

/// Settings → Currency: the list, the question and the change, and what happens to work that is under way.
@MainActor
@Suite(.serialized)
struct CurrencyChoiceTests {
    private typealias T = HomeTest
    private typealias Q = ImportQuestionTests
    private static let francs = HomeCurrency("CHF")!, yen = HomeCurrency("JPY")!

    private struct Setup {
        let phone: PhoneBackend
        let store: DashboardStore
        let model: CurrencyChoiceModel
        let work: PhoneWork
    }

    private static let rows = [T.row("pounds"), T.row("euros", "EUR", amount: "-30.00"), T.row("dinars", "BHD", amount: "-4.000"),
                               T.row("dollars", "USD", amount: "-40.00"), T.row("more dollars", " usd ", amount: "-1.00")]

    private func setup(_ rows: [BankTxn] = rows, home: HomeCurrency = .euro) async throws -> Setup {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        if !rows.isEmpty {
            _ = try await phone.ledger.add(T.file(rows), account: T.account, fileName: "own.csv", home: home)
            try await phone.refresh()
        }
        let store = DashboardStore()
        store.use(phone, home: try await phone.ledger.homeCurrency())
        await store.reload()
        return Setup(phone: phone, store: store, model: CurrencyChoiceModel(dashboard: store), work: PhoneWork(phone))
    }

    /// Pounds are the region's, and the shown currency is this test's own.
    private func inPounds(_ body: () async throws -> Void) async throws {
        try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) { try await T.open { try await body() } }
    }

    // MARK: the list

    @Test func theCurrentTheRegionsAndTheStoresOwnComeFirstOnceEach() async throws {
        try await inPounds {
            let s = try await setup()
            #expect(s.model.suggested == ["EUR", "GBP"], "before the store is read")
            await s.model.load()
            #expect(s.model.suggested == ["EUR", "GBP", "USD"], "no BHD: it can't be added up in")
            #expect(s.model.currencies == HomeCurrency.all.map(\.code) && s.model.home == .euro)
            // The most used first, then by code; a receipt counts like a payment.
            try await s.phone.ledger.addReceipt(LedgerReceipt(
                id: "made-up", date: T.day, time: nil, shop: "Fictional Kiosk", total: "5.00", currency: "SEK", euroAmount: nil,
                method: .cash, category: nil, categorySource: .none, rows: [], from: "text", paymentID: nil, created: .now))
            #expect(try await s.phone.ledger.homeCodes() == ["USD", "EUR", "GBP", "SEK"])
            await s.model.load()
            s.model.pick("SEK")
            await s.model.confirmAsked()?.value
            #expect(s.model.suggested == ["SEK", "GBP", "USD", "EUR"], "\(s.model.suggested)")
        }
    }

    @Test func theSearchFindsACurrencyByNameAndCode() async throws {
        try await inPounds {
            let s = try await setup([])
            let english = CurrencyChoices(s.model.currencies, suggested: s.model.suggested, language: .english)
            #expect(english.found("pound").contains { $0.code == "GBP" } && english.found("gbp").map(\.code) == ["GBP"])
            let german = CurrencyChoices(s.model.currencies, suggested: s.model.suggested, language: .german)
            #expect(german.found("Pfund").contains { $0.code == "GBP" })
            #expect(german.suggested.map(\.code) == ["GBP"], "an empty store, whose region decides")
        }
    }

    @Test func theRowNamesTheCurrencyAndItsSign() {
        #expect(CurrencyChoiceWording.value(.euro, language: .english) == "Euro · €")
        #expect(CurrencyChoiceWording.value(.euro, language: .german) == "Euro · €")
        #expect(CurrencyChoiceWording.value(T.pounds, language: .german) == "Britisches Pfund · £")
        #expect(CurrencyChoiceWording.value(Self.francs, language: .english) == "Swiss Franc · CHF")
    }

    /// A longer name was cut in Settings' row: its code says more than half a name.
    @Test func aNameTooLongForTheRowIsItsCode() throws {
        let shekel = try #require(HomeCurrency("ILS")), dirham = try #require(HomeCurrency("AED"))
        #expect(CurrencyChoiceWording.value(shekel, language: .english) == "Israeli New Shekel · ₪")
        #expect(CurrencyChoiceWording.value(shekel, language: .german) == "ILS · ₪")
        #expect(CurrencyChoiceWording.value(dirham, language: .english) == "AED")
    }

    // MARK: the question

    @Test func theQuestionNamesTheNewCurrencyAndTheOneLeft() async throws {
        try await inPounds {
            let s = try await setup()
            s.model.pick("GBP")
            var question = try #require(s.model.question)
            #expect(CurrencyChoiceWording.title(question, language: .english) == "Add up in GBP?")
            #expect(CurrencyChoiceWording.title(question, language: .german) == "In GBP zusammenzählen?")
            #expect(CurrencyChoiceWording.confirm(question, language: .english) == "Add up in GBP")
            #expect(CurrencyChoiceWording.confirm(question, language: .german) == "In GBP zusammenzählen")
            #expect(CurrencyChoiceWording.message(question, language: .english) == "Totals then count payments in GBP only. "
                    + "Payments in other currencies, EUR included, stay listed under Foreign currency. Nothing is converted.")
            #expect(CurrencyChoiceWording.message(question, language: .german) == "Die Summen zählen dann nur Zahlungen in GBP. "
                    + "Zahlungen in anderen Währungen, auch in EUR, stehen weiter unter Fremdwährung. Nichts wird umgerechnet.")
            await s.model.confirmAsked()?.value
            // The way back names the pounds.
            s.model.pick("EUR")
            question = try #require(s.model.question)
            #expect(CurrencyChoiceWording.title(question, language: .english) == "Add up in EUR?")
            #expect(CurrencyChoiceWording.message(question, language: .english).contains("payments in EUR only")
                    && CurrencyChoiceWording.message(question, language: .english).contains(", GBP included,"))
        }
    }

    @Test func theCurrentOneAndCancelChangeNothing() async throws {
        try await inPounds {
            let s = try await setup()
            let revision = s.store.revision
            s.model.pick("EUR")
            s.model.pick("BHD")
            #expect(!s.model.asks && s.model.confirmAsked() == nil)
            s.model.pick("GBP")
            #expect(s.model.asks)
            s.model.asks = false
            #expect(s.model.confirmAsked() == nil && s.model.home == .euro && s.store.revision == revision)
            #expect(try await s.phone.ledger.homeCurrency() == .euro)
        }
    }

    // MARK: the change

    @Test func aYesChangesTheTotalsAndTakesNoTapMeanwhile() async throws {
        try await inPounds {
            let s = try await setup()
            let gate = TestSuspension()
            s.store.beforePublish = { _ in try? await gate.sleep() }
            s.model.pick("GBP")
            let change = try #require(s.model.confirmAsked())
            await gate.entered()
            #expect(s.model.changing == T.pounds && s.model.home == T.pounds && s.store.dashboard == nil)
            s.model.pick("USD")
            #expect(!s.model.asks, "a tap while the numbers are made")
            gate.release()
            await change.value
            #expect(s.model.changing == nil && s.model.problem == nil && s.store.error == nil)
            #expect(s.store.dashboard?.total.expense == 20 && s.model.home == T.pounds)
        }
    }

    /// The page is closed and opened again, and the next currency chosen while the first change still runs.
    @Test func ofTwoChangesRightAfterEachOtherTheLastStays() async throws {
        try await inPounds {
            let s = try await setup()
            let again = CurrencyChoiceModel(dashboard: s.store)
            s.model.pick("GBP")
            again.pick("USD")
            let first = s.model.confirmAsked(), second = again.confirmAsked()
            await first?.value
            await second?.value
            #expect(try await s.phone.ledger.homeCurrency() == T.dollars)
            #expect(s.store.dashboard?.homeCurrency == T.dollars && HomeCurrency.current == T.dollars)
            #expect(s.store.dashboard?.total.expense == 41 && s.store.error == nil)
        }
    }

    @Test func leavingThePageDoesNotEndTheChange() async throws {
        try await inPounds {
            let s = try await setup()
            s.model.pick("GBP")
            let model = s.model
            let page = Task { () -> Task<Void, Never>? in
                withUnsafeCurrentTask { $0?.cancel() }
                return model.confirmAsked()
            }
            await page.value?.value
            #expect(s.store.dashboard?.total.expense == 20 && s.store.error == nil && HomeCurrency.current == T.pounds)
        }
    }

    /// An alert can close before its button's action runs.
    @Test func aYesCountsWhenTheAlertIsClosedAlready() async throws {
        try await inPounds {
            let s = try await setup()
            s.model.pick("GBP")
            let question = try #require(s.model.question)
            s.model.asks = false
            await s.model.confirm(question)?.value
            #expect(s.model.home == T.pounds && s.store.dashboard?.total.expense == 20)
        }
    }

    @Test func aChangeThatIsNotSavedSaysSo() async throws {
        try await inPounds {
            let s = try await setup()
            await s.phone.ledger.failNextSaveForTesting()
            s.model.pick("GBP")
            await s.model.confirmAsked()?.value
            #expect(s.model.problem == CurrencyChoiceWording.problem() && s.model.changing == nil && s.model.home == .euro)
            #expect(s.store.dashboard?.total.expense == 30 && HomeCurrency.current == .euro)
            #expect(try await s.phone.ledger.homeCurrency() == .euro)
            #expect(CurrencyChoiceWording.problem(language: .english) == "The currency was not changed.")
            #expect(CurrencyChoiceWording.problem(language: .german) == "Die Währung wurde nicht geändert.")
            s.model.pick("GBP")
            #expect(s.model.problem == nil, "the next try starts without it")
            await s.model.confirmAsked()?.value
            #expect(s.store.dashboard?.total.expense == 20 && s.model.problem == nil)
        }
    }

    // MARK: an empty store

    @Test func aChoiceInAnEmptyStoreStaysWhateverItsFirstFileIsIn() async throws {
        try await inPounds {
            let s = try await setup([])
            #expect(s.model.home == T.pounds)
            #expect(try await s.phone.ledger.homeCurrency() == nil)
            s.model.pick("JPY")
            #expect(s.model.asks)
            await s.model.confirmAsked()?.value
            #expect(try await s.phone.ledger.homeCurrency() == Self.yen)
            #expect(s.model.home == Self.yen && s.store.dashboard?.homeCurrency == Self.yen)

            let imports = ImportStore(dashboard: s.store, background: PhoneActivity(), bannerScheduler: ImportTestTimer().schedule)
            imports.debugImport([Q.bank([("2,00", "CHF"), ("3,00", "CHF")])])
            await imports.importAndWait()
            #expect(try await s.phone.ledger.payments().map(\.currency) == ["CHF", "CHF"])
            #expect(try await s.phone.ledger.homeCurrency() == Self.yen && imports.banner?.home == nil)
            #expect(s.store.dashboard?.homeCurrency == Self.yen && s.store.dashboard?.total.expense == 0)
        }
    }

    @Test func aRestoreReplacesAnEmptyStoresChoice() async throws {
        try await inPounds {
            let source = try await setup()
            let backup = try await source.phone.export()
            let s = try await setup([])
            s.model.pick("JPY")
            await s.model.confirmAsked()?.value
            #expect(s.phone.summary.isEmpty, "a choice alone doesn't stand in a restore's way")
            try await s.phone.restore(try backup.encoded())
            await s.store.homeSettled()
            await s.store.reload()
            #expect(try await s.phone.ledger.homeCurrency() == .euro)
            #expect(s.model.home == .euro && s.store.dashboard?.total.expense == 30)
        }
    }

    // MARK: there and back

    @Test func aStoreOfAnEarlierBuildIsTheSameAfterAChangeAndBack() async throws {
        try await inPounds {
            let storage = PhoneTest.storage()
            defer { try? FileManager.default.removeItem(at: storage.root) }
            try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
            let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/ledger-v10.store")
            try FileManager.default.copyItem(at: fixture, to: storage.storeURL)
            let phone = PhoneBackend(ledger: try await T.opened(storage), engine: try PhoneTest.engine(), defaults: PhoneTest.defaults())
            phone.today = { "2025-10-30" }
            try await phone.load()

            let folder = PhoneTest.storage().root
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let widget = WidgetSnapshotStore(directory: folder)
            let now = ReceiptDay.date("2025-11-02")!, center = FakeMessageCenter()
            let messages = AresiumMessages(defaults: PhoneTest.defaults(), center: center, now: { now }, calendar: { ReceiptDay.calendar })
            messages.setContext(MessageContext(storeOpen: true, language: .english))
            messages.setStore(phone.ledger)
            messages.setEnabled(true)
            let accounts = try await phone.ledger.export().accounts.map(\.id)
            messages.recordImport(accounts: Set(accounts), addedPayments: 2)
            let store = DashboardStore(phone: phone, widgetPublisher: WidgetSnapshotPublisher(
                store: widget, gate: WidgetGate(allowsAmounts: true), reloadTimelines: {}))
            store.messages = messages
            let planned = { () async -> [String: String] in
                await messages.idle()
                return Dictionary(await center.requests().map { ($0.identifier, $0.body) }, uniquingKeysWith: { $1 })
            }
            await store.reload()
            let rows = try await phone.export(), shown = store.dashboard, file = widget.load(), plan = await planned()
            #expect(rows.homeCurrency == "EUR" && file != nil && plan.values.contains { $0.contains("€") }, "\(plan)")

            phone.beforeSort = { Issue.record("a sort ran") }
            let model = CurrencyChoiceModel(dashboard: store)
            await model.load()
            #expect(model.suggested.first == "EUR" && Set(model.suggested).count == model.suggested.count)
            var between: [Bool] = []
            store.beforePublish = { _ in between.append(widget.hasSnapshotFile) }
            model.pick("GBP")
            await model.confirmAsked()?.value
            #expect(between == [false], "the widgets' old numbers are gone before the new ones are made")
            #expect(store.dashboard?.homeCurrency == T.pounds && widget.load()?.currency == "GBP")
            #expect(await !planned().values.contains { $0.contains("€") }, "a review of the old amounts is still planned")
            var there = try await phone.export()
            #expect(there.homeCurrency == "GBP")
            there.homeCurrency = "EUR"
            #expect(there == rows, "a change touched a stored row")

            model.pick("EUR")
            await model.confirmAsked()?.value
            #expect(between == [false, false] && model.problem == nil && store.error == nil)
            #expect(try await phone.export() == rows)
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            #expect(try encoder.encode(store.dashboard) == encoder.encode(shown), "the first numbers again")
            #expect(widget.load() == file)
            #expect(await planned() == plan)
            #expect(try await phone.ledger.pendingImportWork().isEmpty)
        }
    }

    // MARK: imports that are under way

    private func imports(_ s: Setup) -> ImportStore {
        ImportStore(dashboard: s.store, background: PhoneActivity(), bannerScheduler: ImportTestTimer().schedule)
    }

    /// The window of a file that waits comes on screen after the change; its file is read again.
    private func windowAppears(_ imports: ImportStore, _ s: Setup) async throws {
        let window = FileCheckModel(asked: try #require(imports.question), phone: s.phone, imports: imports)
        #expect(await window.appeared() == false)
        await imports.pendingImportsFinished()
    }

    /// Only the open payments of a waiting file, whose proposal is the store's home currency.
    @Test func aFileThatWaitsProposesTheNewCurrency() async throws {
        try await inPounds {
            let s = try await setup()
            try await s.phone.saveLayout(Q.german)
            let imports = imports(s)
            imports.debugImport([Q.open])
            await imports.importAndWait()
            #expect(imports.currencyRequest?.question.openCode == "EUR")
            s.model.pick("USD")
            await s.model.confirmAsked()?.value
            try await windowAppears(imports, s)
            #expect(imports.question != nil && imports.waitingCount == 0)
            #expect(imports.currencyRequest?.question.openCode == "USD" && imports.currencyRequest?.question.counted == T.dollars)
            #expect(try await s.phone.ledger.payments().count == Self.rows.count, "nothing is stored without an answer")
            try await imports.confirmCurrency("USD", goesTo: .new("Other"))
            #expect(s.store.dashboard?.total.expense == 41 + 15.5)
        }
    }

    /// In a new store the first file holds the others up. The person's choice settles what it would have decided.
    @Test func aChoiceSettlesWhatAWaitingFirstFileWouldDecide() async throws {
        try await inPounds {
            let s = try await setup([])
            try await s.phone.saveLayout(Q.german)
            let imports = imports(s)
            imports.debugImport([Q.open, Q.bank([("2,00", "CHF")])])
            await imports.importAndWait()
            #expect(imports.currencyRequest?.question.home == .decided(T.pounds) && imports.waitingCount == 1)
            s.model.pick("CHF")
            await s.model.confirmAsked()?.value
            try await windowAppears(imports, s)
            let question = try #require(imports.currencyRequest?.question)
            #expect(question.home == nil && question.openCode == "CHF" && question.counted == Self.francs)
            #expect(imports.waitingCount == 1, "the other file waits for the answer")
            try await imports.confirmCurrency("GBP")
            #expect(imports.waitingCount == 0 && s.store.dashboard?.total.expense == 2)
            #expect(try await s.phone.ledger.homeCurrency() == Self.francs)
            #expect(try await s.phone.ledger.payments().map(\.currency).sorted() == ["CHF", "GBP", "GBP"])
        }
    }

    /// Chosen while a file is read: what it asks was proposed for the currency before.
    @Test func aFileReadDuringTheChangeAsksWithTheNewCurrency() async throws {
        try await inPounds {
            let s = try await setup()
            try await s.phone.saveLayout(Q.german)
            let imports = imports(s), gate = TestSuspension()
            // One is stored and the other one asks; the numbers are not made yet.
            s.phone.beforeSort = { try? await gate.sleep() }
            imports.debugImport([Q.bank([("2,00", "USD")]), Q.open])
            let reading = Task { await imports.importPendingFiles() }
            await gate.entered()
            s.phone.beforeSort = nil
            s.model.pick("USD")
            await s.model.confirmAsked()?.value
            gate.release()
            await reading.value
            await imports.pendingImportsFinished()
            #expect(imports.currencyRequest?.question.openCode == "EUR", "as it was read")
            try await windowAppears(imports, s)
            #expect(imports.question != nil && imports.currencyRequest?.question.openCode == "USD")
            #expect(s.store.dashboard?.homeCurrency == T.dollars && s.store.dashboard?.total.expense == 43)
            #expect(HomeCurrency.current == T.dollars && s.store.error == nil)
        }
    }

    /// An import's result that offers "Add up in" names what the app adds up in, also after a choice in Settings of a currency
    /// that isn't in its list. Then there is nothing left to change there.
    @Test func theResultsOfferFollowsTheChoice() async throws {
        try await inPounds {
            let s = try await setup([])
            let imports = imports(s)
            imports.debugImport([Self.tie])
            await imports.importAndWait()
            #expect(imports.banner?.home?.chosen == T.pounds && imports.canChangeHome)
            s.model.pick("CHF")
            await s.model.confirmAsked()?.value
            #expect(imports.banner?.home?.chosen == Self.francs && imports.banner?.home?.among.contains(Self.francs) == false)
            #expect(!imports.canChangeHome)
            await imports.changeHome(to: T.dollars)
            #expect(imports.banner?.home?.chosen == Self.francs && s.model.home == Self.francs)
        }
    }

    private static let tie = Q.camt([("A", "GBP"), ("B", "USD")])

    /// Nobody answered the first file's offer yet: the results after it carry it on, until the person closes it.
    @Test func anOfferStaysThroughTheResultsAfterIt() async throws {
        try await inPounds {
            let s = try await setup([]), imports = imports(s)
            try await s.phone.saveLayout(Q.german)
            imports.debugImport([Self.tie, ImportFile(name: "damaged.zip", data: Data([0x50, 0x4B, 0x03, 0x04, 1, 2, 3])), Q.open])
            await imports.importAndWait()
            let offer = try #require(imports.banner?.home)
            #expect(offer.chosen == T.pounds && imports.canRetry)
            try await imports.confirmCurrency("GBP", goesTo: .new("Second"))
            #expect(imports.banner?.results.contains { $0.added == 2 } == true && imports.banner?.home == offer, "a second file")
            await imports.importPendingFiles()
            #expect(imports.canRetry && imports.banner?.home == offer, "Retry")
            imports.showReceiptResult("Fictional line")
            #expect(imports.banner?.message == "Fictional line" && imports.banner?.home == offer, "a receipt's line")
            await imports.changeHome(to: T.dollars)
            #expect(imports.banner?.home?.chosen == T.dollars && !imports.canChangeHome)
            imports.showReceiptResult("Fictional line")
            #expect(imports.banner?.home == nil, "answered")
        }
    }

    @Test func aClosedOfferIsGone() async throws {
        try await inPounds {
            let s = try await setup([]), imports = imports(s)
            imports.debugImport([Self.tie])
            await imports.importAndWait()
            #expect(imports.banner?.home != nil)
            imports.close()
            imports.showReceiptResult("Fictional line")
            #expect(imports.banner?.home == nil)
        }
    }

    /// Closed while the next file asks: its result covers the first file too, without the offer.
    @Test func aClosedOfferDoesNotComeBack() async throws {
        try await inPounds {
            let s = try await setup([]), imports = imports(s)
            try await s.phone.saveLayout(Q.german)
            imports.debugImport([Self.tie, Q.open])
            await imports.importAndWait()
            #expect(imports.banner?.home != nil && imports.question != nil)
            imports.close()
            try await imports.confirmCurrency("GBP", goesTo: .new("Second"))
            #expect(imports.banner?.results.count == 2 && imports.banner?.home == nil)
        }
    }

    /// Chosen in Settings after the file was stored and before its result: there is nothing left to offer.
    @Test func aChoiceDuringTheImportLeavesNoOffer() async throws {
        try await inPounds {
            let s = try await setup([]), imports = imports(s), gate = TestSuspension()
            s.phone.beforeSort = { try? await gate.sleep() }
            imports.debugImport([Self.tie])
            let reading = Task { await imports.importPendingFiles() }
            await gate.entered()
            s.phone.beforeSort = nil
            s.model.pick("USD")
            await s.model.confirmAsked()?.value
            gate.release()
            await reading.value
            await imports.pendingImportsFinished()
            #expect(imports.banner?.results.first?.added == 2 && imports.banner?.home == nil)
            #expect(try await s.phone.ledger.homeCurrency() == T.dollars)
        }
    }

    /// A window that was open while the currency changed saves what it showed.
    @Test func aCashEntryTypedMeanwhileKeepsTheCurrencyItShowed() async throws {
        try await inPounds {
            let s = try await setup()
            let entry = CashEntryModel(phone: s.phone, today: ReceiptDay.date(T.day)!)
            await entry.load()
            entry.amountText = "7.00"
            #expect(entry.currency == "EUR")
            s.model.pick("GBP")
            await s.model.confirmAsked()?.value
            #expect(entry.currency == "EUR")
            #expect(try #require(await entry.save()).currency == "EUR")
            await s.store.reload()
            #expect(s.store.dashboard?.total.expense == 20, "seven euros don't count in pounds")
        }
    }

    // MARK: a new store in another region

    @Test func aFirstFileInPoundsAndAFirstEntryUnderGreatBritainMakeAStoreInPounds() async throws {
        // A file decides in every region; tests without one are in euros.
        try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
            let s = try await setup([])
            #expect(s.model.home == .euro)
            let imports = imports(s)
            imports.debugImport([Q.bank([("2,00", "GBP"), ("3,00", "EUR"), ("4,00", "GBP")])])
            await imports.importAndWait()
            await imports.confirm(try #require(imports.question), ImportChoice())
            await imports.importAndWait()
            #expect(try await s.phone.ledger.homeCurrency() == T.pounds && HomeCurrency.current == T.pounds)
            #expect(s.store.dashboard?.homeCurrency == T.pounds && s.store.dashboard?.total.expense == 6)
        }
        try await inPounds {
            let s = try await setup([])
            #expect(HomeCurrency.current == T.pounds)
            let entry = CashEntryModel(phone: s.phone, today: ReceiptDay.date(T.day)!)
            await entry.load()
            entry.amountText = "7.00"
            #expect(entry.currency == "GBP")
            _ = try #require(await entry.save())
            await s.store.reload()
            #expect(try await s.phone.ledger.homeCurrency() == T.pounds && s.store.dashboard?.total.expense == 7)
        }
    }

    // MARK: made-up numbers

    /// The app ends Look around and the tour at each of these: their numbers keep the currency they were made in.
    @Test func everyChangeOfTheShownCurrencyIsCounted() async throws {
        try await inPounds {
            let s = try await setup()
            #expect(s.store.homeChanges == 0)
            s.model.pick("GBP")
            await s.model.confirmAsked()?.value
            #expect(s.store.homeChanges == 1)
            await s.store.reload()
            await s.store.homeSettled()
            #expect(s.store.homeChanges == 1)
            // A first file that decides it does the same.
            let new = try await setup([])
            _ = try await new.phone.ledger.add(T.file(Self.rows), account: T.account, fileName: "dollars.csv", home: T.dollars)
            await new.store.homeSettled()
            #expect(new.store.homeChanges == 1 && new.model.home == T.dollars)
        }
    }
}

private extension CurrencyChoiceModel {
    /// Yes to the question that is open; nil without one.
    @discardableResult
    func confirmAsked() -> Task<Void, Never>? { question.flatMap { confirm($0) } }
}
