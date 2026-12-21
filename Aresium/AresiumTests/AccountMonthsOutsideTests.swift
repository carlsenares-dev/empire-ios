import Foundation
import Testing
@testable import Aresium

@MainActor
struct AccountMonthsOutsideTests {
    private nonisolated static let paper = "fixture-paper"
    private nonisolated static let ribbon = "fixture-ribbon"

    @Test func noKnownBalanceShowsOnlyToday() throws {
        let tab = try Self.tab(january: [.paper(change: 1_000)], march: [.paper(change: -400)],
                               june: [.paper(change: 200)])
        let page = try #require(tab.account(Self.paper, month: nil))

        #expect(page.months.map(\.key) == ["2024-06"])
        #expect(page.months.map(\.name) == ["Today"])
        #expect(page.months.map(\.result) == [nil])
        #expect(page.offersBalanceEntry)
        #expect(page.balanceDay == "2024-06-07")
        #expect(page.earlierBalanceDay == nil)
        #expect(page.listsChosenMonth)
        #expect(page.graph.points.isEmpty)
    }

    @Test func balanceInFirstPaymentMonthHasNoEarlierEntry() throws {
        let tab = try Self.tab(january: [.paper()], february: [.paper(1_200, change: 1_200)],
                               june: [.paper(2_900, change: 400)])
        let page = try #require(tab.account(Self.paper, month: nil))

        #expect(page.months.map(\.key) == ["2024-06", "2024-05", "2024-04", "2024-03", "2024-02"])
        #expect(page.months.map(\.result) == ["€29", nil, nil, nil, "€12"])
        #expect(page.earlierBalanceDay == nil)
        #expect(!page.offersBalanceEntry)
    }

    @Test func firstBalanceAfterPaymentsOffersThePreviousMonthEnd() throws {
        let tab = try Self.tab(january: [.paper(change: -1_100)], february: [.paper()],
                               march: [.paper(3_200, change: 1_600)], april: [.paper(3_300, change: 100)],
                               may: [.paper(3_500, change: 200)], june: [.paper(3_800, change: 300)])
        let page = try #require(tab.account(Self.paper, month: nil))

        #expect(page.months.map(\.key) == ["2024-06", "2024-05", "2024-04", "2024-03"])
        #expect(page.months.map(\.result) == ["€38", "€35", "€33", "€32"])
        #expect(page.earlierBalanceDay == "2024-02-29")
    }

    @Test func zeroIsAFirstKnownBalance() throws {
        let tab = try Self.tab(january: [.paper(change: -500)], february: [.paper(change: 100)],
                               march: [.paper()], april: [.paper(0, change: 400)],
                               may: [.paper(900, change: 900)], june: [.paper(1_400, change: 500)])
        let page = try #require(tab.account(Self.paper, month: "2024-04"))

        #expect(page.months.map(\.key) == ["2024-06", "2024-05", "2024-04"])
        #expect(page.months.map(\.result) == ["€14", "€9", "€0"])
        #expect(page.balance == "€0")
        #expect(!page.offersBalanceEntry)
        #expect(page.listsChosenMonth)
        #expect(page.earlierBalanceDay == "2024-03-31")
    }

    @Test func gapAfterFirstBalanceStaysSelectableAndOffersEntry() throws {
        let tab = try Self.tab(january: [.paper()], february: [.paper()],
                               march: [.paper(1_600, change: 1_600)], april: [.paper(change: -200)],
                               may: [.paper(2_400, change: 1_000)], june: [.paper(2_700, change: 300)])
        let page = try #require(tab.account(Self.paper, month: "2024-04"))

        #expect(page.months.map(\.key) == ["2024-06", "2024-05", "2024-04", "2024-03"])
        #expect(page.months.map(\.result) == ["€27", "€24", nil, "€16"])
        #expect(page.month == "2024-04")
        #expect(page.listsChosenMonth)
        #expect(page.offersBalanceEntry)
        #expect(page.balanceDay == "2024-04-30")
        #expect(page.earlierBalanceDay == nil)
        #expect(page.keys == ["2024-01", "2024-02", "2024-03", "2024-04", "2024-05", "2024-06"])
        #expect(page.graph.points.map(\.index) == [2, 4, 5])
        #expect(page.graph.points.map(\.value) == [16, 24, 27])
        #expect(page.graph.marked == 3)
        #expect(page.graph.chosen == nil)
    }

