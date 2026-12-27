import Foundation
import Testing
import UIKit
@testable import Aresium

/// The home currency's own facts, and every amount the app writes in one.
@MainActor
struct HomeCurrencyTests {
    static let gap = "\u{a0}"
    static func home(_ code: String) throws -> HomeCurrency { try #require(HomeCurrency(code)) }

    // MARK: the currency

    @Test func aCodeIsReadTrimmedAndInCapitals() {
        #expect(HomeCurrency(" gbp ")?.code == "GBP" && HomeCurrency("EUR") == .euro && HomeCurrency("jpy")?.decimals == 0)
        for code in ["BHD", "BGN", "HUF", "XAU", "GB", "", "Pound"] { #expect(HomeCurrency(code) == nil, "\(code)") }
        #expect(HomeCurrency.all.count == 132 && HomeCurrency.all.map(\.code) == HomeCurrency.all.map(\.code).sorted())
    }

    @Test func theDecimalsAreThePlatforms() {
        for currency in HomeCurrency.all {
            let formatter = NumberFormatter()
            formatter.locale = AppLanguage.english.locale
            formatter.numberStyle = .currency
            formatter.currencyCode = currency.code
            #expect(formatter.maximumFractionDigits == currency.decimals, "\(currency.code)")
            #expect(currency.smallestShown == (currency.decimals == 0 ? 0.5 : 0.005))
        }
    }

    @Test(arguments: [("DE", "EUR"), ("GB", "GBP"), ("JP", "JPY"), ("CH", "CHF"), ("BH", "EUR"), ("001", "EUR")])
    func aRegionsCurrency(region: String, code: String) {
        #expect(HomeCurrency.of(region: Locale.Region(region)).code == code)
    }

    @Test func withoutARegionItIsTheEuro() { #expect(HomeCurrency.of(region: nil) == .euro) }

    @Test func theCurrentOneIsTheEuroUntilAnotherIsScoped() throws {
        #expect(HomeCurrency.current == .euro)
        let pound = try Self.home("GBP")
        HomeCurrency.$scoped.withValue(pound) {
            #expect(HomeCurrency.current == pound && Money.precise(5, language: .english) == "£5.00")
        }
        #expect(HomeCurrency.current == .euro)
    }

    @Test func namesAndSymbols() throws {
        let franc = try Self.home("CHF"), krona = try Self.home("SEK"), pound = try Self.home("GBP")
        #expect(franc.name(language: .english) == "Swiss Franc" && franc.name(language: .german) == "Schweizer Franken")
        #expect(pound.name(language: .german) == "Britisches Pfund")
        #expect([franc, krona, pound].map { $0.symbol(language: .english) } == ["CHF", "kr", "£"])
        #expect([franc, krona, pound].map { $0.symbol(language: .german) } == ["CHF", "kr", "£"])
    }

    @Test func everyCoinsSymbolExists() throws {
        #expect(CategorySymbol.name(for: "Coins") == "eurosign.circle" && CategorySymbol.knows("Coins"))
        for currency in HomeCurrency.all {
            let name = CategorySymbol.name(for: "Coins", currency: currency)
            #expect(name == currency.coinsSymbol && UIImage(systemName: name) != nil, "\(currency.code) \(name)")
            #expect(CategorySymbol.name(for: "ShoppingCart", currency: currency) == "cart")
        }
        #expect(try ["GBP", "USD", "JPY", "CHF", "INR", "SEK"].map { try Self.home($0).coinsSymbol }
                == ["sterlingsign.circle", "dollarsign.circle", "yensign.circle", "francsign.circle",
                    "indianrupeesign.circle", "banknote"])
    }

    // MARK: every readable currency

    @Test func theReadableCodesHaveNamesAndAreFound() {
        #expect(ReadableCurrency.codes.count == 156 && ReadableCurrency.codes == ReadableCurrency.codes.sorted())
        #expect(Set(HomeCurrency.all.map(\.code)).isSubset(of: ReadableCurrency.codes))
        #expect(["BHD", "BGN", "HUF"].allSatisfy(ReadableCurrency.codes.contains))
        #expect(ReadableCurrency.name(of: "CHF", language: .english) == "Swiss Franc (CHF)")
        #expect(ReadableCurrency.name(of: "CHF", language: .german) == "Schweizer Franken (CHF)")
        #expect(ReadableCurrency.search("  ", language: .english) == ReadableCurrency.codes)
        #expect(ReadableCurrency.search("chf", language: .english) == ["CHF"])
        #expect(ReadableCurrency.search("ZLOTY", language: .german) == ["PLN"], "Złoty")
        #expect(ReadableCurrency.search("islandische krone", language: .german) == ["ISK"], "Isländische")
        #expect(ReadableCurrency.search("pfund brit", language: .german) == ["GBP"], "words in any order")
        #expect(ReadableCurrency.search("no such currency", language: .english).isEmpty)
    }

    // MARK: amounts

    private static let values = [0, 0.004, 0.005, 0.5, 1, 12.345, 99.5, 1_234.5, 12_345.67, 1_234_567.89]

    @Test(arguments: [AppLanguage.english, .german])
    func preciseIsThePlatformsNarrowFormat(language: AppLanguage) {
        for currency in HomeCurrency.all {
            for value in Self.values {
                let platform = value.formatted(.currency(code: currency.code).presentation(.narrow)
                    .rounded(rule: .toNearestOrAwayFromZero).locale(language.locale))
                    .replacing("\u{200e}", with: "")          // an invisible direction mark before the riyal's sign
                #expect(Money.precise(value, currency: currency, language: language) == platform, "\(currency.code) \(value)")
            }
        }
    }

    @Test func signsStandBeforeTheSymbol() throws {
        let franc = try Self.home("CHF"), yen = try Self.home("JPY"), krona = try Self.home("SEK")
        #expect(Money.precise(-12.5, language: .english) == "-€12.50" && Money.precise(-12.5, language: .german) == "-12,50\(Self.gap)€")
        #expect(Money.precise(-12.5, currency: franc, language: .english) == "-CHF\(Self.gap)12.50")
        #expect(Money.total(-1_234, currency: krona, language: .german) == "-1.234\(Self.gap)kr")
        #expect(Money.signedTotal(-1_234.4, currency: yen, language: .english) == "−¥1,234")
        #expect(Money.signedTotal(0.4, currency: yen, language: .english) == "¥0")
        #expect(Money.transaction(-1_234, currency: yen, language: .english) == "−1,234")
        #expect(Money.transaction(12.4, currency: franc, language: .german) == "+12,40")
    }

    @Test func aHalfGoesUpUnlessAskedOtherwise() {
        #expect(Money.precise(12.345, language: .english) == "€12.35" && Money.precise(0.005, language: .german) == "0,01\(Self.gap)€")
        #expect(Money.precise(12.345, rounding: .halfEven, language: .english) == "€12.34")
        #expect(Money.precise(0.005, rounding: .halfEven, language: .german) == "0,00\(Self.gap)€")
    }

    @Test(arguments: [("EUR", "€0.25", "€126.6K", "126,6\u{a0}Tsd.\u{a0}€"), ("GBP", "£0.25", "£126.6K", "126,6\u{a0}Tsd.\u{a0}£"),
                      ("USD", "$0.25", "$126.6K", "126,6\u{a0}Tsd.\u{a0}$"),
                      ("CHF", "CHF\u{a0}0.25", "CHF\u{a0}126.6K", "126,6\u{a0}Tsd.\u{a0}CHF"),
                      ("SEK", "kr\u{a0}0.25", "kr\u{a0}126.6K", "126,6\u{a0}Tsd.\u{a0}kr"),
                      ("JPY", "¥0", "¥126.6K", "126,6\u{a0}Tsd.\u{a0}¥")])
    func shortAmounts(code: String, small: String, english: String, german: String) throws {
        let home = try Self.home(code)
        #expect(ShortAmount.parts(0.25, currency: home, language: .english) == ShortAmount.Parts(number: small))
        #expect(ShortAmount.parts(126_600, currency: home, language: .english).text == english)
        #expect(ShortAmount.parts(126_600, currency: home, language: .german).text == german)
        #expect(ShortAmount.parts(126_600, currency: home, language: .english).number == "126.6")
    }

    @Test(arguments: [("EUR", "−€0.25", "€0.00", "+€1,234.56", "minus €0.25"), ("GBP", "−£0.25", "£0.00", "+£1,234.56", "minus £0.25"),
                      ("USD", "−$0.25", "$0.00", "+$1,234.56", "minus $0.25"),
                      ("CHF", "−CHF\u{a0}0.25", "CHF\u{a0}0.00", "+CHF\u{a0}1,234.56", "minus CHF\u{a0}0.25"),
                      ("SEK", "−kr\u{a0}0.25", "kr\u{a0}0.00", "+kr\u{a0}1,234.56", "minus kr\u{a0}0.25"),
                      ("JPY", "¥0", "¥0", "+¥1,235", "¥0")])
    func accountAmounts(code: String, small: String, zero: String, more: String, spoken: String) throws {
        let home = try Self.home(code)
        #expect(AccountsPage.balance(-25, currency: home, language: .english) == small)
        #expect(AccountsPage.preciseBalance(-25, currency: home, language: .english) == small)
        #expect(AccountsPage.preciseSigned(0, currency: home, language: .english) == zero)
        #expect(AccountsPage.preciseSigned(123_456, currency: home, language: .english) == more)
        #expect(AccountsPage.spokenPrecise(-25, currency: home, language: .english) == spoken)
        let mark = home.symbol(language: .german)
        #expect(AccountsPage.balance(-123_400, currency: home, language: .german) == "−1.234\(Self.gap)\(mark)")
        #expect(AccountsPage.signed(123_400, currency: home, language: .german) == "+1.234\(Self.gap)\(mark)")
    }

    // MARK: without decimals nothing shows cents

    @Test func figuresWithoutDecimals() throws {
        let yen = try Self.home("JPY")
        let month = MonthResult(orZero: Totals(expense: 0.6, income: 1.4, categories: [], incomeBuckets: []), soFar: false)
        #expect(StatementFigures(month, currency: .euro, language: .english).withCents)
        let figures = StatementFigures(month, currency: yen, language: .english)
        #expect(!figures.withCents && figures.income == "+¥1" && figures.expenses == "−¥1" && figures.result == "+¥1")
        #expect(Cents.signed(-40, withCents: true, currency: yen, language: .english) == "¥0")
        #expect(Cents.unsigned(5_000, withCents: true, currency: yen, language: .german) == "50\(Self.gap)¥")
        #expect(Money.totalOrCents(0.12, currency: yen, language: .english) == "¥0")
        let bar = try #require(IncomeBar(side: .expenses, income: 100_000, expenses: 100_040, rows: [], withCents: true,
                                         currency: yen, language: .english))
        #expect(bar.caption == .left("¥0"), "a difference that reads as nothing is nothing left")
    }

