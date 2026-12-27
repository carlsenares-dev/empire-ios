import Foundation
import Testing
@testable import Aresium

struct AccountsPageTests {

    @Test func anUnknownTotalOrBalanceNeverShowsAsZero() throws {
        let page = try #require(Self.page(Self.partial()))
        #expect(page.chartMode == .change)
        #expect(page.header == AccountsPage.Header(amount: "+€4,925", caption: "since April"))

        let accounts = try #require(page.accountsAt("2025-11"))
        #expect(accounts.heading == "Accounts on 30\u{a0}November, 1 of 3 known")
        #expect(accounts.day == "2025-11-30", "where Add balance opens the sheet")
        let unknown = try #require(accounts.rows.first { $0.id == "tr" })
        #expect(unknown.balance == nil)
        #expect(unknown.source == .unknown && unknown.sourceLine == "Balance unknown")
        #expect(!accounts.rows.compactMap(\.balance).contains { $0 == "€0" || $0 == "€0.00" })

        let row = page.numbersRow("2025-11")
        #expect(row.total == "—" && row.caption == "1 of 3 known")
        #expect(row.change == "+€647 in November")
        // The calm way to the missing balances, by name ("pp" has none here, so the plain word).
        #expect(row.prompt == "Add balances for Sample Vault and Account")
        #expect(row.spoken == "Accounts, Balance unknown, 1 of 3 known, plus €647 in November, Add balances for Sample Vault and Account")
        #expect(page.balancePrompt(["tr"]) == "Add a balance for Sample Vault")
        #expect(page.balancePrompt([]) == nil)
    }

