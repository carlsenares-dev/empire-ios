import Foundation
import Testing
@testable import Aresium

/// The month review, the line of Foreign currency and the accounts missing from the Accounts tab, in other currencies
/// than the euro.
@MainActor
@Suite(.serialized)
struct SurfaceCurrencyTests {
    private typealias T = HomeTest
    private static let yen = HomeCurrency("JPY")!, krona = HomeCurrency("SEK")!

    // MARK: the month review

    private static func date(_ day: String) -> Date { ReceiptDay.date(day)! }

    private func review(_ home: HomeCurrency, expense: Double, income: Double, top: Double?,
                        language: AppLanguage) throws -> String {
        let month = MonthData(expense: expense, income: income, categories: top.map { [CategoryTotal(name: "Groceries", total: $0)] } ?? [],
                              incomeBuckets: [], endBalance: nil, dayExpense: [], dayExpenseRunning: [], dayIncome: [], dayBalance: [])
        let payment = Transaction(id: "made-up", date: "2025-10-12", day: 12, month: "2025-10", amount: -20, categoryName: "Groceries",
                                  tags: [], place: "Sample shop", city: "", categoriesIn: ["Groceries"], incomeBuckets: [])
        var dashboard = Dashboard(version: 2, months: [Month(key: "2025-10", label: "October 2025", short: "Oct", year: 2025, month: 9,
                                                             days: 31, partial: false)],
                                  categories: [], incomeBuckets: [], transactions: [payment],
                                  overview: Overview(expense: [], income: [], balance: []), total: month.totals,
                                  byMonth: ["2025-10": month], spend: [:], income: [:], pick: CategoryChoices(spend: [], income: []))
        dashboard.homeCurrency = home
        // What the app shows meanwhile doesn't matter: the review is planned from the dashboard.
        let shown: HomeCurrency = home == .euro ? T.pounds : .euro
        let planned = HomeCurrency.$scoped.withValue(shown) {
            MessagePlan.requests(preferences: MessagePreferences(enabled: true, importReminder: false), history: MessageHistory(),
                                 context: MessageContext(storeOpen: true, language: language), dashboard: dashboard,
                                 accountsByMonth: [:], now: Self.date("2025-11-02"), calendar: ReceiptDay.calendar)
        }
        return try #require(planned.first).body
    }