    @Test func amountsUnderHalfAUnitReadAsZero() throws {
        let yen = try Self.home("JPY")
        #expect(PaymentDays.totalText(-0.4, currency: yen, language: .english) == "0" && PaymentDays.totalText(-0.004, language: .english) == "0.00")
        #expect(CashRowWording.line(unaccounted: 0.4, currency: yen, language: .english) == "Withdrawals, cash received and spent")
        #expect(CashRowWording.line(unaccounted: 300, currency: yen, language: .english) == "¥300 without receipts")
        let point = ChartPoint(index: 0, label: "Oct", value: -0.4)
        #expect(ChartReading.chip(point, signed: true, currency: .euro, language: .english).amount == "−€0.40")
        #expect(!ChartReading.chip(point, signed: true, currency: yen, language: .english).amount.hasPrefix("−"))
    }

    @Test(arguments: [1.0, 2, 3, 4, 5, 6, 11, 120])
    func aGraphInYenNeverRepeatsALabel(highest: Double) throws {
        let yen = try Self.home("JPY")
        try HomeCurrency.$scoped.withValue(yen) {
            for lowest in [0, -highest] {
                let points = [ChartPoint(index: 0, label: "Sep", value: lowest), ChartPoint(index: 1, label: "Oct", value: highest)]
                let graph = MonthGraph(points: points, chosen: nil)
                let labels = graph.grid.map { graph.gridLabel($0, language: .english) }
                #expect(!labels.isEmpty && Set(labels).count == labels.count && !graph.gridShowsCents, "\(labels)")
                #expect(graph.grid.allSatisfy { $0 == $0.rounded() } && graph.top >= highest)
            }
        }
        #expect(MonthGraph.leastStep(.euro) == 0.01 && MonthGraph.leastStep(yen) == 1)
    }

