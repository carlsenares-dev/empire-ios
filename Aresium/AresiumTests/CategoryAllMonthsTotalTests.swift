import Foundation
import Testing
@testable import Aresium

/// "<category> in every month" ("… in allen Monaten"): the category's all-months page
/// (`DashboardStore.categoryPage(…, allMonths: true)`). Its big figure is the category's total over every month the page
/// lets you choose, counted as the month pages count (the same page with `month: key`): what a month counts is what the
/// sum counts, a month without payments adds nothing, and what the month pages leave out (not counted, own transfers,
/// another currency, an import left out) stays out. The line under it says "All months"; the average stays beside it.
/// Written from the rule and the page's outside shape only, without the implementation (brief 497, item 11).
///
/// How money is compared: each month page shows the store's month figure for the category
/// (`DashboardStore.categoryAmount`, as `CategoryPageTests` pins) in whole euros, cents under €1. The all-months figure
/// is read as those month figures added up in exact cents and rounded once (`Money.totalOrCents`), as the app's other
/// totals are (a year's result is its months' own results added, never their rounded figures). The sum of the rounded
/// figures the month pages show can be up to €0.50 a month away from that; every comparison also checks that bound,
/// and `roundingFollowsTheExactSumNotTheShownFigures` uses data where the readings disagree to pin the one the app
/// follows.
@MainActor
@Suite(.serialized)
struct CategoryAllMonthsTotalTests {
    private typealias T = NumbersTest

    // MARK: 1. the month pages added up

    /// Every expense and income category of both samples: the static one (three months in whole euros, a refund, a
    /// payment in two categories, a transfer category with money) and the phone one (Look around: the tour's months in
    /// cents, PayPal, money paid back, cash), there with money paid back taken off and counted again.
    @Test func everySampleCategoryIsItsMonthPagesAddedUp() async throws {
        let fixed = DashboardStore(sample: try Dashboard.sample())
        await fixed.reload(language: .english)
        try expectEveryCategory(fixed, label: "static sample")

        let phone = try await PhoneSample.backend(empty: false, storage: PhoneTest.storage()).backend
        try await PhoneSample.addCash(phone)
        let store = DashboardStore(phone: phone)
        await store.reload(language: .english)
        #expect(store.subtractPaybacks)
        try expectEveryCategory(store, label: "phone sample")
        await store.setSubtractPaybacks(false)
        #expect(!store.subtractPaybacks)
        try expectEveryCategory(store, label: "phone sample, paid back not taken off")
    }

    /// Five months with cents. Groceries: €100.40 each month, shown as €100 on every month page; the exact sum is
    /// €502.00, the shown figures add up to €500. Hobbies: €34.48, €67.82 and €150.20, exactly €252.50, which rounds
    /// half up to €253; the shown €34, €68 and €150 add up to €252, and so do the three amounts added as binary
    /// fractions in any order (252.4999…). Other: €0.40 in three months, shown with its cents, €1.20 in all.
    @Test func roundingFollowsTheExactSumNotTheShownFigures() async throws {
        var payments: [LedgerPayment] = []
        for month in 6...10 {
            let key = String(format: "2025-%02d", month)
            payments.append(T.payment("p\(month)", key + "-01", "1000.00", category: "salary", name: "Fiktiv Werke"))
            payments.append(T.payment("g\(month)", key + "-03", "-100.40", category: "groceries", name: "Fiktiv Markt"))
        }
        payments += [
            T.payment("h6", "2025-06-10", "-34.48", category: "hobbies", name: "Fiktiv Hobby"),
            T.payment("h8", "2025-08-10", "-67.82", category: "hobbies", name: "Fiktiv Hobby"),
            T.payment("h10", "2025-10-10", "-150.20", category: "hobbies", name: "Fiktiv Hobby"),
            T.payment("o6", "2025-06-12", "-0.40", category: "other", name: "Fiktiv Kiosk"),
            T.payment("o7", "2025-07-12", "-0.40", category: "other", name: "Fiktiv Kiosk"),
            T.payment("o8", "2025-08-12", "-0.40", category: "other", name: "Fiktiv Kiosk"),
        ]
        let (_, store) = try await T.store(payments)

        let groceries = try #require(try expectTheSum(store, "Groceries", .expenses, label: "cents"))
        #expect(groceries.months.map(\.key) == ["2025-10", "2025-09", "2025-08", "2025-07", "2025-06"])
        #expect(groceries.months.map(\.page.amount) == Array(repeating: "€100", count: 5))
        #expect(groceries.all.amount == "€502", "5 × €100.40 = €502.00, not the shown 5 × €100")

        let hobbies = try #require(try expectTheSum(store, "Hobbies", .expenses, label: "cents"))
        #expect(hobbies.months.map(\.page.amount) == ["€150", "€0", "€68", "€0", "€34"])
        #expect(hobbies.all.amount == "€253", "€252.50 in cents, rounded half up; not the shown €252")

        let otherName = try #require(store.dashboard?.transactions.first { $0.id == "o6" }?.categoryName)
        let other = try #require(try expectTheSum(store, otherName, .expenses, label: "cents"))
        #expect(other.months.map(\.page.amount) == ["€0", "€0", "€0.40", "€0.40", "€0.40"])
        #expect(other.all.amount == "€1", "€1.20 in whole euros")
        // One month under a euro: the all-months figure shows its cents as the month page does.
        let (_, small) = try await T.store(Array(payments.prefix(10)) + [
            T.payment("o9", "2025-09-12", "-0.35", category: "other", name: "Fiktiv Kiosk"),
        ])
        let smallOther = try expectTheSum(small, otherName, .expenses, label: "cents under €1")
        #expect(smallOther?.all.amount == "€0.35")
    }