    @Test func theReviewIsInTheDashboardsCurrency() throws {
        // The group separator and the space of each language; nothing after the point where there is nothing to say.
        #expect(try review(T.pounds, expense: 1234, income: 2100.5, top: 320.05, language: .english)
                == "October: £1,234 spent, £2,100.50 in. Most on Groceries: £320.05.")
        #expect(try review(T.pounds, expense: 1234.5, income: 0, top: nil, language: .english) == "October: £1,234.50 spent, £0 in.")
        #expect(try review(T.pounds, expense: 1234, income: 2100.5, top: 320.05, language: .german)
                == "Oktober: 1.234\u{a0}£ ausgegeben, 2.100,50\u{a0}£ eingenommen. Am meisten für Groceries: 320,05\u{a0}£.")
        #expect(try review(Self.yen, expense: 90_000, income: 300_000, top: 4500, language: .english)
                == "October: ¥90,000 spent, ¥300,000 in. Most on Groceries: ¥4,500.")
        #expect(try review(Self.yen, expense: 90_000, income: 300_000, top: nil, language: .german)
                == "Oktober: 90.000\u{a0}¥ ausgegeben, 300.000\u{a0}¥ eingenommen.")
        #expect(try review(Self.krona, expense: 1234, income: 10, top: nil, language: .german)
                == "Oktober: 1.234\u{a0}kr ausgegeben, 10\u{a0}kr eingenommen.")
        // Added up from hundredths, a whole amount can come out a hair off.
        #expect(try review(T.pounds, expense: 0.1 + 0.2 + 0.7, income: 1234.9999999, top: nil, language: .english)
                == "October: £1 spent, £1,235 in.")
    }

    /// The euro's own way: the sign behind the number after a plain space, in both languages.
    @Test func inEurosTheReviewStaysAsItWas() throws {
        #expect(try review(.euro, expense: 1234, income: 2100.5, top: 320.05, language: .english)
                == "October: 1,234 € spent, 2,100.5 € in. Most on Groceries: 320.05 €.")
        #expect(try review(.euro, expense: 1234, income: 2100.5, top: nil, language: .german)
                == "Oktober: 1.234 € ausgegeben, 2.100,5 € eingenommen.")
    }

    @Test func aChangeOfTheCurrencyPlansTheReviewAgain() async throws {
        try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
            try await T.open {
                let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
                _ = try await phone.ledger.add(T.file([T.row("euros", "EUR", amount: "-30.00"), T.row("pounds", amount: "-20.50")]),
                                               account: T.account, fileName: "own.csv", home: .euro)
                try await phone.refresh()
                let now = Self.date("2025-11-02"), center = FakeMessageCenter()
                let messages = AresiumMessages(defaults: PhoneTest.defaults(), center: center, now: { now },
                                               calendar: { ReceiptDay.calendar })
                messages.setContext(MessageContext(storeOpen: true, language: .english))
                messages.setStore(phone.ledger)
                messages.setEnabled(true)
                messages.recordImport(accounts: [T.account.id], addedPayments: 2)
                let store = DashboardStore(phone: phone)
                store.messages = messages
                let body = { () async -> String? in
                    await messages.idle()
                    return await center.requests().first { $0.identifier == "aresium.review.2025-10" }?.body
                }
                await store.reload()
                let euros = await body()
                #expect(euros?.contains("30 € spent") == true, "\(euros ?? "none")")
                try await store.changeHome(to: T.pounds)
                let pounds = await body()
                #expect(pounds?.contains("£20.50 spent") == true && pounds?.contains("€") == false, "\(pounds ?? "none")")
                // Nothing stays planned with the old amounts when the numbers can't be made.
                let work = PhoneWork(phone)
                work.intercept[.dashboard] = { throw PhoneWork.Failure() }
                try await store.changeHome(to: .euro)
                let former = await body()
                #expect(store.dashboard == nil && former == nil, "still planned: \(former ?? "")")
            }
        }
    }

    // MARK: Foreign currency's line

    @Test func theLineNamesTheHomeCurrencyByItsCode() {
        #expect(ForeignCurrencyRow.caption(home: .euro, language: .english) == "Not in euros, so in no total")
        #expect(ForeignCurrencyRow.caption(home: .euro, language: .german) == "Nicht in Euro, daher in keiner Summe")
        #expect(ForeignCurrencyRow.caption(home: T.pounds, language: .english) == "Not in GBP, so in no total")
        #expect(ForeignCurrencyRow.caption(home: Self.yen, language: .german) == "Nicht in JPY, daher in keiner Summe")
        #expect(HomeCurrency.$scoped.withValue(T.pounds) { ForeignCurrencyRow.caption(language: .english) } == "Not in GBP, so in no total")
    }

    // MARK: accounts missing from the chart

    private static func account(_ name: String) -> LedgerAccount { LedgerAccount(id: "bank:" + name, name: name) }

    /// A store with one import per account: its name and the currencies of its payments.
    private func store(_ accounts: [(String, [String])], home: HomeCurrency, day: String = T.day) async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend()
        for (name, codes) in accounts {
            let rows = codes.enumerated().map { T.row("\(name) \($0.offset)", $0.element, day: day) }
            _ = try await phone.ledger.add(T.file(rows), account: Self.account(name), fileName: name + ".csv", home: home)
        }
        try await phone.refresh()
        return phone
    }

    private func line(_ phone: PhoneBackend, _ language: AppLanguage = .english) async throws -> String? {
        let store = DashboardStore(phone: phone, showsCurrency: false)
        await store.reload()
        #expect(store.dashboard?.accounts?.error == nil && store.error == nil, "\(store.error ?? "")")
        return try #require(store.accountsTab(language: language)).without
    }

    @Test func accountsWithoutAPaymentInTheHomeCurrencyAreNamed() async throws {
        try await T.open {
            let one = try await store([("Abacus", ["GBP"]), ("Brook", ["EUR", "USD"]), ("Mixed", ["EUR", "GBP"])], home: T.pounds)
            #expect(try await line(one) == "Without Brook: another currency")
            #expect(try await line(one, .german) == "Ohne Brook: andere Währung")
            let two = try await store([("Abacus", ["GBP"]), ("Delta", ["USD"]), ("Brook", ["EUR"])], home: T.pounds)
            #expect(try await line(two) == "Without Brook and Delta: another currency")
            #expect(try await line(two, .german) == "Ohne Brook und Delta: andere Währung")
            let three = try await store([("Abacus", ["GBP"]), ("Delta", ["USD"]), ("Brook", ["EUR"]), ("Coral", ["EUR"])], home: T.pounds)
            #expect(try await line(three) == "Without Brook, Coral and 1 more: another currency")
            #expect(try await line(three, .german) == "Ohne Brook, Coral und 1 weiteres: andere Währung")
            let four = try await store([("Abacus", ["GBP"]), ("Delta", ["USD"]), ("Brook", ["EUR"]), ("Coral", ["EUR"]), ("Elm", ["CHF"])],
                                       home: T.pounds)
            #expect(try await line(four) == "Without Brook, Coral and 2 more: another currency")
            #expect(try await line(four, .german) == "Ohne Brook, Coral und 2 weitere: andere Währung")
            let none = try await store([("Abacus", ["GBP"]), ("Mixed", ["EUR", "GBP"])], home: T.pounds)
            #expect(try await line(none) == nil)
        }
    }

    /// The accounts of the line are exactly those the tab has no row for, before and after a change of the currency.
    @Test func theLineAndTheRowsTogetherAreEveryAccount() async throws {
        try await T.open {
            let phone = try await store([("Abacus", ["GBP"]), ("Brook", ["EUR"]), ("Mixed", ["EUR", "GBP"])], home: .euro)
            let shown = DashboardStore(phone: phone, showsCurrency: false)
            await shown.reload()
            let euros = try #require(shown.accountsTab(language: .english))
            #expect(euros.rows.map(\.name) == ["Brook", "Mixed"] && euros.without == nil, "euros name none, as before")
            for (home, rows, without) in [(T.pounds, ["Abacus", "Mixed"], "Without Brook: another currency"),
                                          // No account at all: no total, no graph, no row, and the line says why.
                                          (T.dollars, [], "Without Abacus, Brook and 1 more: another currency")] {
                #expect(try await phone.setHomeCurrency(home))
                await shown.reload()
                let tab = try #require(shown.accountsTab(language: .english), "\(home.code)")
                #expect(tab.rows.map(\.name) == rows && tab.without == without, "\(home.code): \(tab.rows.map(\.name)) \(tab.without ?? "")")
                #expect(tab.total == nil)
            }
        }
    }

    /// Only payments that count and are not in the future: neither can put an account into the chart or on the line.
    @Test func aLeftOutImportAndAFuturePaymentNameNoAccount() async throws {
        try await T.open {
            let phone = try await store([("Abacus", ["GBP"]), ("Brook", ["EUR"])], home: T.pounds)
            _ = try await phone.ledger.add(T.file([T.row("later", "EUR", day: "2099-01-01")]), account: Self.account("Later"),
                                           fileName: "later.csv", home: T.pounds)
            try await phone.refresh()
            #expect(try await line(phone) == "Without Brook: another currency")
            let brook = try #require(try await phone.export().imports.first { $0.account == Self.account("Brook").id })
            try await phone.setImportLeftOut(brook.id, to: true)
            try await phone.refresh()
            #expect(try await line(phone) == nil)
        }
    }
}