    @Test func noHeaderAmountWhenNeitherTotalNorTodaysChangeIsKnown() throws {
        // Today's month is missing from the months: no change since the start to show either.
        let page = try #require(Self.page(Self.projection(latest: Self.point("2025-12-02", total: nil),
                                                          months: ["2025-11": Self.month("2025-11-30")])))
        #expect(page.header == AccountsPage.Header(amount: nil, caption: nil))
    }

    @Test func aKnownTotalShowsWithItsDay() throws {
        let page = try #require(Self.page(Self.allKnown()))
        #expect(page.chartMode == .total)
        #expect(page.header == AccountsPage.Header(amount: "€9,105", caption: "on 2\u{a0}December"))
        #expect(page.numbersRow("2025-11").total == "€9,105" && page.numbersRow("2025-11").caption == "on 2\u{a0}Dec")
        #expect(page.accountsAt("2025-10")?.heading == "Accounts on 31\u{a0}October")
    }

    @Test func aNegativeBalanceHasItsMinusBeforeTheCurrency() {
        #expect(AccountsPage.balance(-12_000, language: .english) == "−€120")
        #expect(AccountsPage.balance(-12_000, language: .german) == "−120\u{a0}€")
        #expect(AccountsPage.balance(0, language: .english) == "€0")
        #expect(AccountsPage.preciseBalance(-12_050, language: .english) == "−€120.50")
        #expect(AccountsPage.preciseBalance(-12_050, language: .german) == "−120,50\u{a0}€")
        #expect(AccountsPage.preciseSigned(0, language: .english) == "€0.00")
        #expect(AccountsPage.preciseSigned(5, language: .english) == "+€0.05")
    }

    /// Under €1 a balance shows its cents, and one below 0 keeps its minus however small.
    @Test func aBalanceUnderOneEuroKeepsItsSign() {
        let english: [(Int, String)] = [(-1, "−€0.01"), (-25, "−€0.25"), (-49, "−€0.49"), (-50, "−€0.50"),
                                        (-12_000, "−€120"), (0, "€0"), (25, "€0.25")]
        for (cents, shown) in english {
            #expect(AccountsPage.balance(cents, language: .english) == shown, "\(cents)")
        }
        let german: [(Int, String)] = [(-1, "−0,01\u{a0}€"), (-25, "−0,25\u{a0}€"), (-49, "−0,49\u{a0}€"),
                                       (-50, "−0,50\u{a0}€"), (-12_000, "−120\u{a0}€"), (0, "0\u{a0}€"),
                                       (25, "0,25\u{a0}€")]
        for (cents, shown) in german {
            #expect(AccountsPage.balance(cents, language: .german) == shown, "\(cents)")
        }
        #expect(MonthGraph.amount(-0.25, language: .english) == "−€0.25", "VoiceOver's point reads it the same")
    }

    // MARK: - the month's card

    @Test func ownTransfersAndCountedDifferentlyOnlyWhenNotZero() throws {
        let page = try #require(Self.page(Self.allKnown()))
        let november = try #require(page.card("2025-11"))
        #expect(november.lines.map(\.title) == ["Result", "Savings & investing"])
        #expect(november.lines[1].detail == nil)

        let october = try #require(page.card("2025-10"))
        #expect(october.heading == "October")
        #expect(october.lines.map(\.title) == ["Result", "Savings & investing", "Own transfers", "Counted differently"])
        #expect(october.lines[2].amount == "+€300.00" && october.lines[2].detail == "€50.00 out, €350.00 in")
        #expect(october.lines[3].amount == "+€102.00" && october.lines[3].detail == "+€42.00 paid back, +€60.00 cash")
        #expect(october.lines[3].spoken == "Counted differently, plus €102.00, +€42.00 paid back, +€60.00 cash")
        #expect(october.onAccounts.title == "On the accounts" && october.onAccounts.amount == "+€665.00")
    }

    @Test func countedDifferentlyNamesOnlyItsNonZeroPartsAndCashIsReceiptsPlusCoveredCash() throws {
        let month = Self.month("2025-10-31", receiptAndCash: 9_000, coveredCash: -3_000, paypalTiming: -1_000)
        let page = try #require(Self.page(Self.projection(latest: Self.point("2025-12-02", total: nil),
                                                          months: ["2025-10": month])))
        let line = try #require(page.card("2025-10")?.lines.last)
        #expect(line.title == "Counted differently" && line.amount == "+€50.00")
        #expect(line.detail == "+€60.00 cash, −€10.00 PayPal, another month")
    }

    @Test func savingsPaidInAndOutOnlyWhenBothMoved() throws {
        let both = Self.month("2025-08-31", savings: 25_000, savingsOut: 25_000, savingsIn: 50_000)
        let oneWay = Self.month("2025-09-30", savings: -25_000, savingsOut: 25_000)
        let page = try #require(Self.page(Self.projection(latest: Self.point("2025-12-02", total: nil),
                                                          months: ["2025-08": both, "2025-09": oneWay])))
        #expect(page.card("2025-08")?.lines[1].detail == "€250.00 paid in, €500.00 paid out")
        #expect(page.card("2025-08")?.lines[1].amount == "+€250.00")
        #expect(page.card("2025-09")?.lines[1].detail == nil)
        #expect(page.card("2025-09")?.lines[1].amount == "−€250.00")
    }

    @Test func fromAndToOnlyWhenBothEndsAreKnown() throws {
        let both = Self.month("2025-09-30", total: 685_000, opening: 618_500, booked: 66_500)
        let noOpening = Self.month("2025-10-31", total: 750_000, opening: nil, booked: 65_000)
        let noClosing = Self.month("2025-11-30", total: nil, opening: 750_000, booked: 64_700)
        let page = try #require(Self.page(Self.projection(latest: Self.point("2025-12-02", total: nil),
            months: ["2025-09": both, "2025-10": noOpening, "2025-11": noClosing])))
        #expect(page.card("2025-09")?.onAccounts.detail == "From €6,185.00 to €6,850.00")
        #expect(page.card("2025-10")?.onAccounts.detail == nil)
        #expect(page.card("2025-11")?.onAccounts.detail == nil)
        #expect(page.card("2025-11")?.onAccounts.amount == "+€647.00")
    }

    @Test func fromAndToOnlyWhenTheEndsLieTheBookedChangeApart() throws {
        let conflicting = Self.month("2025-09-30", total: 5_000, opening: 10_000, booked: -1_000, result: -1_000)
        // One cent apart is a contradiction too.
        let centOff = Self.month("2025-10-31", total: 8_999, opening: 10_000, booked: -1_000, result: -1_000)
        // The control: the ends lie exactly the booked change apart.
        let consistent = Self.month("2025-11-30", total: 9_000, opening: 10_000, booked: -1_000, result: -1_000)
        // The running month is held to the same rule (the engine leaves bookings after today out of both, so this guards
        // against any other cause).
        let running = Self.month("2025-12-02", total: 9_000, opening: 10_000, booked: -1_500, result: -1_500)
        let months = ["2025-09": conflicting, "2025-10": centOff, "2025-11": consistent, "2025-12": running]
        let page = try #require(Self.page(Self.projection(latest: Self.point("2025-12-02", total: 9_000), months: months)))

        let september = try #require(page.card("2025-09")?.onAccounts)
        #expect(september.amount == "−€10.00" && september.detail == nil)
        #expect(september.spoken == "On the accounts, minus €10.00")
        #expect(page.card("2025-10")?.onAccounts.detail == nil)
        #expect(page.card("2025-11")?.onAccounts.detail == "From €100.00 to €90.00")
        #expect(page.card("2025-11")?.onAccounts.spoken == "On the accounts, minus €10.00, From €100.00 to €90.00")
        let december = try #require(page.card("2025-12"))
        #expect(december.heading == "December so far")
        #expect(december.onAccounts.amount == "−€15.00" && december.onAccounts.detail == nil)

        let german = try #require(Self.page(Self.projection(latest: Self.point("2025-12-02", total: 9_000), months: months),
                                            language: .german))
        #expect(german.card("2025-09")?.onAccounts.detail == nil)
        #expect(german.card("2025-11")?.onAccounts.detail == "Von 100,00\u{a0}€ auf 90,00\u{a0}€")
    }

    @Test func theRunningMonthIsSoFarAndALeftOutMonthSaysSo() throws {
        let page = try #require(Self.page(Self.allKnown(), months: [Self.dashboardMonth("2025-10", leftOut: true)]))
        #expect(page.card("2025-12")?.heading == "December so far")
        #expect(page.card("2025-10")?.heading == "October, left out")
    }

    // MARK: - unavailable

    @Test func anEngineFailureIsTheUnavailableStateNeverAPartialCard() throws {
        var failed = Self.allKnown()
        failed["error"] = ["code": "reconciliationMismatch", "monthKey": "2025-10"]
        #expect(Self.page(failed) == nil)
        failed["error"] = ["code": "missingAccountId", "paymentId": "p1"]
        #expect(Self.page(failed) == nil)
        #expect(AccountsPage(nil, names: [:], months: [], savings: "S", ownTransfers: "O") == nil)
        #expect(Self.page(Self.projection(latest: Self.point("2025-12-02", total: nil), months: [:])) == nil)
    }

    // MARK: - the graph

    @Test func theTotalLinePartsAtAnUnknownMonthAndALeftOutOne() throws {
        let page = try #require(Self.page(Self.gaps(), months: [Self.dashboardMonth("2025-11", leftOut: true)]))
        #expect(page.chartMode == .total)
        let points = page.chart
        #expect(points.map(\.index) == [0, 1, 3, 5])
        #expect(points.map(\.segment) == [0, 0, 1, 2])
        #expect(points.map(\.value) == [5_000, 5_500, 6_500, 7_000])
        #expect(points.map(\.running) == [false, false, false, true])
        #expect(ChartStretches.segments(points).map { $0.points.map(\.index) } == [[0, 1], [3], [5]])
        #expect(page.axis.map(\.index) == [0, 1, 2, 3, 4, 5])
        #expect(page.spoken("2025-09") == "September 2025")
        #expect(page.spoken("2025-08") == "August 2025, €5,500")
    }

    @Test func theTotalLinePartsAtAnUnknownDayBetweenTwoMonthEnds() throws {
        var projection = Self.gaps()
        projection["absolutePoints"] = [["asOf": "2025-07-31", "totalCents": 500_000],
                                        ["asOf": "2025-08-14", "totalCents": NSNull()],
                                        ["asOf": "2025-08-31", "totalCents": 550_000],
                                        ["asOf": "2025-09-30", "totalCents": 600_000],
                                        ["asOf": "2025-10-31", "totalCents": 650_000],
                                        ["asOf": "2025-11-30", "totalCents": 680_000],
                                        ["asOf": "2025-12-02", "totalCents": 700_000]]
        let page = try #require(Self.page(projection))
        #expect(page.chart.map(\.segment) == [0, 1, 1, 1, 1, 1])
    }

    @Test func theChangeLineHasASignAndOnlyLeftOutMonthsPartIt() throws {
        let page = try #require(Self.page(Self.partial(), months: [Self.dashboardMonth("2025-10", leftOut: true)]))
        #expect(page.chartMode == .change)
        #expect(page.chart.map(\.index) == [0, 2, 3])
        #expect(page.chart.map(\.segment) == [0, 1, 1])
        #expect(page.spoken("2025-11") == "November 2025, plus €4,800")
        #expect(ChartReading.chip(page.chart[1], signed: true, language: .english).amount == "+€4,800.00")
    }

    // MARK: - the accounts at the month's end

    @Test func everyRowHasItsMonthsChangeKnownOrNot() throws {
        let page = try #require(Self.page(Self.partial()))
        let rows = try #require(page.accountsAt("2025-11")?.rows)
        #expect(rows.map(\.change) == ["+€524.00", "+€150.00", "−€27.00"])
        #expect(rows.map(\.balance) == ["€4,928.00", nil, nil])
        #expect(rows[0].spokenChange == "plus €524.00 in November")
        #expect(rows[0].source == .file(day: "2025-11-30") && rows[0].sourceLine == "From the file, 30\u{a0}November")
        #expect(rows.map(\.name) == ["Sample Bank", "Sample Vault", "Account"])
    }

    @Test func aTypedBalanceSaysItIsCountedOn() throws {
        let page = try #require(Self.page(Self.allKnown()))
        let rows = try #require(page.accountsAt("2025-11")?.rows)
        #expect(rows[1].source == .typed && rows[1].sourceLine == "Worked out from what you typed")
        #expect(rows[1].editsTypedBalance && !rows[0].editsTypedBalance)
    }

    @Test func everyAccountWithATypedBalanceHasThePen() throws {
        let page = try #require(Self.page(Self.partial(), typedBalances: ["vr", "tr"]))
        let rows = try #require(page.accountsAt("2025-11")?.rows)
        #expect(rows[0].source == .file(day: "2025-11-30") && rows[0].balance == "€4,928.00")
        #expect(rows.map(\.editsTypedBalance) == [true, true, false])
        #expect(try #require(Self.page(Self.partial())?.accountsAt("2025-11")?.rows).allSatisfy { !$0.editsTypedBalance })
    }

    @Test func monthsStepAndOpenWhereTheyCan() throws {
        let page = try #require(Self.page(Self.allKnown()))
        #expect(page.opening("2025-10") == "2025-10")
        #expect(page.opening("2024-01") == "2025-12")
        #expect(page.month(after: "2025-10", by: 1) == "2025-11")
        #expect(page.month(after: "2025-12", by: 1) == nil)
        #expect(page.range == "Oct 2025 – Dec 2025")
    }

    // MARK: - cents

    @Test func theCardAndTheRowsShowCentsSoTheLinesAddUpToTheTotal() throws {
        let rows: [[String: Any]] = [Self.row("vr", balance: 492_830, change: 58_803, source: "bank", day: "2025-10-30"),
                                     Self.row("tr", balance: nil, change: 5, source: nil)]
        let october = Self.month("2025-10-31", count: 2, rows: rows, booked: 66_525, result: 51_325, savings: -25_000,
                                 own: 30_000, payback: 4_150, receiptAndCash: 6_050, ownOut: 5_000, ownIn: 35_000)
        let page = try #require(Self.page(Self.projection(latest: Self.point("2025-12-02", total: nil),
                                                          months: ["2025-10": october])))
        let card = try #require(page.card("2025-10"))
        let differently = try #require(card.lines.last)
        #expect(differently.amount == "+€102.00" && differently.detail == "+€41.50 paid back, +€60.50 cash")
        #expect(card.lines.map(\.amount) == ["+€513.25", "−€250.00", "+€300.00", "+€102.00"])
        #expect(card.onAccounts.amount == "+€665.25")
        #expect(card.lines.map { Self.cents($0.amount) }.reduce(0, +) == Self.cents(card.onAccounts.amount))
        #expect(Self.cents("+€41.50") + Self.cents("+€60.50") == Self.cents(differently.amount))

        let shown = try #require(page.accountsAt("2025-10")?.rows)
        #expect(shown.map(\.balance) == ["€4,928.30", nil])
        #expect(shown.map(\.change) == ["+€588.03", "+€0.05"])
        #expect(shown[1].spokenChange == "plus €0.05 in October")

        let german = try #require(Self.page(Self.projection(latest: Self.point("2025-12-02", total: nil),
                                                            months: ["2025-10": october]), language: .german))
        #expect(german.card("2025-10")?.lines.last?.detail == "+41,50\u{a0}€ zurückgezahlt, +60,50\u{a0}€ Bargeld")
        #expect(german.card("2025-10")?.onAccounts.amount == "+665,25\u{a0}€")
    }

    private static func cents(_ shown: String) -> Int {
        let negative = shown.hasPrefix("−")
        let digits = shown.filter(\.isNumber)
        return (Int(digits) ?? 0) * (negative ? -1 : 1)
    }

    // MARK: - German

    @Test func germanWords() throws {
        let page = try #require(Self.page(Self.allKnown(), language: .german))
        #expect(page.header == AccountsPage.Header(amount: "9.105\u{a0}€", caption: "am 2.\u{a0}Dezember"))
        let october = try #require(page.card("2025-10"))
        #expect(october.lines[2].detail == "50,00\u{a0}€ raus, 350,00\u{a0}€ rein")
        #expect(october.lines[3].title == "Anders gezählt")
        #expect(october.lines[3].detail == "+42,00\u{a0}€ zurückgezahlt, +60,00\u{a0}€ Bargeld")
        #expect(october.onAccounts.title == "Auf den Konten")
        #expect(october.onAccounts.detail == "Von 6.185,00\u{a0}€ auf 6.850,00\u{a0}€")
        #expect(page.accountsAt("2025-10")?.rows.map(\.balance) == ["4.928,00\u{a0}€", "1.860,00\u{a0}€", "62,00\u{a0}€"])
        let rows = try #require(page.accountsAt("2025-10"))
        #expect(rows.heading == "Konten am 31.\u{a0}Oktober")
        #expect(rows.rows[0].sourceLine == "Aus der Datei, 30.\u{a0}Oktober")
        #expect(rows.rows[1].sourceLine == "Berechnet aus deiner Eingabe")

        let partial = try #require(Self.page(Self.partial(), language: .german))
        #expect(partial.header.caption == "seit April")
        #expect(partial.accountsAt("2025-11")?.heading == "Konten am 30.\u{a0}November, 1 von 3 bekannt")
        #expect(partial.accountsAt("2025-11")?.rows[1].sourceLine == "Kontostand unbekannt")
        #expect(partial.numbersRow("2025-11").total == "—")
        #expect(partial.numbersRow("2025-11").caption == "1 von 3 bekannt")
        #expect(partial.numbersRow("2025-11").change == "+647\u{a0}€ im November")
        #expect(partial.numbersRow("2025-11").prompt == "Kontostände für Sample Vault und Konto eintragen")
    }

    // MARK: - made-up projections

    private static func page(_ projection: [String: Any], months: [Month] = [], typedBalances: Set<String> = [],
                             language: AppLanguage = .english) -> AccountsPage? {
        let data = try? JSONSerialization.data(withJSONObject: projection)
        let accounts = data.flatMap { try? JSONDecoder().decode(AccountsProjection.self, from: $0) }
        let savings = language == .german ? "Sparen & Anlegen" : "Savings & investing"
        let own = language == .german ? "Eigene Umbuchungen" : "Own transfers"
        return AccountsPage(accounts, names: ["vr": "Sample Bank", "tr": "Sample Vault"], typedBalances: typedBalances,
                            months: months, savings: savings, ownTransfers: own, language: language)
    }

    private static func dashboardMonth(_ key: String, leftOut: Bool) -> Month {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        let json = """
            {"key": "\(key)", "label": "\(key)", "short": "\(key)", "year": \(parts[0]), "month": \(parts[1]),
             "days": 30, "partial": false, "coverage": "\(leftOut ? "leftOut" : "normal")"}
            """
        return try! JSONDecoder().decode(Month.self, from: Data(json.utf8))
    }

    private static func row(_ id: String, balance: Int?, change: Int, source: String?, day: String? = nil) -> [String: Any] {
        ["accountId": id, "balanceCents": balance ?? NSNull(), "changeCents": change, "source": source ?? NSNull(),
         "sourceDay": day ?? NSNull()]
    }

    private static func point(_ asOf: String, total: Int?, known: Int = 1, count: Int = 3,
                              rows: [[String: Any]] = []) -> [String: Any] {
        ["asOf": asOf, "knownCount": known, "accountCount": count, "totalCents": total ?? NSNull(), "rows": rows]
    }

    private static func month(_ asOf: String, known: Int = 1, count: Int = 1, total: Int? = nil, opening: Int? = nil,
                              rows: [[String: Any]] = [], sinceStart: Int = 0, booked: Int = 0, result: Int = 0,
                              savings: Int = 0, own: Int = 0, payback: Int = 0, receiptAndCash: Int = 0,
                              coveredCash: Int = 0, paypalTiming: Int = 0, savingsOut: Int = 0, savingsIn: Int = 0,
                              ownOut: Int = 0, ownIn: Int = 0) -> [String: Any] {
        ["asOf": asOf, "knownCount": known, "accountCount": count, "totalCents": total ?? NSNull(), "rows": rows,
         "openingCents": opening ?? NSNull(), "changeSinceStartCents": sinceStart, "bookedChangeCents": booked,
         "resultCents": result, "savingsAndInvestingCents": savings, "ownTransfersCents": own,
         "paybackAdjustmentCents": payback, "receiptAndCashEntriesCents": receiptAndCash,
         "coveredCashCents": coveredCash, "paypalFoldingTimingCents": paypalTiming,
         "savingsAndInvestingOutCents": savingsOut, "savingsAndInvestingInCents": savingsIn,
         "ownTransfersOutCents": ownOut, "ownTransfersInCents": ownIn, "notCountedGrossCents": 0]
    }

    private static func projection(latest: [String: Any], months: [String: [String: Any]],
                                   absolute: [(String, Int?)] = [], change: [(String, Int)] = []) -> [String: Any] {
        ["latest": latest, "months": months,
         "absolutePoints": absolute.map { ["asOf": $0.0, "totalCents": $0.1 ?? NSNull()] as [String: Any] },
         "changePoints": change.map { ["asOf": $0.0, "changeSinceStartCents": $0.1] as [String: Any] },
         "transfersByMonth": [String: Any]()]
    }

    private static func allKnown() -> [String: Any] {
        func rows(_ vr: Int, _ tr: Int, _ paypal: Int, day: String) -> [[String: Any]] {
            [row("vr", balance: vr, change: 58_800, source: "bank", day: day),
             row("tr", balance: tr, change: 5_000, source: "typed"),
             row("pp", balance: paypal, change: 2_700, source: "typed")]
        }
        let october = month("2025-10-31", known: 3, count: 3, total: 685_000, opening: 618_500,
                            rows: rows(492_800, 186_000, 6_200, day: "2025-10-30"), booked: 66_500, result: 51_300,
                            savings: -25_000, own: 30_000, payback: 4_200, receiptAndCash: 6_000, savingsOut: 25_000,
                            ownOut: 5_000, ownIn: 35_000)
        let november = month("2025-11-30", known: 3, count: 3, total: 749_700, opening: 685_000,
                             rows: rows(545_200, 201_000, 3_500, day: "2025-11-30"), booked: 64_700, result: 89_700,
                             savings: -25_000, savingsOut: 25_000)
        let december = month("2025-12-02", known: 3, count: 3, total: 910_500, opening: 749_700,
                             rows: rows(700_000, 201_000, 9_500, day: "2025-12-02"), booked: 160_800, result: 160_800)
        return projection(latest: point("2025-12-02", total: 910_500, known: 3, count: 3),
                          months: ["2025-10": october, "2025-11": november, "2025-12": december],
                          absolute: [("2025-10-31", 685_000), ("2025-11-30", 749_700), ("2025-12-02", 910_500)],
                          change: [("2025-10-31", 66_500), ("2025-11-30", 131_200), ("2025-12-02", 292_000)])
    }

    /// One of three known (draft 02): April to today, the change since April on the line.
    private static func partial() -> [String: Any] {
        let november = month("2025-11-30", known: 1, count: 3, total: nil, opening: nil,
                             rows: [row("vr", balance: 492_800, change: 52_400, source: "bank", day: "2025-11-30"),
                                    row("tr", balance: nil, change: 15_000, source: nil),
                                    row("pp", balance: nil, change: -2_700, source: nil)],
                             sinceStart: 480_000, booked: 64_700, result: 89_700, savings: -25_000, savingsOut: 25_000)
        return projection(latest: point("2025-12-02", total: nil),
                          months: ["2025-04": month("2025-04-30", sinceStart: 50_000),
                                   "2025-10": month("2025-10-31", sinceStart: 415_300),
                                   "2025-11": november,
                                   "2025-12": month("2025-12-02", sinceStart: 492_500)],
                          change: [("2025-04-30", 50_000), ("2025-10-31", 415_300), ("2025-11-30", 480_000),
                                   ("2025-12-02", 492_500)])
    }

    /// Every month known but September (a break), July to today; November is left out in the test that says so.
    private static func gaps() -> [String: Any] {
        let keys = ["2025-07": "2025-07-31", "2025-08": "2025-08-31", "2025-09": "2025-09-30", "2025-10": "2025-10-31",
                    "2025-11": "2025-11-30", "2025-12": "2025-12-02"]
        let totals: [String: Int?] = ["2025-07-31": 500_000, "2025-08-31": 550_000, "2025-09-30": nil,
                                      "2025-10-31": 650_000, "2025-11-30": 680_000, "2025-12-02": 700_000]
        var months: [String: [String: Any]] = [:]
        for (key, asOf) in keys { months[key] = month(asOf, total: totals[asOf] ?? nil) }
        return projection(latest: point("2025-12-02", total: 700_000, known: 3, count: 3), months: months,
                          absolute: totals.sorted { $0.key < $1.key }.map { ($0.key, $0.value) })
    }
}