    // MARK: 2. a month without payments

    /// June, August and October with money; July and September without a single payment; Hobbies only in August. And
    /// the static sample's Refunds, only in October.
    @Test func aMonthWithoutPaymentsAddsNothing() async throws {
        let (_, store) = try await T.store([
            T.payment("p6", "2025-06-02", "1000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("g6", "2025-06-05", "-100.00", category: "groceries", name: "Fiktiv Markt"),
            T.payment("p8", "2025-08-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("g8", "2025-08-04", "-120.00", category: "groceries", name: "Fiktiv Markt"),
            T.payment("h8", "2025-08-10", "-60.00", category: "hobbies", name: "Fiktiv Hobby"),
            T.payment("p10", "2025-10-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            T.payment("g10", "2025-10-02", "-40.00", category: "groceries", name: "Fiktiv Markt"),
        ])
        let hobbies = try #require(try expectTheSum(store, "Hobbies", .expenses, label: "empty months"))
        let withoutHobbies = hobbies.months.filter { $0.key != "2025-08" }
        #expect(!withoutHobbies.isEmpty, "the page offers months without Hobbies")
        for month in withoutHobbies {
            #expect(month.page.amount == "€0" || month.page.amount == nil, "Hobbies in \(month.key)")
        }
        #expect(hobbies.all.amount == "€60", "only August has Hobbies")

        let groceries = try #require(try expectTheSum(store, "Groceries", .expenses, label: "empty months"))
        for month in groceries.months where ["2025-07", "2025-09"].contains(month.key) {
            #expect(month.page.amount == "€0" || month.page.amount == nil, "\(month.key) has no payment at all")
        }
        #expect(groceries.all.amount == "€260", "€100 + €120 + €40")
        let salaryName = try #require(store.dashboard?.transactions.first { $0.id == "p6" }?.categoryName)
        let salary = try expectTheSum(store, salaryName, .income, label: "empty months")
        #expect(salary?.all.amount == "€3,000")

        let sample = DashboardStore(sample: try Dashboard.sample())
        await sample.reload(language: .english)
        let refunds = try #require(try expectTheSum(sample, "Refunds", .income, label: "static sample"))
        let october = try #require(refunds.months.first { $0.key == "2025-10" }?.page.amount)
        #expect(october != "€0", "the sample's refund is in October")
        for month in refunds.months where month.key != "2025-10" {
            #expect(month.page.amount == "€0" || month.page.amount == nil, "Refunds in \(month.key)")
        }
        #expect(refunds.all.amount == october)
    }

    // MARK: 3. what the month pages leave out

    private static let current = "DE68000000000000000006", deposit = "DE41000000000000000007",
                       third = "DE14000000000000000008"                                  // made-up test accounts

    /// September and October of a made-up account. Left out of Groceries' month pages: a supermarket payment moved to
    /// Own transfers by hand, a supermarket payment in dollars (put into Groceries), money moved to the account's own
    /// deposit and to savings, and a supermarket payment in a third account's import that is then left out.
    @Test func whatTheMonthPagesLeaveOutStaysOut() async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries", "salary"])
        phone.today = { "2025-10-30" }
        _ = try await phone.importFiles([Self.bank([
            ("01.09.2025", "Fiktiv Werke GmbH", "Gehalt", 240_000, "EUR"),
            ("05.09.2025", "NIMBO Supermarkt GmbH", "NIMBO", -8_000, "EUR"),
            ("20.09.2025", "NIMBO Supermarkt GmbH", "NIMBO", -6_000, "EUR"),
            ("01.10.2025", "Fiktiv Werke GmbH", "Gehalt", 240_000, "EUR"),
            ("02.10.2025", "Tagesgeld", "Umbuchung", -40_000, "EUR"),
            ("05.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -9_000, "EUR"),
            ("08.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -2_500, "USD"),
            ("16.10.2025", "Quarz Sparkonto", "Sparrate", -20_000, "EUR"),
        ], iban: Self.current, file: "fictional-current.csv")])
        _ = try await phone.importFiles([Self.bank([("02.10.2025", "Girokonto", "Umbuchung", 40_000, "EUR")],
                                                   iban: Self.deposit, file: "fictional-deposit.csv")])
        _ = try await phone.importFiles([Self.bank([("12.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -7_700, "EUR")],
                                                   iban: Self.third, file: "fictional-left-out.csv")])
        let store = DashboardStore(phone: phone)
        await store.reload(language: .english)
        let before = try #require(store.dashboard)
        let moved = try #require(before.transactions.first { $0.amount == -60 && !$0.isForeignCurrency })
        _ = try await phone.switchCategory(id: moved.id, to: "Own transfers")
        let dollars = try #require(before.transactions.first { $0.isForeignCurrency })
        if dollars.categoryName != "Groceries" { _ = try await phone.switchCategory(id: dollars.id, to: "Groceries") }
        await store.reload(language: .english)
        #expect(store.categoryPage("Groceries", side: .expenses, month: "2025-10", language: .english)?.amount == "€167",
                "before the third import is left out, October counts its €77")
        let file = try #require(try await phone.export().imports.first { $0.fileName == "fictional-left-out.csv" })
        try await phone.setImportLeftOut(file.id, to: true)
        await store.reload(language: .english)

        // What the data says about the payments left out.
        let dashboard = try #require(store.dashboard)
        #expect(dashboard.transactions.first { $0.id == moved.id }?.categoryName == "Own transfers")
        let foreign = try #require(dashboard.transactions.first { $0.id == dollars.id })
        #expect(foreign.categoryName == "Groceries" && foreign.isForeignCurrency, "the dollars are in Groceries")
        #expect(dashboard.transferNames.isSuperset(of: ["Own transfers", "Savings & investing"]))

        let groceries = try #require(try expectTheSum(store, "Groceries", .expenses, label: "left out"))
        #expect(groceries.months.first { $0.key == "2025-09" }?.page.amount == "€80", "without the €60 moved")
        #expect(groceries.months.first { $0.key == "2025-10" }?.page.amount == "€90",
                "without the dollars and the import left out")
        #expect(groceries.all.amount == "€170", "€80 + €90: nothing the month pages leave out")
        let salaryName = try #require(dashboard.transactions.first { $0.amount == 2_400 }?.categoryName)
        let salary = try #require(try expectTheSum(store, salaryName, .income, label: "left out"))
        #expect(salary.all.amount == "€4,800", "the transfer back from the deposit is no income")
    }

    /// An import left out with the only bank payment of August, while August keeps cash in Groceries: August can still
    /// be chosen, its page counts the cash only, and so does the all-months figure.
    @Test func aMonthLeftOutAddsOnlyWhatItsPageCounts() async throws {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries", "salary"])
        phone.today = { "2025-10-30" }
        _ = try await phone.importFiles([Self.bank([
            ("01.09.2025", "Fiktiv Werke GmbH", "Gehalt", 240_000, "EUR"),
            ("05.09.2025", "NIMBO Supermarkt GmbH", "NIMBO", -8_000, "EUR"),
            ("01.10.2025", "Fiktiv Werke GmbH", "Gehalt", 240_000, "EUR"),
            ("05.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -9_000, "EUR"),
        ], iban: Self.current, file: "fictional-current.csv")])
        _ = try await phone.importFiles([Self.bank([("05.08.2025", "NIMBO Supermarkt GmbH", "NIMBO", -7_000, "EUR")],
                                                   iban: Self.third, file: "fictional-august.csv")])
        _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 12, date: "2025-08-10",
                                                        what: "Fictional market stall", category: "groceries"))
        let file = try #require(try await phone.export().imports.first { $0.fileName == "fictional-august.csv" })
        try await phone.setImportLeftOut(file.id, to: true)
        let store = DashboardStore(phone: phone)
        await store.reload(language: .english)

        let groceries = try #require(try expectTheSum(store, "Groceries", .expenses, label: "month left out"))
        let august = groceries.months.first { $0.key == "2025-08" }
        #expect(august != nil, "August has cash, so it can be chosen")
        #expect(august?.page.amount == "€12", "August's page counts the cash, not the bank payment left out")
        #expect(groceries.all.amount == "€182", "€80 + €90 + €12; the €70 left out stays out")
    }

    // MARK: 4. the line and the average

    @Test func theLineSaysAllMonthsAndTheAverageStays() async throws {
        let (_, store) = try await T.store(AverageData.payments())
        let september = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-09",
                                                        language: .english))
        let all = try #require(store.categoryPage("Groceries", side: .expenses, month: "2025-09", allMonths: true,
                                                  language: .english))
        #expect(all.amount == "€540", "€100 + €150 + €120 + €130 + the running October's €40")
        #expect(all.monthName == "All months")
        #expect(all.average == "Ø\u{a0}€125" && all.average == september.average, "the category's average month")
        #expect(all.averageSpoken == "Average €125")
        let german = try #require(store.categoryPage("Groceries", side: .expenses, month: nil, allMonths: true,
                                                     language: .german))
        #expect(german.amount == "540\u{a0}€" && german.monthName == "Alle Monate" && german.average == "Ø\u{a0}125\u{a0}€")
        // Hobbies, €60 in July only: its average from July on beside its total.
        let hobbies = try #require(store.categoryPage("Hobbies", side: .expenses, month: nil, allMonths: true,
                                                      language: .english))
        let hobbiesMonth = try #require(store.categoryPage("Hobbies", side: .expenses, month: "2025-09",
                                                           language: .english))
        #expect(hobbies.amount == "€60" && hobbies.monthName == "All months")
        #expect(hobbies.average != nil && hobbies.average == hobbiesMonth.average)
    }

    // MARK: helpers

    /// One category's all-months page beside its month pages.
    private struct Pages {
        let all: CategoryPage
        /// Each month the all-months page offers, newest first, with its month page.
        let months: [(key: String, page: CategoryPage)]
        /// The store's month figures of the month pages that show one, in cents, added up.
        let exact: Int
        /// The month pages' figures as they read, in cents, added up.
        let shown: Int
        var expected: String { Money.totalOrCents(Double(exact.magnitude) / 100, language: .english) }
    }

    /// The category's all-months page and its month pages; for a category that counts (`strict`), each month page is
    /// checked to show the store's month figure. Nil without an all-months page.
    private func pages(_ store: DashboardStore, _ name: String, _ side: DashboardSide, label: String,
                       strict: Bool) throws -> Pages? {
        guard let all = store.categoryPage(name, side: side, month: nil, allMonths: true, language: .english) else {
            return nil
        }
        var months: [(key: String, page: CategoryPage)] = [], exact = 0, shown = 0
        for key in all.months.map(\.key) {
            let page = try #require(store.categoryPage(name, side: side, month: key, language: .english),
                                    "\(label): \(side) \(name) has no page for \(key)")
            #expect(page.month == key, "\(label): \(side) \(name)'s page for \(key) opened on \(page.month ?? "none")")
            if let amount = page.amount {
                let figure = store.categoryAmount(name, side: side, month: key)
                if strict {
                    #expect(amount == Money.totalOrCents(abs(figure), language: .english),
                            "\(label): \(side) \(name) \(key) shows \(amount) for the store's \(figure)")
                }
                exact += Cents.of(figure)
                shown += try #require(Self.cents(amount), "\(amount) reads as money")
            }
            months.append((key, page))
        }
        return Pages(all: all, months: months, exact: exact, shown: shown)
    }

    /// The all-months figure is the month pages' figures added up (exact cents, rounded once), opened from any month;
    /// in any case within the rounding of what the month pages show. Its line says "All months".
    @discardableResult
    private func expectTheSum(_ store: DashboardStore, _ name: String, _ side: DashboardSide, label: String,
                              strict: Bool = true) throws -> Pages? {
        guard let pages = try pages(store, name, side, label: label, strict: strict) else { return nil }
        let all = pages.all
        let keys = pages.months.map(\.key)
        if pages.months.allSatisfy({ $0.page.amount == nil }) {
            #expect(all.amount == nil || all.amount == "€0",
                    "\(label): \(side) \(name) shows \(all.amount ?? "nil") where no month page shows a figure")
        } else if strict {
            let sums = "\(pages.expected) (\(pages.exact) ct exact, \(pages.shown) ct as shown)"
            #expect(all.amount == pages.expected,
                    "\(label): \(side) \(name) shows \(all.amount ?? "nil"); its month pages add up to \(sums)")
        }
        if let figure = Self.cents(all.amount), !pages.months.allSatisfy({ $0.page.amount == nil }) {
            #expect(abs(figure - pages.shown) <= 50 * (pages.months.count + 1),
                    "\(label): \(side) \(name) shows \(figure) ct, far from the shown months' \(pages.shown) ct")
        }
        #expect(all.monthName == "All months", "\(label): \(side) \(name) says \(all.monthName)")
        for key in Set([keys.first, keys.last].compactMap { $0 }) {
            #expect(store.categoryPage(name, side: side, month: key, allMonths: true, language: .english)?.amount
                    == all.amount, "\(label): \(side) \(name) opened from \(key)")
        }
        return pages
    }

    /// Every category on both sides: the sum, every month offered, the average kept where the month pages have one.
    /// Categories that count on no side (Savings & investing, Own transfers) only need to agree with their month pages.
    private func expectEveryCategory(_ store: DashboardStore, label: String) throws {
        let dashboard = try #require(store.dashboard, "\(label) has no dashboard")
        let selectable = Set(dashboard.selectableMonths.map(\.key))
        #expect(selectable.count >= 3, "\(label) has \(selectable.count) months")
        var checked = 0
        for (side, categories, totals) in [(DashboardSide.expenses, dashboard.categories, dashboard.total.categories),
                                           (.income, dashboard.incomeBuckets, dashboard.total.incomeBuckets)] {
            let withMoney = Set(totals.filter { $0.total != 0 }.map(\.name))
            for category in categories {
                let counts = category.kind != .transfer
                guard let pages = try expectTheSum(store, category.name, side, label: label, strict: counts) else {
                    #expect(!(counts && withMoney.contains(category.name)),
                            "\(label): \(side) \(category.name) has money but no all-months page")
                    continue
                }
                #expect(Set(pages.months.map(\.key)) == selectable,
                        "\(label): \(side) \(category.name) offers \(pages.months.map(\.key))")
                if pages.months.contains(where: { $0.page.average != nil }) {
                    #expect(pages.all.average != nil, "\(label): \(side) \(category.name) lost its average")
                }
                if counts && withMoney.contains(category.name) { checked += 1 }
            }
        }
        #expect(checked >= 4, "\(label): \(checked) categories with money checked")
    }

    /// A page's English figure in cents: "€1,234" is 123,400, "€0.40" is 40.
    private static func cents(_ text: String?) -> Int? {
        guard let text, text.hasPrefix("€") else { return nil }
        let number = text.dropFirst().replacingOccurrences(of: ",", with: "")
        guard let value = Decimal(string: number, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        return NSDecimalNumber(decimal: value * 100).intValue
    }

    /// A made-up bank file: day, name, purpose, cents (negative: out), currency.
    private static func bank(_ rows: [(String, String, String, Int, String)], iban: String, file: String) -> ImportFile {
        var lines = ["IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;"
                     + "Betrag;Währung;Soll/Haben;Saldo nach Buchung"]
        for (day, who, text, cents, currency) in rows {
            let amount = String(format: "%d,%02d", abs(cents) / 100, abs(cents) % 100)
            lines.append("\(iban);\(day);\(day);\(who);Kartenzahlung;\(text);\(amount);\(currency);\(cents < 0 ? "S" : "H");")
        }
        return ImportFile(name: file, data: Data((lines.joined(separator: "\n") + "\n").utf8))
    }
}
