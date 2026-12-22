import CryptoKit
import Foundation
import Testing
@testable import Aresium

/// The made-up world of the tour and Look around is in the currency the app shows.
@MainActor
@Suite(.serialized)
struct TourCurrencyTests {
    private typealias T = HomeTest
    private static let yen = HomeCurrency("JPY")!
    private static let now = Calendar.current.date(from: DateComponents(year: 2025, month: 10, day: 27, hour: 12))!
    /// The same on every Mac and iPhone.
    private static let calendar = ReceiptDay.calendar
    private static let day = ReceiptDay.date("2025-10-27")!

    /// The columns of the file's payments.
    private static func rows(_ currency: HomeCurrency) -> [[String]] {
        TourData.sampleCSV(now: day, fillThisMonth: true, calendar: calendar, currency: currency)
            .split(separator: "\n").dropFirst()
            .map { $0.split(separator: ";", omittingEmptySubsequences: false).map(String.init) }
    }

    // MARK: the file

    @Test(arguments: [(true,
                       "269226b2e57c4ad2456789aa23b0c0a6c1b04655183699298643fb6d65be361f"),
                      (false,
                       "bb5fe408739d3ec14422570f6f5f37e69aae7e4576264455d99ca7deaed0e9d2")])
    func inEurosTheFileKeepsItsBytes(filled: Bool, expected: String) {
        let file = TourData.sampleCSV(now: Self.day, fillThisMonth: filled, calendar: Self.calendar)
        #expect(SHA256.hash(data: Data(file.utf8)).map { String(format: "%02x", $0) }.joined() == expected)
        #expect(TourData.sampleCSV(now: Self.day, fillThisMonth: filled, calendar: Self.calendar, currency: .euro) == file)
    }