    // MARK: foreign amounts

    @Test func aPaymentIsForeignUnlessItIsInTheHomeCurrency() throws {
        let pound = try Self.home("GBP")
        #expect(ForeignMoney.payment(-25, currency: "EUR", language: .english) == "−25.00")
        #expect(ForeignMoney.payment(-25, currency: nil, home: pound, language: .english) == "−25.00")
        #expect(ForeignMoney.payment(-25, currency: "GBP", home: pound, language: .english) == "−25.00")
        #expect(ForeignMoney.payment(-25, currency: "EUR", home: pound, language: .english) == "−EUR\(Self.gap)25.00")
        #expect(ForeignMoney.payment(25, currency: "GBP", language: .german) == "+25,00\(Self.gap)GBP")
    }

    private static func receipt(_ total: String, _ currency: String, euros: String? = nil) -> LedgerReceipt {
        LedgerReceipt(id: "fictional", date: "2025-10-03", time: nil, shop: "Fictional Museum", total: total, currency: currency,
                      euroAmount: euros, method: euros == nil ? .card : .cash, category: nil, categorySource: .none, rows: [],
                      from: "text", paymentID: nil, created: .distantPast)
    }

    @Test func aForeignReceiptsPageHasTheCodeAndItsRowReadsAsPrinted() {
        let franc = Self.receipt("25.00", "CHF"), dollar = Self.receipt("25.00", "USD"), euro = Self.receipt("25.00", "EUR")
        #expect(ReceiptPageWording.amount(franc, language: .english) == "−CHF\(Self.gap)25.00")
        #expect(ReceiptPageWording.amount(franc, language: .german) == "−25,00\(Self.gap)CHF")
        #expect(ReceiptPageWording.amount(dollar, language: .english) == "−USD\(Self.gap)25.00")
        #expect(ReceiptPageWording.amount(euro, language: .english) == "−25.00")
        #expect(ReceiptSummaryRow.total(franc, language: .english) == "−CHF\(Self.gap)25.00")
        #expect(ReceiptSummaryRow.total(franc, language: .german) == "−25,00\(Self.gap)CHF")
        #expect(ReceiptSummaryRow.total(dollar, language: .german) == "−25,00\(Self.gap)$")
        #expect(ReceiptSummaryRow.total(euro, language: .english) == "−25.00")
        #expect(ReceiptPageWording.homeAmount(Self.receipt("25.00", "CHF", euros: "26.40"), language: .english) == "€26.40 in euros")
    }