// MARK: - the Accounts tab and an account's page

/// The Accounts tab (`AccountsPage.tab`) and an account's page (`AccountsPage.account`): the engine's total or none, the
/// total's and each account's balance at every month's end with gaps where there is none, the month's change, where a
/// balance comes from, and the months to choose from.
extension AccountsPageTests {
    @Test @MainActor func aMixedTotalNamesTheOldestDayIncludingItsYear() throws {
        let rows = [Self.row("vr", balance: 100, change: 0, source: "typed", day: "2024-12-31"),
                    Self.row("tr", balance: 200, change: 0, source: "bank", day: "2025-01-03")]
        let latest = Self.point("2025-01-03", total: 300, known: 2, count: 2, rows: rows)
        let month = Self.month("2025-01-03", known: 2, count: 2, total: 300, rows: rows)
        let projection = Self.projection(latest: latest, months: ["2025-01": month])
        let page = try #require(Self.page(projection))
        #expect(page.tab().caption == "Oldest balance: 31\u{a0}December\u{a0}2024")
        #expect(page.account("vr", month: nil)?.when == "As of 31\u{a0}December\u{a0}2024")
        #expect(page.account("tr", month: nil)?.when == "Today")
        #expect(Self.page(projection, language: .german)?.tab().caption == "Ältester Stand: 31.\u{a0}Dezember\u{a0}2024")
    }