    @Test func onlyAnOldBalanceStillAnchorsTheList() throws {
        let tab = try Self.tab(january: [.paper(change: 300)], february: [.paper(1_800, change: 1_500)],
                               april: [.paper(change: -300)], may: [.paper(change: 700)],
                               june: [.paper(change: -200)])
        let page = try #require(tab.account(Self.paper, month: nil))

        #expect(page.months.map(\.key) == ["2024-06", "2024-05", "2024-04", "2024-03", "2024-02"])
        #expect(page.months.map(\.result) == [nil, nil, nil, nil, "€18"])
        #expect(page.earlierBalanceDay == "2024-01-31")
        #expect(page.offersBalanceEntry)
        #expect(page.balanceDay == "2024-06-07")
        #expect(page.graph.points.map(\.index) == [1])
        #expect(page.graph.points.map(\.value) == [18])
    }

    @Test func typingTheEarlierBalanceExtendsTheListOneMonth() throws {
        let february = AccountSnapshot.paper(change: 500)
        let april = AccountSnapshot.paper(4_200, change: 600)
        let may = AccountSnapshot.paper(4_500, change: 300)
        let june = AccountSnapshot.paper(4_800, change: 300)
        let before = try Self.tab(january: [.paper()], february: [february], march: [.paper(change: 800)],
                                  april: [april], may: [may], june: [june])
        let oldPage = try #require(before.account(Self.paper, month: nil))
        #expect(oldPage.months.map(\.key) == ["2024-06", "2024-05", "2024-04"])
        #expect(oldPage.earlierBalanceDay == "2024-03-31")

        let after = try Self.tab(january: [.paper()], february: [february],
                                 march: [.paper(3_600, change: 800, typed: true)],
                                 april: [april], may: [may], june: [june], typedBalances: [Self.paper])
        let page = try #require(after.account(Self.paper, month: "2024-03"))

        #expect(page.months.map(\.key) == ["2024-06", "2024-05", "2024-04", "2024-03"])
        #expect(page.months.map(\.result) == ["€48", "€45", "€42", "€36"])
        #expect(page.earlierBalanceDay == "2024-02-29")
        #expect(page.balance == "€36")
        #expect(page.editsTypedBalance)
        #expect(!page.offersBalanceEntry)
        #expect(page.listsChosenMonth)
    }

    @Test func twoAccountsInOneProjectionHaveIndependentMonthLists() throws {
        let tab = try Self.tab(
            january: [.paper(1_300, change: 1_300), .ribbon()],
            february: [.paper(1_500, change: 200), .ribbon(change: -600)],
            march: [.paper(), .ribbon()],
            april: [.paper(2_100, change: 600), .ribbon()],
            may: [.paper(), .ribbon(600, change: 400)],
            june: [.paper(2_500, change: 400), .ribbon(1_100, change: 500)])
        let paper = try #require(tab.account(Self.paper, month: nil))
        let ribbon = try #require(tab.account(Self.ribbon, month: nil))

        #expect(paper.months.map(\.key) == ["2024-06", "2024-05", "2024-04", "2024-03", "2024-02", "2024-01"])
        #expect(paper.months.map(\.result) == ["€25", nil, "€21", nil, "€15", "€13"])
        #expect(paper.earlierBalanceDay == nil)
        #expect(ribbon.months.map(\.key) == ["2024-06", "2024-05"])
        #expect(ribbon.months.map(\.result) == ["€11", "€6"])
        #expect(ribbon.earlierBalanceDay == "2024-04-30")
    }

