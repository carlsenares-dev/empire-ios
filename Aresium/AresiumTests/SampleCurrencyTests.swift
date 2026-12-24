import CryptoKit
import Foundation
import Testing
@testable import Aresium

/// `-homeCurrency`: the made-up stores in any home currency, and never the person's own.
@MainActor
@Suite(.serialized)
struct SampleCurrencyTests {
    private typealias T = HomeTest
    private static let yen = HomeCurrency("JPY")!, francs = HomeCurrency("CHF")!
    private static let day = ReceiptDay.date("2025-10-27")!

    /// As the app started with these arguments beside `-samplePhone`, on an iPhone of another region.
    private func launched<R>(_ code: String?, _ arguments: [String] = [], _ body: () async throws -> R) async throws -> R {
        let all = ["Aresium", "-samplePhone"] + arguments + (code.map { ["-homeCurrency", $0] } ?? [])
        return try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
            try await T.open("SE") { try await SampleLaunch.$arguments.withValue(all) { try await body() } }
        }
    }

    private func sample() async throws -> PhoneBackend {
        try await PhoneSample.backend(empty: false, storage: PhoneTest.storage()).backend
    }

    // MARK: the argument

    @Test func onlyAMadeUpStoreHasIt() throws {
        for real in [["Aresium"], ["Aresium", "-homeCurrency", "GBP"], ["Aresium", "-sampleData", "-homeCurrency", "GBP"],
                     ["Aresium", "-homeCurrency", "nonsense"], ["-homeCurrency"]] {
            #expect(try SampleHome.asked(by: real) == nil, "\(real)")
        }
        #expect(try SampleHome.asked(by: ["-samplePhone"]) == .euro)
        #expect(try SampleHome.asked(by: ["-samplePhoneEmpty"]) == .euro)
        #expect(try SampleHome.asked(by: ["-samplePhone", "-homeCurrency", "GBP"]) == T.pounds)
        #expect(try SampleHome.asked(by: ["-homeCurrency", "jpy", "-samplePhoneEmpty"]) == Self.yen)
    }

    @Test(arguments: ["BHD", "BGN", "pounds", "", "-openCurrency"])
    func aCodeThatCannotBeHomeStopsWithAMessage(code: String) {
        #expect(throws: SampleHome.Unusable(code: code)) { try SampleHome.asked(by: ["-samplePhone", "-homeCurrency", code]) }
        #expect(SampleHome.Unusable(code: code).description.hasPrefix("-homeCurrency \(code): "))
    }

    @Test func withoutACodeItStopsToo() {
        #expect(throws: SampleHome.Unusable(code: "")) { try SampleHome.asked(by: ["-samplePhone", "-homeCurrency"]) }
    }

    /// The person's own store opens as if the argument weren't there, also with one that can't be used.
    @Test(arguments: ["GBP", "nonsense"])
    func thePersonsOwnStoreNeverSeesIt(code: String) async throws {
        try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
            try await T.open("SE") {
                try await SampleLaunch.$arguments.withValue(["Aresium", "-homeCurrency", code]) {
                    #expect(SampleHome.currency == nil && HomeProposal.current.code == "SEK")
                    let dashboard = DashboardStore()
                    let holder = PhoneStoreHolder(dashboard: dashboard, defaults: PhoneTest.defaults(), storage: PhoneTest.storage(),
                                                  makeEngine: { try PhoneTest.engine() })
                    await holder.start()
                    let phone = try #require(holder.phone)
                    #expect(try await phone.ledger.homeCurrency() == nil && HomeCurrency.current.code == "SEK")
                    _ = try await phone.importFiles([PhoneTest.vrBank([("02.10.2025", "Fictional Shop", "Books", -1500)])])
                    #expect(try await phone.ledger.settingsForTest() == ["EUR"], "its file decided")
                }
            }
        }
    }

    // MARK: the files

    /// Every made-up file, on a fixed day.
    private static func files() throws -> [ImportFile] {
        func csv(_ name: String, _ text: String) -> ImportFile { ImportFile(name: name, data: Data(text.utf8)) }
        return [PhoneSample.sizedFile(size: 40, now: day), csv("years", PhoneSample.yearsLines(now: day)),
                csv("texts", PhoneSample.bankTextLines(now: day)), csv("odd", PhoneSample.oddLines(now: day)),
                csv("big", PhoneSample.bigLines(euros: 1_250_000, now: day)), ForeignCurrencySample.file(now: day),
                PhoneSample.importCheckOriginal(), PhoneSample.importCheckOriginal(includeCounterparty: false),
                PhoneSample.importCheckFile]
            + [.known, .partial, .break, .failure].flatMap { AccountsSample.files($0, now: day) }
            + (try ["open", "known", "tie", "bhd"].map { try #require(OpenCurrencySample.file($0)) })
            + [try #require(PhoneSample.unknownBankFile())]
    }

    static let euroFiles = "292d735680561b9d44aa802a57c8ff6d630b165e085d271c99bbe17055d5a529"

    /// The bytes from before the samples could be in another currency.
    @Test func inEurosEveryFileKeepsItsBytes() async throws {
        func hash() throws -> String {
            SHA256.hash(data: try Self.files().reduce(Data()) { $0 + Data($1.name.utf8) + $1.data }).map { String(format: "%02x", $0) }.joined()
        }
        #expect(try hash() == Self.euroFiles)
        for code in [nil, "EUR"] {
            let written = try await launched(code) { try hash() }
            #expect(written == Self.euroFiles)
        }
        let pounds = try await launched("GBP") { try hash() }
        #expect(pounds != Self.euroFiles)
    }

    /// The tour writes its file in any currency by itself: both ways give the same one.
    @Test func aFileIsWrittenAsTheToursOwn() async throws {
        let calendar = ReceiptDay.calendar, euros = TourData.bankFile(now: Self.day, calendar: calendar)
        for currency in HomeCurrency.all {
            try await launched(currency.code) {
                #expect(SampleHome.file(euros) == TourData.bankFile(now: Self.day, calendar: calendar, currency: currency), "\(currency.code)")
            }
        }
    }

    @Test func amountsLoseTheirDecimalsWhereThereAreNone() async throws {
        try await launched("JPY") {
            #expect(SampleHome.text(";1.234.567,89;EUR;S;0,05;0,00;") == ";123456789;JPY;S;5;0;")
            #expect(SampleHome.text(#"<Amt Ccy="EUR">1860.00</Amt><Dt>2025-10-01</Dt>"#) == #"<Amt Ccy="JPY">186000</Amt><Dt>2025-10-01</Dt>"#)
            #expect(SampleHome.text("1.234,56 0,05", keepsCents: true) == "123.456,00 5,00")
            #expect(SampleHome.text("A  7,0%     23,88  26.10.2025 NEUROPA") == "A  7,0%     2388  26.10.2025 NEUROPA")
            #expect(SampleHome.amount(27.65) == 2765 && SampleHome.hundredths(6_200) == 620_000)
        }
        try await launched("GBP") {
            #expect(SampleHome.text(";1.234,56;EUR;") == ";1.234,56;GBP;")
            #expect(SampleHome.amount(27.65) == 27.65 && SampleHome.hundredths(6_200) == 6_200)
        }
    }

    @Test(arguments: [("EUR", "CHF", "USD"), ("CHF", "USD", "EUR"), ("USD", "CHF", "EUR"), ("GBP", "CHF", "USD")])
    func theForeignPaymentsAreNeverInTheHomeCurrency(home: String, first: String, second: String) async throws {
        try await launched(home) {
            let read = try await PhoneTest.engine().readBankFile(ForeignCurrencySample.file(now: Self.day).data, layouts: [])
            #expect(read.transactions.map(\.currency) == [first, first, second])
        }
    }

    // MARK: the stores

    /// The launch arguments that fill a store, together where they can be.
    nonisolated static let stores: [[String]] = [
        ["-sampleTourOnly", "-sampleLongName", "-sampleDay31", "-sampleRefund", "-sampleShopLines", "-sampleQuickSort",
         "-sampleSuggestion", "-sampleLoss", "-sampleLargeLoss", "-sampleLarge", "-sampleYears", "-sampleBankTexts", "-sampleBig", "1250000"],
        ["-sampleTourOnly", "-sampleSharedBill", "-samplePaybackGroup", "-sampleFixedCosts", "-sampleNotCounted"],
        ["-sampleTourOnly", "-sampleOdd"], ["-sampleTourOnly", "-sampleSavingsAccount", "Sparkonto", "-sampleMadeUpNames"],
        ["-sampleAccounts", "known"], ["-sampleAccounts", "break"], ["-sampleAccounts", "partial"], ["-sampleAccounts", "failure"],
        ["-sampleSize", "60"],
    ]

    /// Every payment counts, and every number is the euro sample's.
    @Test(arguments: stores)
    func aStoreAddsUpInTheHomeCurrency(arguments: [String]) async throws {
        let plain = try await launched(nil, arguments) { try await Self.numbers(try await sample()) }
        #expect(plain.home == "EUR" && plain.amounts.count > 50 && plain.foreign.isEmpty)
        for home in [T.pounds, Self.yen] {
            try await launched(home.code, arguments) {
                let phone = try await sample(), here = try await Self.numbers(phone), units: Decimal = home.decimals == 0 ? 100 : 1
                #expect(here.home == home.code && here.foreign.isEmpty, "\(here.foreign)")
                var expected = plain.amounts.mapValues { $0 * units }
                // The odd sample's house: the reader takes no amount that long, so it is a tenth there.
                for key in expected.keys where key.contains(PhoneSample.oddHouseSeller) && home.decimals == 0 { expected[key]! /= 10 }
                #expect(here.amounts == expected)
                #expect(here.balances == plain.balances.map { $0.map { $0 * (home.decimals == 0 ? 100 : 1) } })
                #expect(here.links == plain.links.map { $0 * units })
                if home.decimals == 0 { #expect(here.wholeOnly) }
            }
        }
    }

    private struct Numbers {
        var home = "", foreign: Set<String> = [], amounts: [String: Decimal] = [:], links: [Decimal] = [], balances: [Int?] = []
        var wholeOnly = true
    }

    private static func numbers(_ phone: PhoneBackend) async throws -> Numbers {
        let dashboard = try await phone.dashboard(language: .english), payments = try await phone.ledger.allStoredPayments()
        var numbers = Numbers()
        numbers.home = dashboard.homeCurrency.code
        numbers.foreign = Set(payments.map(\.currency)).subtracting([numbers.home])
        for payment in payments {
            let amount = try #require(Decimal(string: payment.amount))
            numbers.amounts["\(payment.bookingDate)|\(payment.counterparty ?? "")|\(payment.text)", default: 0] += amount
            for balance in [payment.amount, payment.balance].compactMap({ $0 }) where !(Decimal(string: balance)?.isWhole ?? false) {
                numbers.wholeOnly = false
            }
        }
        numbers.links = payments.flatMap { $0.paysBack ?? [] }.compactMap { Decimal(string: $0.amount) }.sorted()
        numbers.balances = try await phone.ledger.accounts().sorted { $0.name < $1.name }.map { $0.typedBalance?.cents }
            + [dashboard.accounts?.latest.totalCents]
        #expect(try await phone.ledger.accounts().allSatisfy { ($0.typedBalance?.currency ?? numbers.home) == numbers.home })
        return numbers
    }

    /// The app's own two test files (CAMT and PayPal) stay in euros and count in no total.
    @Test(arguments: ["GBP", "JPY"])
    func theBundledFilesStayInEuros(code: String) async throws {
        try await launched(code) {
            let payments = try await sample().ledger.allStoredPayments(), euros = payments.filter { $0.currency != code }
            #expect(Set(euros.map(\.currency)) == ["EUR"] && Set(euros.map(\.source)) == ["bank", "paypal"], "\(Set(euros.map(\.source)))")
            #expect(payments.count - euros.count > 100)
        }
    }

    @Test(arguments: ["EUR", "GBP", "JPY", "CHF"])
    func anEmptyStoreIsProposedIt(code: String) async throws {
        try await launched(code) {
            let phone = try await PhoneSample.backend(empty: true, storage: PhoneTest.storage()).backend
            #expect(try await phone.ledger.homeCurrency() == nil)
            let store = DashboardStore()
            store.use(phone, home: nil)
            #expect(HomeCurrency.current.code == code)
            // First run's example month is in it.
            let rows = TourData.exampleMonth(catalog: try #require(phone.catalog), language: .english)
            let rent = Money.total(Double(try #require(rows.first).bar.cents) / 100, language: .english)
            #expect(rent == ["EUR": "€900", "GBP": "£900", "JPY": "¥90,000", "CHF": "CHF\u{a0}900"][code])
            // An entry by hand settles on it.
            _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 12, date: "2025-10-02", what: "Fictional"))
            #expect(try await phone.ledger.settingsForTest() == [code])
        }
    }

    // MARK: receipts and cash

    @Test(arguments: ["GBP", "JPY"])
    func receiptsAndCashAreInTheHomeCurrency(code: String) async throws {
        @MainActor func filled() async throws -> (receipts: [LedgerReceipt], cash: [Double], joined: Int) {
            let phone = try await sample()
            try await PhoneSample.addReceipts(phone)
            try await PhoneSample.addCash(phone)
            try await PhoneSample.addShopReceipt(phone)
            try await PhoneSample.addImportQuestions(phone)
            try await PhoneSample.addQuestionPayments(phone)
            let receipts = try await phone.ledger.receipts()
            let months = try #require(try await phone.dashboard(language: .english).cash).months
            return (receipts, months.sorted { $0.key < $1.key }.flatMap { [$0.value.withdrawn, $0.value.spent] },
                    receipts.count { $0.paymentID != nil })
        }
        let plain = try await launched(nil) { try await filled() }
        try await launched(code) {
            let here = try await filled(), units = code == "JPY" ? 100.0 : 1
            #expect(here.receipts.count == plain.receipts.count && here.joined == plain.joined)
            let foreign = here.receipts.filter { $0.currency != code }
            #expect(foreign.map(\.shop) == ["Wrenstile Books"] && foreign.map(\.currency) == [code == "GBP" ? "USD" : "GBP"])
            let totals = { (list: [LedgerReceipt]) in list.filter { $0.shop != "Wrenstile Books" }.map(\.totalValue).sorted() }
            #expect(zip(totals(here.receipts), totals(plain.receipts)).allSatisfy { abs($0 - $1 * units) < 0.001 })
            #expect(!here.receipts.flatMap(\.rows).contains { $0.contains("EUR") })
            #expect(here.cash.count == plain.cash.count && zip(here.cash, plain.cash).allSatisfy { abs($0 - $1 * units) < 0.001 },
                    "\(here.cash) and \(plain.cash)")
        }
    }

    /// The made-up receipts, drawn, read by Vision and by the engine.
    @Test(arguments: [("EUR", 27.65, 8.40), ("GBP", 27.65, 8.40), ("USD", 27.65, 8.40), ("JPY", 2765, 840)])
    func theDrawnReceiptIsInTheHomeCurrency(code: String, total: Double, unsure: Double) async throws {
        try await launched(code, ["-sampleTourOnly"]) {
            let phone = try await sample()
            let reading = try await phone.readReceipt(try await ReceiptReader.read([ReceiptPage(image: ReceiptSample.image())]))
            #expect(reading.total == total && reading.currency == code && reading.method == .card, "\(reading)")
            #expect(reading.currencySource == .stated && reading.date == "2025-10-26")
            let open = try await phone.readReceipt(try await ReceiptReader.read([ReceiptPage(image: ReceiptSample.unsureImage())]))
            #expect(open.total == unsure && open.currency == code, "\(open)")
        }
    }

    // MARK: files that leave a currency open

    @Test(arguments: ["GBP", "JPY", "CHF"], ["open", "known", "layout"])
    func anOpenFileIsAskedAboutInTheHomeCurrency(code: String, kind: String) async throws {
        try await launched(code) {
            let phone = try await PhoneSample.backend(empty: true, storage: PhoneTest.storage()).backend
            let file = try #require(kind == "layout" ? PhoneSample.unknownBankFile() : OpenCurrencySample.file(kind))
            let result = try #require(try await phone.importFiles([file]).first)
            #expect(result.error == nil && result.added == 0)
            let layout = result.readings.first?.layout, choice = ImportChoice(rows: code, layout: layout)
            #expect((kind == "known") == (layout == nil))
            #expect(result.question.map { $0.openCode == code } ?? true)
            let saved = try #require(try await phone.importFiles(attempts: [
                try await phone.confirming(ImportAttempt(file: file, choice: choice))]).first)
            #expect(saved.error == nil && saved.added >= 4, "\(saved)")
            #expect(try await phone.ledger.homeCurrency()?.code == code)
            let payments = try await phone.ledger.allStoredPayments()
            #expect(payments.count { $0.currency == code } == (kind == "known" ? 3 : 4))
            if code == "JPY" {
                #expect(payments.filter { $0.currency == code }.allSatisfy { Decimal(string: $0.amount)?.isWhole == true })
            }
        }
    }

    // MARK: a former home currency

    @Test(arguments: [("GBP", "CHF"), ("JPY", "CHF"), ("CHF", "USD"), ("EUR", "CHF")])
    func aStoreThatAddedUpInAnotherCurrency(code: String, former: String) async throws {
        try await launched(code, ["-sampleTourOnly", "-sampleFormerHome"]) {
            let phone = try await sample(), home = try #require(HomeCurrency(code))
            #expect(try await phone.ledger.settingsForTest() == [code])
            let store = DashboardStore(phone: phone)
            await store.reload()
            let dashboard = try #require(store.dashboard)
            #expect(dashboard.homeCurrency == home && dashboard.transactions.contains { $0.uncountedCurrency == nil })
            // An account with payments only in the former currency; under the euro no line says so.
            let accounts = try await phone.ledger.accounts()
            let travel = try #require(accounts.first { $0.name == FormerHomeSample.travelAccount })
            let household = try #require(accounts.first { $0.name == FormerHomeSample.householdAccount })
            #expect(travel.typedBalance?.currency == former && household.typedBalance?.currency == former)
            let page = try #require(store.accountsPage(language: .english))
            #expect(page.withoutLine == (home == .euro ? nil : "Without Reisekonto: another currency"))
            // The other one counts, but its balance doesn't: a new one asks first.
            let row = try #require(dashboard.accounts?.latest.rows.first { $0.accountId == household.id })
            #expect(row.balanceCents == nil && dashboard.accounts?.latest.rows.contains { $0.accountId == travel.id } == false)
            let sheet = TypedBalanceModel(accountID: household.id, name: household.name, store: store, purpose: .enter(day: nil),
                                          language: .english)
            await sheet.load()
            let replaced = try #require(sheet.replaces)
            #expect(sheet.currency == code && replaced == household.typedBalance)
            #expect(TypedBalanceModel.replaceQuestion(replaced, home: home, language: .english).hasSuffix("(\(former)\u{a0}1,240.50)?"))
            // The entries by hand keep their currency, and the receipt what it cost.
            let receipts = try await phone.ledger.receipts()
            for entry in [FormerHomeSample.entry, FormerHomeSample.received] {
                #expect(receipts.first { $0.shop == entry }?.currency == former)
            }
            let slip = try #require(receipts.first { $0.shop == FormerHomeSample.receipt })
            #expect(slip.currency != code && slip.currency != former && slip.homeAmountCurrency == former && slip.euroAmount == "21.80")
            // It can be exported and restored.
            let empty = try await PhoneSample.backend(empty: true, storage: PhoneTest.storage()).backend
            try await empty.restore(try await phone.export().encoded())
            #expect(try await empty.ledger.homeCurrency() == home)
        }
    }
}

private extension Decimal {
    var isWhole: Bool {
        var value = self, whole = Decimal()
        NSDecimalRound(&whole, &value, 0, .plain)
        return whole == self
    }
}