    @Test @MainActor func theTabsTotalIsTheEnginesOrNone() throws {
        let page = try #require(Self.page(Self.threeAccounts()))
        let tab = page.tab()
        #expect(tab.total == nil, "an account without a balance today: no total, never a sum of the others")
        #expect(tab.known == "2 of 3 known", "how many accounts have a balance today, from the engine's counts")
        #expect(tab.day == "2\u{a0}December")
        #expect(tab.rows.map(\.id) == ["vr", "tr", "nw"])
        #expect(tab.rows.map(\.name) == ["Sample Bank", "Sample Vault", "Account"])
        #expect(tab.rows.map(\.balance) == ["€5,000", "€1,200", nil])
        #expect(tab.rows[2].spoken == "Account, No balance" && tab.rows[0].spoken == "Sample Bank, €5,000")
        // The total at each month's end, today's unknown: a gap, so today has no point to mark.
        #expect(tab.graph.points.map(\.index) == [0, 1, 2])
        #expect(tab.graph.points.map(\.value) == [5_000, 5_500, 6_147])
        #expect(tab.graph.points.allSatisfy { !$0.running } && tab.graph.chosen == nil)

        let known = try #require(Self.page(Self.allKnown())).tab()
        #expect(known.total == "€9,105" && known.day == "2\u{a0}December")
        #expect(known.graph.points.map(\.value) == [6_850, 7_497, 9_105])
        #expect(known.graph.chosen == 2, "today's month marked, drawn as the others")
        #expect(known.graph.points.allSatisfy { !$0.running })
        #expect(try #require(Self.page(Self.allKnown(), language: .german)).tab().total == "9.105\u{a0}€")
    }

