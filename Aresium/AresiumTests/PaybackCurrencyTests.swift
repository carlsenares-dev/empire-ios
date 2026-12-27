import Foundation
import Testing
@testable import Aresium

/// The amount of a payback, typed in the home currency.
@MainActor
struct PaybackCurrencyTests {
    private typealias T = HomeTest
    private static let yen = HomeCurrency("JPY")!

    private static func other(_ amount: Double) -> Transaction {
        Transaction(id: "in", date: "2025-10-29", day: 29, month: "2025-10", amount: amount, categoryName: "Other", tags: [],
                    place: "Fictional Friend", city: "", categoriesIn: [], incomeBuckets: ["Other"])
    }

    @Test func whatIsTypedFollowsTheHomeCurrencysDecimals() {
        #expect(PaybackAmountCheck("1,200", maximum: 1_200, home: Self.yen) == .ok(1_200))
        #expect(PaybackAmountCheck("1201", maximum: 1_200, home: Self.yen) == .tooMuch)
        #expect(PaybackAmountCheck("12.50", maximum: 1_200, home: Self.yen) == .noDecimals)
        #expect(PaybackAmountCheck("0", maximum: 1_200, home: Self.yen) == .empty)
        #expect(PaybackAmountCheck("12.50", maximum: 64, home: T.pounds) == .ok(12.5))
    }

    /// Never a part of a yen, and never more than either payment has.
    @Test func theAmountOfferedIsWholeWithoutDecimals() {
        func offered(_ amount: Double, rest: Double, of free: Double, _ home: HomeCurrency) -> Double {
            PaybackPick(PaybackSuggestion(transaction: Self.other(free), state: PaybackState(direction: .moneyIn, rest: free), fit: .half,
                                          amount: amount), rest: rest, home: home).suggested
        }
        #expect(offered(2_250.5, rest: 4_501, of: 2_250.5, Self.yen) == 2_250)
        #expect(offered(1_500.67, rest: 1_500.99, of: 1_500.67, Self.yen) == 1_500)
        #expect(offered(1_500, rest: 4_501, of: 1_500, Self.yen) == 1_500)
        #expect(offered(2_250.5, rest: 4_501, of: 2_250.5, T.pounds) == 2_250.5)
    }

    @Test(arguments: [("EUR", "€", "0.00", "10.00"), ("GBP", "£", "0.00", "10.00"), ("CHF", "CHF", "0.00", "10.00"), ("JPY", "¥", "0", "10")])
    func theWindowIsInTheHomeCurrency(code: String, symbol: String, placeholder: String, prefill: String) async throws {
        try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
            try await T.open {
                let home = try #require(HomeCurrency(code))
                let phone = try await PhoneCountingTests.backend(chosen: ["groceries", "other"])
                _ = try await phone.ledger.add(T.file([T.row("dinner", code), T.row("friend", code, name: "Fictional Friend", amount: "10.00")]),
                                               account: T.account, fileName: "fictional.csv", home: home)
                try await phone.refresh()
                let store = DashboardStore(phone: phone)
                await store.reload()
                #expect(HomeCurrency.current == home && store.error == nil)
                #expect(HomeCurrency.current.symbol(language: .english) == symbol)
                #expect(ReceiptAmount.placeholder(language: .english) == placeholder)
                let dinner = try #require(store.dashboard?.transactions.first { $0.amount == -20 })
                let page = store.transactionDetailStore(for: dinner)
                await page.load()
                await page.paybacks.load()
                page.paybacks.begin(detail: try #require(page.detail))
                let window = try #require(page.paybacks.window)
                await window.load()
                window.toggle(try #require(window.suggestions?.first))
                window.next()
                #expect(window.amountText == prefill && window.canConfirm && window.refusedTyping == nil)
                window.amountText = "2.50"
                #expect(window.canConfirm == (home.decimals == 2))
                #expect(window.refusedTyping == (home.decimals == 2 ? nil : "\(code) has no decimals.") && window.check != .tooMuch)
                if home.decimals == 0 { #expect(window.afterAmount == nil) }
                for (text, refused) in [("4 5", "Type the amount."), ("12-34", "Type the amount."), ("", nil), ("0", nil)] {
                    window.amountText = text
                    #expect(!window.canConfirm && window.refusedTyping == refused, "\(text)")
                }
                window.amountText = "4"
                #expect(await window.confirm())
                #expect(store.dashboard?.total.expense == 16)
                // Changing the link: its amount as it is typed.
                await page.refresh()
                let detail = try #require(page.detail)
                let link = try #require(PaybackSectionContent(detail: detail, state: page.paybacks.state).links.first)
                page.paybacks.edit(link, detail: detail)
                let change = try #require(page.paybacks.window)
                await change.load()
                #expect(change.amountText == (home.decimals == 2 ? "4.00" : "4") && !change.canConfirm)
            }
        }
    }
}