    /// Every currency someone may add up in: the reader takes each payment in it, as the file states it.
    @Test func everyHomeCurrencysFileIsReadWithAllPaymentsStated() async throws {
        let engine = try PhoneTest.engine()
        let euros = try await engine.readBankFile(TourData.bankFile(now: Self.day, calendar: Self.calendar).data, layouts: [])
        for currency in HomeCurrency.all {
            let file = TourData.bankFile(now: Self.day, calendar: Self.calendar, currency: currency)
            // Another currency is proposed for what the file leaves open, so nothing in it may be open.
            let read = try await engine.readBankFile(file.data, layouts: [], options: ReaderOptions(defaultCurrency: "EUR"))
            let check = try read.checkedCurrencies()
            #expect(read.needsLayout == nil && check.proposedRows == 0, "\(currency.code): \(check)")
            #expect(read.transactions.count == euros.transactions.count, "\(currency.code)")
            #expect(read.transactions.allSatisfy { $0.currency == currency.code && $0.currencyEvidence == .stated }, "\(currency.code)")
            let units: Decimal = currency.decimals == 0 ? 100 : 1
            #expect(zip(read.transactions, euros.transactions).allSatisfy { Decimal(string: $0.amount)! == Decimal(string: $1.amount)! * units },
                    "\(currency.code)")
        }
    }

    @Test func withoutDecimalsAnAmountHasTheCentsAsUnits() {
        let euros = Self.rows(.euro), pounds = Self.rows(T.pounds), yen = Self.rows(Self.yen)
        #expect(euros.map { $0[6] } == pounds.map { $0[6] } && euros.map { $0[9] } == pounds.map { $0[9] })
        #expect(Set(pounds.map { $0[7] }) == ["GBP"] && Set(yen.map { $0[7] }) == ["JPY"])
        let digits = { (amount: String) in amount.filter(\.isNumber).drop { $0 == "0" } }
        for (euro, yen) in zip(euros, yen) {
            for column in [6, 9] {
                #expect(yen[column].allSatisfy { $0.isNumber }, "\(yen[column])")
                #expect(digits(euro[column]) == digits(yen[column]), "\(euro[column]) and \(yen[column])")
            }
        }
        #expect(yen.contains { $0[3] == "Stadtwerke Dornfleth" && $0[6] == "4500" })
    }

    @Test func theExampleMonthLooksRealInEveryCurrency() async throws {
        let catalog = try #require(try await PhoneCountingTests.backend().catalog)
        let shown = { (currency: HomeCurrency) in
            TourData.exampleMonth(catalog: catalog, currency: currency, language: .english)
                .map { Money.total(Double($0.bar.cents) / 100, currency: currency, language: .english) }
        }
        #expect(shown(.euro) == ["€900", "€365", "€100", "€50"])
        #expect(shown(T.pounds) == ["£900", "£365", "£100", "£50"])
        #expect(shown(Self.yen) == ["¥90,000", "¥36,500", "¥10,000", "¥5,000"])
    }

    // MARK: the world

    private static func parent() -> URL { PhoneTest.storage().root }

    /// Look around and the tour beside a person's store in the same currency: the made-up world adds up in it, the
    /// person's store, widgets and symbol stay as they are, also when it is ended while it is made.
    @Test(arguments: ["GBP", "JPY"], [false, true])
    func theWorldAddsUpInTheShownCurrency(code: String, endedWhileMade: Bool) async throws {
        let home = try #require(HomeCurrency(code))
        try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
            // The iPhone's region is another one: only the file decides.
            try await T.open("DE") {
                let person = try await PhoneCountingTests.backend(chosen: ["groceries"])
                _ = try await person.ledger.add(T.file([T.row("own", code)]), account: T.account, fileName: "own.csv", home: home)
                try await person.refresh()
                let widget = WidgetSnapshotPublisher.temporary()
                let own = DashboardStore(phone: person, widgetPublisher: widget)
                await own.reload()
                #expect(HomeCurrency.current == home && own.dashboard?.homeCurrency == home, "\(own.error ?? "")")
                let before = try await person.ledger.export(on: Self.now), widgetBefore = widget.store.load()
                #expect(widgetBefore != nil)

                let parent = Self.parent()
                defer { try? FileManager.default.removeItem(at: parent) }
                var tour: TourModel?
                let model = TourModel.lookAround {
                    if endedWhileMade { tour?.end() }
                    return try await TourWorld.make(in: parent, now: Self.now, currency: .current,
                                                    makeEngine: { try PhoneTest.engine() })
                }
                tour = model
                await model.start()
                if endedWhileMade {
                    #expect(model.phase == .ended && model.world == nil)
                } else {
                    #expect(model.phase == .running, "\(model.phase)")
                    try await Self.expectAll(in: home, try #require(model.world))
                    #expect(HomeCurrency.current == home)
                    model.end()
                }
                #expect((try? FileManager.default.contentsOfDirectory(atPath: parent.path))?.isEmpty ?? true, "its folder is gone")
                #expect(HomeCurrency.current == home && own.dashboard?.homeCurrency == home)
                #expect(try await person.ledger.homeCurrency() == home)
                #expect(try await person.ledger.export(on: Self.now) == before && widget.store.load() == widgetBefore)
            }
        }
    }

    /// Its store, its dashboard, its widgets' numbers and its payback: the totals are the euro world's in this currency.
    private static func expectAll(in home: HomeCurrency, _ world: TourWorld) async throws {
        #expect(try await world.phone.ledger.settingsForTest() == [home.code], "the file decided")
        let dashboard = try #require(world.dashboard.dashboard)
        #expect(dashboard.homeCurrency == home)
        #expect(dashboard.transactions.allSatisfy { $0.uncountedCurrency == nil }, "something counts in no total")
        #expect(world.dashboard.foreignCurrency(month: "2025-10") == nil)
        let parent = parent()
        defer { try? FileManager.default.removeItem(at: parent) }
        let euros = try await TourWorld.make(in: parent, now: now, makeEngine: { try PhoneTest.engine() })
        defer { euros.delete() }
        let plain = try #require(euros.dashboard.dashboard), units = home.decimals == 0 ? 100.0 : 1
        #expect(plain.homeCurrency == .euro)
        for (month, totals) in plain.byMonth {
            let here = try #require(dashboard.byMonth[month])
            #expect(abs(here.expense - totals.expense * units) < 0.01 && abs(here.income - totals.income * units) < 0.01,
                    "\(month): \(here.expense) and \(totals.expense)")
        }
        #expect(dashboard.accounts?.latest.totalCents == plain.accounts?.latest.totalCents.map { $0 * Int(units) })
        // The trip, half of it paid back.
        let tripID = try #require(world.paybackTrip)
        let trip = try #require(try await world.phone.paybackState(for: tripID))
        #expect(trip.direction == .moneyOut && trip.rest == 64 * units, "\(trip)")
        let links = try await world.phone.ledger.payments().flatMap { $0.paysBack ?? [] }
        #expect(links.map(\.payment) == [tripID] && links.map { Double($0.amount) } == [64 * units], "\(links)")
    }

    /// The app's own closure takes what is shown when it starts, not when it is written down.
    @Test func theAppMakesTheWorldInTheShownCurrency() async throws {
        try await T.open("DE") {
            let world = try await HomeCurrency.$scoped.withValue(T.pounds) { try await TourModel.inShownCurrency() }
            defer { world.delete() }
            #expect(world.dashboard.dashboard?.homeCurrency == T.pounds)
        }
    }
}