    @Test @MainActor func anAccountsSeriesHasAGapWhereItHasNoBalance() throws {
        let page = try #require(Self.page(Self.threeAccounts()))
        let bank = page.accountSeries("vr")
        #expect(bank.map(\.index) == [0, 1, 2, 3] && bank.map(\.value) == [4_000, 4_500, 4_897, 5_000])
        #expect(Set(bank.map(\.segment)).count == 1 && bank.allSatisfy { !$0.running })
        // An account that appears in November, its balance unknown today: one point.
        let new = page.accountSeries("nw")
        #expect(new.map(\.index) == [2] && new.map(\.value) == [50])
        #expect(page.accountSeries("unknown").isEmpty)
        // A month left out of the numbers is a gap, and the line parts there.
        let leftOut = try #require(Self.page(Self.threeAccounts(), months: [Self.dashboardMonth("2025-10", leftOut: true)]))
        let parted = leftOut.accountSeries("vr")
        #expect(parted.map(\.index) == [0, 2, 3] && parted.map(\.segment) == [0, 1, 1])
        #expect(leftOut.totalSeries.map(\.index) == [0, 2])
    }

    @Test @MainActor func anAccountsPageOnAFinishedMonth() throws {
        let page = try #require(Self.page(Self.threeAccounts()))
        let november = try #require(page.account("vr", month: "2025-11"))
        #expect(november.name == "Sample Bank" && november.month == "2025-11")
        #expect(november.balance == "€4,897" && november.when == "End of November 2025")
        #expect(!november.editsTypedBalance)
        #expect(november.keys == ["2025-09", "2025-10", "2025-11", "2025-12"])
        #expect(november.graph.chosen == 2 && november.graph.points.map(\.value) == [4_000, 4_500, 4_897, 5_000])
        #expect(november.months.map(\.key) == ["2025-12", "2025-11", "2025-10", "2025-09"])
        #expect(november.months.map(\.name) == ["Today", "November", "October", "September"])
        #expect(november.months.map(\.result) == ["€5,000", "€4,897", "€4,500", "€4,000"])
        #expect(november.months.map(\.running) == [true, false, false, false])
        #expect(november.months[1].spoken == "November, €4,897")
    }