    @Test func openingAMonthBeforeTheListUsesThatMonthsEntryRule() throws {
        let tab = try Self.tab(january: [.paper()], february: [.paper(change: 700)],
                               march: [.paper()], april: [.paper(2_800, change: 300)],
                               june: [.paper(3_000, change: 200)])
        let february = try #require(tab.account(Self.paper, month: "2024-02"))
        let january = try #require(tab.account(Self.paper, month: "2024-01"))

        #expect(february.month == "2024-02")
        #expect(february.balance == nil)
        #expect(february.offersBalanceEntry)
        #expect(february.balanceDay == "2024-02-29")
        #expect(!february.listsChosenMonth)
        #expect(february.months.map(\.key) == ["2024-06", "2024-05", "2024-04"])
        #expect(february.earlierBalanceDay == "2024-03-31")
        #expect(january.month == "2024-01")
        #expect(!january.listsChosenMonth)
        #expect(!january.offersBalanceEntry)
    }

    // All snapshots are invented. A zero change can mean no payments this month,
    // including before the account's first payment.
    private struct AccountSnapshot {
        let id: String
        let balance: Int?
        let change: Int
        let typed: Bool

        static func paper(_ balance: Int? = nil, change: Int = 0, typed: Bool = false) -> Self {
            Self(id: AccountMonthsOutsideTests.paper, balance: balance, change: change, typed: typed)
        }

        static func ribbon(_ balance: Int? = nil, change: Int = 0) -> Self {
            Self(id: AccountMonthsOutsideTests.ribbon, balance: balance, change: change, typed: false)
        }

        func row(asOf: String) -> [String: Any] {
            let source = balance.map { _ in typed ? "typed" : "bank" }
            return ["accountId": id, "balanceCents": balance ?? NSNull(), "changeCents": change,
                    "source": source ?? NSNull(), "sourceDay": source == "bank" ? asOf : NSNull()]
        }
    }

    private static func tab(january: [AccountSnapshot], february: [AccountSnapshot] = [.paper()],
                            march: [AccountSnapshot] = [.paper()], april: [AccountSnapshot] = [.paper()],
                            may: [AccountSnapshot] = [.paper()], june: [AccountSnapshot],
                            typedBalances: Set<String> = []) throws -> AccountsPage {
        let days = ["2024-01-31", "2024-02-29", "2024-03-31", "2024-04-30", "2024-05-31", "2024-06-07"]
        let snapshots = [january, february, march, april, may, june]
        let points = zip(days, snapshots).map { day, accounts in point(asOf: day, accounts: accounts) }
        let months = Dictionary(uniqueKeysWithValues: zip(days.map { String($0.prefix(7)) }, points))
        let projection: [String: Any] = [
            "latest": point(asOf: "2024-06-07", accounts: june),
            "months": months,
            "absolutePoints": zip(days, points).map { day, point in
                ["asOf": day, "totalCents": point["totalCents"] ?? NSNull()]
            },
            "changePoints": [],
            "transfersByMonth": [:]
        ]
        let data = try JSONSerialization.data(withJSONObject: projection)
        let accounts = try JSONDecoder().decode(AccountsProjection.self, from: data)
        return try #require(AccountsPage(accounts, names: [paper: "Pretend Paper", ribbon: "Pretend Ribbon"],
                                         typedBalances: typedBalances, months: [],
                                         savings: "Savings & investing", ownTransfers: "Own transfers",
                                         language: .english))
    }

    private static func point(asOf: String, accounts: [AccountSnapshot]) -> [String: Any] {
        let balances = accounts.compactMap(\.balance)
        let total = !balances.isEmpty && balances.count == accounts.count ? balances.reduce(0, +) : nil
        return ["asOf": asOf, "knownCount": balances.count, "accountCount": accounts.count,
                "totalCents": total ?? NSNull(), "rows": accounts.map { $0.row(asOf: asOf) },
                "openingCents": NSNull(), "changeSinceStartCents": 0, "bookedChangeCents": 0,
                "resultCents": 0, "savingsAndInvestingCents": 0, "ownTransfersCents": 0,
                "paybackAdjustmentCents": 0, "receiptAndCashEntriesCents": 0,
                "coveredCashCents": 0, "paypalFoldingTimingCents": 0,
                "savingsAndInvestingOutCents": 0, "savingsAndInvestingInCents": 0,
                "ownTransfersOutCents": 0, "ownTransfersInCents": 0, "notCountedGrossCents": 0]
    }
}