    @Test func aBookingsBalanceReadsAsBefore() throws {
        func balance(_ currency: String, _ value: String, _ language: AppLanguage) throws -> String {
            let payment = LedgerPayment(id: "fictional", account: "fictional", source: "bank", externalId: "1",
                                        bookingDate: "2025-10-03", amount: "-25.00", currency: currency, text: "Fictional",
                                        balance: value, category: nil, categorySource: .none, extraCategories: [], sequence: 1,
                                        bankBalance: value)
            return try #require(ImportPresentation.fields(payment, comparing: [], language: language)
                .first { $0.id == .balance }).value
        }
        #expect(try balance("CHF", "1234.50", .english) == "CHF\(Self.gap)1,234.50")
        #expect(try balance("CHF", "-1234.50", .german) == "-1.234,50\(Self.gap)CHF")
        #expect(try balance("EUR", "-1234.50", .english) == "-€1,234.50")
        #expect(try balance("EUR", "12.345", .german) == "12,34\(Self.gap)€")
    }

    // MARK: typing

    @Test(arguments: [("27.5", 27.5), ("1.027,65", 1_027.65), ("£12", 12), ("€ 12", 12), ("EUR 12", 12), ("1'234.50", 1_234.5),
                      ("12.", 12), ("1.234", 1_234)])
    func aReceiptsTotalInEuros(text: String, value: Double) {
        #expect(ReceiptAmount.read(text) == .value(value) && ReceiptAmount.typed(text) == value)
    }

    @Test func whatIsNoTotal() throws {
        let yen = try Self.home("JPY")
        for home in [HomeCurrency.euro, yen] {
            #expect(ReceiptAmount.read("", currency: home) == .empty && ReceiptAmount.read(" ", currency: home) == .empty)
            #expect(ReceiptAmount.read("abc", currency: home) == .noNumber && ReceiptAmount.read("0", currency: home) == .noNumber)
        }
        #expect(ReceiptAmount.read("12.5", currency: yen) == .noDecimals && ReceiptAmount.read("1,234.50", currency: yen) == .noDecimals)
        #expect(ReceiptAmount.typed("12.5", currency: yen) == nil)
        #expect(ReceiptAmount.read("1,234", currency: yen) == .value(1_234) && ReceiptAmount.read("¥ 1.234.567", currency: yen) == .value(1_234_567))
        #expect(ReceiptAmount.read("$12.50", currency: try Self.home("GBP")) == .value(12.5), "letters and signs are passed over")
    }

    /// Dinars have three decimals; everything else reads as before.
    @Test(arguments: [("12.345", 12.345), ("12,345", 12.345), ("12.34", 12.34), ("12", 12), ("1.234,500", 1_234.5),
                      ("1,234.500", 1_234.5), ("1.234.567", 1_234_567), ("KWD 0.125", 0.125)])
    func threeDecimals(text: String, value: Double) {
        for code in ["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"] {
            #expect(ReceiptAmount.read(text, currency: .digits(of: code)) == .value(value), "\(code)")
        }
    }

    @Test func threeDecimalsChangeNoOtherCurrency() throws {
        for code in ["EUR", "GBP", "CHF", "XYZ"] {
            #expect(ReceiptAmount.read("12.345", currency: .digits(of: code)) == .value(12_345), "\(code)")
        }
        #expect(HomeCurrency("KWD") == nil && !HomeCurrency.all.contains { $0.decimals == 3 }, "never a home currency")
        #expect(HomeCurrency.digits(of: "JPY") == HomeCurrency("JPY") && HomeCurrency.digits(of: "XYZ") == .euro)
        #expect(ReceiptAmount.stored(12.345) == "12.35" && ReceiptAmount.stored(12.345, currency: "KWD") == "12.345")
        #expect(ReceiptAmount.stored(12.34, currency: "KWD") == "12.34" && ReceiptAmount.stored(77, currency: "KWD") == "77.00")
    }

    @Test func whatIsNoAmountInAnyCurrency() {
        for code in ["EUR", "JPY", "KWD"] {
            #expect(ReceiptAmount.read("12.0000", currency: .digits(of: code)) == .noNumber, "\(code)")
            #expect(ReceiptAmount.read(String(repeating: "9", count: 308), currency: .digits(of: code)) == .noNumber, "\(code)")
        }
    }

    /// Two numbers in one field, or a date, a phone number, an account number or a reference: no amount in any currency.
    @Test(arguments: ["12.3415.50", "12,3415,50", "12,34 56,78", "12.34 56.78", "12.34.56", "31.12.26", "12 EUR 50", "12 34",
                      "0171 234 567", "+44 20 7946 0000", "GB00 QUAR 0000 0012 3456 78", "0,004", "1,23,456", "1.234,567.89",
                      "99999999999999999", "1000000000", "1.000.000.000,00", "12\n50", "£12 £345", "31/12/26", "12-34-56", "12€50", "2 x 12,50"])
    func severalNumbersAreNoAmount(text: String) throws {
        for home in [HomeCurrency.euro, try Self.home("GBP"), try Self.home("JPY"), .digits(of: "KWD")] where !(text == "0,004" && home.decimals == 3) {
            #expect(ReceiptAmount.typed(text, currency: home) == nil)
        }
        #expect(ReceiptAmount.read(text) == .noNumber)
    }

    /// Every ordinary way to write an amount stays, also with a space beside the decimal separator.
    @Test(arguments: [("12, 50", 12.5), ("12 .50 €", 12.5), ("1 234 567,89", 1_234_567.89), ("1\u{202f}234,56 €", 1_234.56),
                      ("CHF 1’234.50", 1_234.5), ("$1,234.56", 1_234.56), ("1234567,89", 1_234_567.89), (",5", 0.5), ("5,", 5),
                      ("0,50", 0.5), ("007", 7), ("Fr. 1’234.50", 1_234.5), ("Fr. 12.–", 12), ("Fr. 12", 12), ("Fr.12.50", 12.5), ("€ ,5", 0.5),
                      (", 50 €", 0.5), ("CHF . 50", 0.5), ("Fr. 50", 50), ("1\u{2009}234,56 €", 1_234.56), ("$1\u{2007}234.56", 1_234.56),
                      ("CHF 1′234.50", 1_234.5), ("1,234.", 1_234), ("1.234,–", 1_234),
                      ("12,- €", 12), ("-€5", 5), ("(12.50)", 12.5), ("1.234.", 1_234), ("999.999.999,99", 999_999_999.99)])
    func ordinaryAmountsStay(text: String, value: Double) {
        #expect(ReceiptAmount.read(text) == .value(value))
    }

    @Test func aClosedWholeAmountHasNoThousandths() {
        let dinar = HomeCurrency.digits(of: "KWD")
        #expect(ReceiptAmount.read("KWD 1,234.", currency: dinar) == .value(1_234))
        #expect(ReceiptAmount.read("1.234,– KWD", currency: dinar) == .value(1_234))
        #expect(ReceiptAmount.read("1,234 KWD", currency: dinar) == .value(1.234))
    }

    /// The largest amount one can save, twice at one shop, still fits every sum.
    @Test func theLimitIsTheEnginesOwn() {
        #expect(ReceiptAmount.typed("999999999.99") != nil && ReceiptAmount.typed("999999999.999") == nil)
        #expect(ReceiptAmount.limit * 100 * 1_000_000 < Double(Int.max))
    }

    @Test func fieldsAndPlaceholders() throws {
        let yen = try Self.home("JPY"), franc = try Self.home("CHF")
        #expect(ReceiptAmount.field(1_234.5, language: .german) == "1234,50" && ReceiptAmount.field(1_234, currency: yen, language: .german) == "1234")
        #expect(ReceiptAmount.placeholder(language: .english) == "0.00" && ReceiptAmount.placeholder(currency: franc, language: .german) == "0,00")
        #expect(ReceiptAmount.placeholder(currency: yen, language: .english) == "0")
        #expect(TypedBalanceAmount.field(-123_400, currency: yen, language: .english) == "-1234")
        #expect(TypedBalanceAmount.placeholder(currency: yen, language: .german) == "0" && TypedBalanceAmount.placeholder(language: .german) == "0,00")
    }

    @Test(arguments: [("1'234.50", 123_450), ("1’234,50", 123_450), ("1'234'567", 123_456_700), ("-1'234 €", -123_400)])
    func apostrophesGroupABalancesThousands(text: String, cents: Int) throws {
        #expect(TypedBalanceAmount.read(text) == .value(cents))
        #expect(TypedBalanceAmount.cents(text.replacing("€", with: "CHF"), currency: try Self.home("CHF")) == cents)
    }

    @Test(arguments: ["1'23", "'123", "123'", "1'234.567", "12'34", "1''234", "1.234'567", "1'234 567"])
    func anApostropheElsewhereIsNoBalance(text: String) {
        #expect(TypedBalanceAmount.read(text) == .noNumber)
    }

    @Test(arguments: [("GBP 12", "GBP"), ("gbp12", "GBP"), ("£12", "GBP"), ("12 £", "GBP"), ("12 gbp", "GBP"), ("chf 12.00", "CHF"),
                      ("12 Chf", "CHF"), ("KR 12", "SEK"), ("12 sek", "SEK"), ("¥12", "JPY"), ("12 JPY", "JPY"), ("€12", "EUR")])
    func aBalanceTakesItsOwnCurrency(text: String, code: String) throws {
        #expect(TypedBalanceAmount.read(text, currency: try Self.home(code)) == .value(1_200))
    }

    @Test(arguments: [("EUR 12", "EUR"), ("12 EUR", "EUR"), ("£12", "EUR"), ("€12", "GBP"), ("EUR 12", "GBP"), ("$12", "CHF"),
                      ("£12£", "GBP"), ("£", "GBP"), ("GBP £12", "GBP"), ("1£2", "GBP"), ("12 kr", "CHF"), ("£-£12", "GBP")])
    func aBalanceRefusesAnyOther(text: String, code: String) throws {
        #expect(TypedBalanceAmount.read(text, currency: try Self.home(code)) == .noNumber)
    }

    @Test func signsStandBesideTheCurrency() throws {
        let pound = try Self.home("GBP")
        for text in ["-£12.50", "£-12.50", "−GBP 12.50", "GBP -12.50", "-12.50 GBP", "-12,5 £"] {
            #expect(TypedBalanceAmount.cents(text, currency: pound) == -1_250, "\(text)")
        }
    }

    @Test func aBalanceWithoutDecimals() throws {
        let yen = try Self.home("JPY")
        #expect(TypedBalanceAmount.read("1,234", currency: yen) == .value(123_400), "kept in hundredths")
        #expect(TypedBalanceAmount.read("0", currency: yen) == .value(0) && TypedBalanceAmount.read(" ", currency: yen) == .empty)
        #expect(["12.5", "12,50", "1,234.50", "¥12.5"].allSatisfy { TypedBalanceAmount.read($0, currency: yen) == .noDecimals })
        #expect(TypedBalanceAmount.cents("12.5", currency: yen) == nil)
        #expect(["1,2,3", "abc", "12 34"].allSatisfy { TypedBalanceAmount.read($0, currency: yen) == .noNumber })
        #expect(TypedBalanceAmount.read("") == .empty && TypedBalanceAmount.read("12a") == .noNumber)
    }
}