    @Test @MainActor func anAccountsPageOpensOnTodayAndSaysWhereItsBalanceComesFrom() throws {
        let page = try #require(Self.page(Self.threeAccounts()))
        let today = try #require(page.account("vr", month: nil))
        #expect(today.month == "2025-12" && today.when == "Today")
        #expect(today.graph.chosen == 3)
        #expect(page.account("vr", month: "2024-01")?.month == "2025-12", "a month the accounts do not have: today's")
        // A typed balance: counted on from it, and the page offers to edit it.
        let typed = try #require(page.account("tr", month: "2025-11"))
        #expect(typed.editsTypedBalance)
        #expect(typed.balance == "€1,200")
        // An account with a typed balance the month does not show is still edited there.
        #expect(try #require(Self.page(Self.threeAccounts(), typedBalances: ["vr"])).account("vr", month: nil)?
                    .editsTypedBalance == true)
        // No balance today: none shown, never €0; the months before its first balance are not listed.
        let new = try #require(page.account("nw", month: nil))
        #expect(new.balance == nil && new.name == "Account")
        #expect(new.months.map(\.result) == [nil, "€50"])
        #expect(new.months[0].spoken == "Today, No balance")
        let before = try #require(page.account("nw", month: "2025-10"))
        #expect(before.balance == nil, "not in October's rows")
        #expect(page.account("unknown", month: nil) == nil)
    }

    @Test @MainActor func anAccountsMonthsEndAtItsFirstKnownBalance() throws {
        // No balance at all: today alone, where the balance is entered; no earlier row.
        let neverPage = try #require(Self.page(Self.neverKnown()))
        let never = try #require(neverPage.account("vr", month: nil))
        #expect(never.months.map(\.key) == ["2025-12"] && never.offersBalanceEntry && never.earlierBalanceDay == nil)
        // The first balance in the account's first month: no month before it to enter, so no row.
        let three = try #require(Self.page(Self.threeAccounts()))
        let new = try #require(three.account("nw", month: nil))
        #expect(new.months.map(\.key) == ["2025-12", "2025-11"] && new.earlierBalanceDay == nil)
        // A gap after the first balance keeps its month and the entry there.
        #expect(new.months.first?.result == nil && new.offersBalanceEntry)
        // A zero balance counts as the first; the month before it (with payments) gets the row, on its end.
        let zeroPage = try #require(Self.page(Self.zeroFirst(october: nil)))
        let zero = try #require(zeroPage.account("vr", month: nil))
        #expect(zero.months.map(\.key) == ["2025-12", "2025-11"] && zero.months.last?.result == "€0")
        #expect(zero.earlierBalanceDay == "2025-10-31")
        #expect(zero.listsChosenMonth, "today’s row names the chosen month")
        // An earlier balance entered: the list goes on to its month, and nothing before it offers an entry.
        let enteredPage = try #require(Self.page(Self.zeroFirst(october: 7_000)))
        let entered = try #require(enteredPage.account("vr", month: nil))
        #expect(entered.months.map(\.key) == ["2025-12", "2025-11", "2025-10"] && entered.earlierBalanceDay == nil)
        // A month before the first balance, opened from elsewhere, is not in the list: the figure keeps its line.
        #expect(try #require(Self.page(Self.zeroFirst(october: nil))).account("vr", month: "2025-10")?.listsChosenMonth == false)
    }

    @Test @MainActor func anAccountsPageOffersToEnterABalanceForAnyMonthWithoutOne() throws {
        let page = try #require(Self.page(Self.threeAccounts()))
        // Today without a balance: offered, the sheet on today.
        let today = try #require(page.account("nw", month: nil))
        #expect(today.balance == nil && today.offersBalanceEntry && today.balanceDay == "2025-12-02")
        // A month with a balance: nothing to enter; its day is the month's end.
        let november = try #require(page.account("nw", month: "2025-11"))
        #expect(!november.offersBalanceEntry && november.balanceDay == "2025-11-30")
        // A month the account was not there yet: nothing to enter either.
        #expect(page.account("nw", month: "2025-10")?.offersBalanceEntry == false)
        // An older month without a balance while today's is known: offered there, the sheet on that month's end.
        let older = try #require(Self.page(Self.unknownBeforeToday()))
        let unknown = try #require(older.account("vr", month: "2025-10"))
        #expect(unknown.balance == nil && unknown.offersBalanceEntry && unknown.balanceDay == "2025-10-31")
        // From the list, the months before today's balance are reached by the row under it: November's end.
        let listed = try #require(older.account("vr", month: nil))
        #expect(listed.months.map(\.key) == ["2025-12"] && listed.earlierBalanceDay == "2025-11-30")
        #expect(older.account("vr", month: "2025-11")?.offersBalanceEntry == true,
                "a month without payments of its own after the account's first ones")
        #expect(older.account("vr", month: nil)?.offersBalanceEntry == false)
        // A month listed before the account's first payments: the engine gives it no balance, so none is offered.
        let before = try #require(older.account("vr", month: "2025-09"))
        #expect(before.balance == nil && !before.offersBalanceEntry)
    }

    @Test @MainActor func anAccountsPageInGerman() throws {
        let page = try #require(Self.page(Self.threeAccounts(), language: .german))
        let november = try #require(page.account("vr", month: "2025-11"))
        #expect(november.when == "Ende November 2025")
        #expect(november.balance == "4.897\u{a0}€")
        #expect(page.account("vr", month: nil)?.when == "Heute")
        #expect(page.account("nw", month: nil)?.months.first?.spoken == "Heute, Kein Kontostand")
        #expect(page.tab().rows[2].spoken == "Konto, Kein Kontostand")
    }

    @Test @MainActor func aBalanceBelowZeroHasAScaleBelowZero() {
        let both = MonthGraph.signedScale([-500, 1_000])
        #expect(both.bottom == -1_000 && both.top == 1_500 && both.grid == [-1_000, 1_000], "0 is the base line")
        let below = MonthGraph.signedScale([-300, -100])
        #expect(below.bottom == -400 && below.top == 0 && below.grid == [-400, -200])
        let none = MonthGraph.signedScale([0, 0])
        #expect(none.bottom == 0 && none.top == 1 && none.grid.isEmpty)
        let points = [ChartPoint(index: 0, label: "Oct", value: -500), ChartPoint(index: 1, label: "Nov", value: 1_000)]
        let graph = MonthGraph(points: points, chosen: 1)
        #expect(graph.bottom == -1_000 && graph.top == 1_500)
        let above = MonthGraph(points: [ChartPoint(index: 0, label: "Oct", value: 422)], chosen: 0)
        #expect(above.bottom == 0 && above.top == 500 && above.grid == [200, 400], "at or above 0: as before")
    }

    /// One bank account in November and today (2 December): November's balance unknown, today's known.
    /// One account whose first payments are in October: September lists it without payments, October and November
    /// (without payments of its own) without a balance, today's balance is from the file.
    /// One account whose balance is never known, with payments in every month.
    private static func neverKnown() -> [String: Any] {
        let october = month("2025-10-31", known: 0, count: 1, total: nil, rows: [
            row("vr", balance: nil, change: -2_000, source: nil)])
        let november = month("2025-11-30", known: 0, count: 1, total: nil, rows: [
            row("vr", balance: nil, change: -1_000, source: nil)])
        let today = [row("vr", balance: nil, change: 500, source: nil)]
        let december = month("2025-12-02", known: 0, count: 1, total: nil, rows: today)
        return projection(latest: point("2025-12-02", total: nil, known: 0, count: 1, rows: today),
                          months: ["2025-10": october, "2025-11": november, "2025-12": december],
                          absolute: [("2025-10-31", nil), ("2025-11-30", nil), ("2025-12-02", nil)])
    }

    /// One account: payments in October (its balance `october`), a typed balance of €0 at November's end, today known.
    private static func zeroFirst(october balance: Int?) -> [String: Any] {
        let october = month("2025-10-31", known: balance == nil ? 0 : 1, count: 1, total: balance, rows: [
            row("vr", balance: balance, change: -2_000, source: balance == nil ? nil : "typed")])
        let november = month("2025-11-30", known: 1, count: 1, total: 0, rows: [
            row("vr", balance: 0, change: -1_000, source: "typed")])
        let today = [row("vr", balance: 500, change: 500, source: "bank", day: "2025-12-02")]
        let december = month("2025-12-02", known: 1, count: 1, total: 500, rows: today)
        return projection(latest: point("2025-12-02", total: 500, known: 1, count: 1, rows: today),
                          months: ["2025-10": october, "2025-11": november, "2025-12": december],
                          absolute: [("2025-10-31", balance), ("2025-11-30", 0), ("2025-12-02", 500)])
    }

    private static func unknownBeforeToday() -> [String: Any] {
        let september = month("2025-09-30", known: 0, count: 1, total: nil, rows: [
            row("vr", balance: nil, change: 0, source: nil)])
        let october = month("2025-10-31", known: 0, count: 1, total: nil, rows: [
            row("vr", balance: nil, change: -2_000, source: nil)])
        let november = month("2025-11-30", known: 0, count: 1, total: nil, rows: [
            row("vr", balance: nil, change: 0, source: nil)])
        let today = [row("vr", balance: 500_000, change: 10_300, source: "bank", day: "2025-12-02")]
        let december = month("2025-12-02", known: 1, count: 1, total: 500_000, rows: today)
        return projection(latest: point("2025-12-02", total: 500_000, known: 1, count: 1, rows: today),
                          months: ["2025-09": september, "2025-10": october, "2025-11": november, "2025-12": december],
                          absolute: [("2025-09-30", nil), ("2025-10-31", nil), ("2025-11-30", nil),
                                     ("2025-12-02", 500_000)])
    }

    @Test @MainActor func aBalanceGraphKeepsEveryMonthUnderItsLine() throws {
        let page = try #require(Self.page(Self.threeAccounts()))
        // The total unknown today: no point and no dot there, but December keeps its place at the end and its name.
        let tab = page.tab()
        #expect(tab.graph.points.map(\.index) == [0, 1, 2])
        #expect(tab.graph.axis.map(\.index) == [0, 1, 2, 3] && tab.graph.axis.map(\.label) == ["Sep", "Oct", "Nov", "Dec"])
        #expect(tab.graph.chosen == nil && tab.graph.marked == 3, "today's name in ink, without a dot")
        // An account only in November: one point, its axis from November (its first month with a balance) to today.
        let new = try #require(page.account("nw", month: nil))
        #expect(new.graph.points.map(\.index) == [2] && new.graph.axis.map(\.index) == [2, 3])
        #expect(new.graph.chosen == nil && new.graph.marked == 3)
        let november = try #require(page.account("nw", month: "2025-11"))
        #expect(november.graph.chosen == 2 && november.graph.marked == 2)
        // A gap in the middle stays a gap in the line.
        let leftOut = try #require(Self.page(Self.threeAccounts(), months: [Self.dashboardMonth("2025-10", leftOut: true)]))
        let bank = try #require(leftOut.account("vr", month: "2025-10"))
        #expect(bank.graph.points.map(\.segment) == [0, 1, 1] && bank.graph.axis.count == 4 && bank.graph.marked == 1)
        // A tap on its initial chooses it, as its row in the list does, and one on the running month without a balance too.
        func tapped(_ index: Int, _ graph: MonthGraph) -> Int? {
            ChartReading.tapped(at: Double(index), onInitials: true, points: graph.points, axis: graph.axis)
        }
        #expect(tapped(1, bank.graph).map { bank.keys[$0] } == "2025-10" && bank.months.map(\.key).contains("2025-10"))
        #expect(tapped(3, november.graph).map { november.keys[$0] } == "2025-12")
        #expect(november.months.map(\.key) == ["2025-12", "2025-11"])
    }

    @Test @MainActor func gridLabelsShowCentsWhereALineIsNoWholeEuroAndNeverReadTheSame() {
        func graph(_ value: Double) -> MonthGraph {
            MonthGraph(points: [ChartPoint(index: 0, label: "Oct", value: value)], chosen: 0)
        }
        let small = graph(0.2)
        #expect(small.grid.map { Cents.of($0) } == [10, 20] && small.gridShowsCents)
        #expect(small.grid.map { small.gridLabel($0, language: .english) } == ["€0.10", "€0.20"])
        let half = graph(5)
        #expect(half.grid == [2.5, 5] && half.gridShowsCents)
        #expect(half.grid.map { half.gridLabel($0, language: .german) } == ["2,50\u{a0}€", "5,00\u{a0}€"])
        let whole = graph(422)
        #expect(!whole.gridShowsCents && whole.grid.map { whole.gridLabel($0, language: .english) } == ["€200", "€400"])
        let cent = graph(0.01)
        #expect(cent.grid.map { Cents.of($0) } == [1, 2], "never a step below a cent")
        #expect(cent.grid.map { cent.gridLabel($0, language: .english) } == ["€0.01", "€0.02"])
        for cents in [1, 2, 3, 7, 19, 44, 99, 101, 440, 499, 550, 999, 12_345, 99_999_999] {
            let shown = graph(Double(cents) / 100)
            let labels = shown.grid.map { shown.gridLabel($0, language: .english) }
            #expect(labels.count == 2 && Set(labels).count == 2, "\(cents): \(labels)")
            #expect(shown.grid.allSatisfy { Cents.of($0) * 100 == Cents.of($0 * 100) }, "each line on a whole cent")
        }
    }

    @Test @MainActor func aNegativeGridLineOrPointHasItsMinusBeforeTheCurrency() {
        let points = [ChartPoint(index: 0, label: "Oct", value: -500), ChartPoint(index: 1, label: "Nov", value: 1_000)]
        let graph = MonthGraph(points: points, chosen: 1)
        #expect(graph.grid == [-1_000, 1_000] && !graph.gridShowsCents)
        #expect(graph.gridLabel(-1_000, language: .english) == AccountsPage.balance(-100_000, language: .english))
        #expect(graph.gridLabel(-1_000, language: .english) == "−€1,000")
        #expect(graph.gridLabel(-1_000, language: .german) == "−1.000\u{a0}€")
        #expect(MonthGraph.amount(-500, language: .english) == "−€500" && MonthGraph.amount(1_000, language: .english) == "€1,000")
        #expect(MonthGraph.preciseAmount(-500.5, language: .german) == "−500,50\u{a0}€")
        let signed = MonthGraph(points: [ChartPoint(index: 0, label: "Oct", value: -4)], chosen: 0)
        #expect(signed.grid.map { signed.gridLabel($0, language: .english) } == ["−€4", "−€2"])
    }

    /// Every balance known: the engine's total, no count; some known: no total, the count; none known: neither.
    @Test @MainActor func theTabsTotalInEachCase() throws {
        var all = Self.threeAccounts()
        all["latest"] = Self.point("2025-12-02", total: 625_000, known: 3, count: 3, rows: [
            Self.row("vr", balance: 500_000, change: 0, source: "bank", day: "2025-12-02"),
            Self.row("tr", balance: 120_000, change: 0, source: "typed"),
            Self.row("nw", balance: 5_000, change: 0, source: "bank", day: "2025-12-02")])
        let allTab = try #require(Self.page(all)).tab()
        #expect(allTab.total == "€6,250" && allTab.known == nil)
        var none = Self.threeAccounts()
        none["latest"] = Self.point("2025-12-02", total: nil, known: 0, count: 3, rows: ["vr", "tr", "nw"].map {
            Self.row($0, balance: nil, change: 0, source: nil)
        })
        let noneTab = try #require(Self.page(none)).tab()
        #expect(noneTab.total == nil && noneTab.known == nil)
        let someTab = try #require(Self.page(Self.threeAccounts())).tab()
        #expect(someTab.total == nil && someTab.known == "2 of 3 known")
        #expect(Self.page(Self.threeAccounts(), language: .german)?.tab().known == "2 von 3 bekannt")
    }

    /// Three accounts from September to today (2 December): a bank account from the file, one with a typed balance, and
    /// one that appears in November whose balance today is unknown, so there is no total today.
    private static func threeAccounts() -> [String: Any] {
        let september = month("2025-09-30", known: 2, count: 2, total: 500_000, rows: [
            row("vr", balance: 400_000, change: 10_000, source: "bank", day: "2025-09-30"),
            row("tr", balance: 100_000, change: 0, source: "typed")])
        let october = month("2025-10-31", known: 2, count: 2, total: 550_000, rows: [
            row("vr", balance: 450_000, change: 50_000, source: "bank", day: "2025-10-31"),
            row("tr", balance: 100_000, change: 0, source: "typed")])
        let november = month("2025-11-30", known: 3, count: 3, total: 614_700, rows: [
            row("vr", balance: 489_700, change: 39_700, source: "bank", day: "2025-11-30"),
            row("tr", balance: 120_000, change: 20_000, source: "typed"),
            row("nw", balance: 5_000, change: 5_000, source: "bank", day: "2025-11-30")])
        let today = [row("vr", balance: 500_000, change: 10_300, source: "bank", day: "2025-12-02"),
                     row("tr", balance: 120_000, change: 0, source: "typed"),
                     row("nw", balance: nil, change: 0, source: nil)]
        let december = month("2025-12-02", known: 2, count: 3, total: nil, rows: today)
        return projection(latest: point("2025-12-02", total: nil, known: 2, count: 3, rows: today),
                          months: ["2025-09": september, "2025-10": october, "2025-11": november, "2025-12": december],
                          absolute: [("2025-09-30", 500_000), ("2025-10-31", 550_000), ("2025-11-30", 614_700),
                                     ("2025-12-02", nil)])
    }
}
