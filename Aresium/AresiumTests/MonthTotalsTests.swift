import Foundation
import SwiftUI
import Testing
@testable import Aresium

@MainActor
@Suite(.serialized)
struct MonthTotalsTests {
    private static let job = "Fiktiv Werke GmbH", shop = "NIMBO Supermarkt GmbH"

    private func store(_ rows: [(String, String, String, Int)], chosen: [String] = ["groceries", "salary"]) async throws -> DashboardStore {
        let phone = try await PhoneCountingTests.backend(chosen: chosen)
        _ = try await phone.importFiles([PhoneTest.vrBank(rows)])
        let store = DashboardStore(phone: phone)
        await store.reload()
        return store
    }

    @Test func aMonthWithTransfersOnly() async throws {
        let store = try await store([("01.08.2025", Self.job, "Gehalt", 100_000),
                                     ("16.09.2025", "Quarz Sparkonto", "Sparrate", -20_000)])
        let month = DashboardScope.month("2025-09")
        #expect(store.notCounted(month: "2025-09").count == 1)
        #expect(store.result(month)?.value == 0 && store.result(month)?.income == 0)
        #expect(store.monthResult(month) == nil, "no result of its own")
    }

    // MARK: the same totals everywhere

    /// Each month's result, asked for by its month and while it is the one chosen, comes from its totals, and all of them
    /// make the dashboard's. `lists`: each side's categories add up to it too.
    private func agree(_ store: DashboardStore, lists: Bool = true) throws {
        let dashboard = try #require(store.dashboard)
        var sum = 0.0
        for month in dashboard.barMonthKeys {
            let scope = DashboardScope.month(month)
            let totals = try #require(store.totals(scope)), result = try #require(store.result(scope))
            #expect(result.income == totals.income && result.expense == totals.expense)
            sum += result.value
            store.showCurrent(month: month)
            #expect(store.result(.current) == result, "\(month): chosen")
            if totals.income != 0 || totals.expense != 0 {
                #expect(store.monthResult(scope) == result, "\(month): its own")
            } else {
                #expect(store.monthResult(scope) == nil)
            }
            for side in DashboardSide.allCases where lists {
                let listed = store.rows(side: side, scope: scope).reduce(0) { $0 + $1.total }
                #expect(abs(listed - (side == .income ? result.income : result.expense)) < 0.005, "\(month) \(side)")
            }
        }
        let all = try #require(store.result(.overview))
        #expect(all.income == dashboard.total.income && all.expense == dashboard.total.expense && !all.soFar)
        #expect(abs(all.value - sum) < 0.005, "all months make their sum")
        #expect(store.monthResult(.overview) == nil, "every month is no month")
    }

    @Test func theSampleAddsUp() async throws {
        let bundled = DashboardStore(sample: try Dashboard.sample())
        await bundled.reload()
        try agree(bundled, lists: false)                       // written by hand; its categories are only some of them
        let (phone, _) = try await PhoneSample.backend(empty: false)
        let sample = DashboardStore(phone: phone)
        await sample.reload()
        try agree(sample)
    }

    @Test func withMoneyPaidBackToo() async throws {
        let store = try await store([("01.10.2025", Self.job, "Gehalt", 100_000), ("02.10.2025", "Fiktivlokal", "Abendessen", -9_000),
                                     ("05.10.2025", "Erika Beispiel", "Danke fuer das Essen", 6_000)], chosen: ["salary", "eating-out"])
        let dinner = try #require(store.dashboard?.transactions.first { $0.amount == -90 })
        let back = try #require(store.dashboard?.transactions.first { $0.amount == 60 })
        _ = try await store.phone?.setPayback(from: back.id, to: dinner.id, amount: 60)
        await store.reload()
        #expect(store.result(.overview).map { [$0.income, $0.expense, $0.value] } == [1_000, 30, 970])
        try agree(store)
    }

    @Test func theBigNumbersParts() {
        let cases: [(Double, AppLanguage, [String])] = [
            (897, .english, ["+", "€", "897", ""]),
            (897, .german, ["+", "", "897", "€"]),
            (-1_334, .english, ["−", "€", "1,334", ""]),
            (-1_334, .german, ["−", "", "1.334", "€"]),
            (115_800, .german, ["+", "", "115.800", "€"]),
            (0, .english, ["", "€", "0", ""]),
            (0, .german, ["", "", "0", "€"]),
        ]
        for (value, language, expected) in cases {
            let parts = MonthRoot.Hero(Money.signedTotal(value, language: language))
            #expect([parts.sign, parts.prefix, parts.number, parts.suffix] == expected, "\(value) in \(language)")
        }
        #expect(MonthRoot.Hero("—").number == "—")
    }

    @Test func theMonthAndWhatItsNumberIs() async throws {
        let store = try await store([("01.09.2025", Self.job, "Gehalt", 51_300), ("11.10.2025", Self.shop, "NIMBO", -31_500)])
        let months = try #require(store.dashboard?.months), september = months[0], october = months[1]
        #expect(ResultWording.month(september, language: .english) == "September 2025")
        #expect(ResultWording.month(september, language: .german) == "September 2025")
        #expect(ResultWording.month(october, language: .english) == "October so far")
        #expect(ResultWording.month(october, language: .german) == "Oktober bisher")
        // VoiceOver.
        let gain = try #require(store.result(.month("2025-09"))), loss = try #require(store.result(.month("2025-10")))
        #expect(ResultWording.spoken(september, result: gain, language: .english) == "September, result plus €513")
        #expect(ResultWording.spoken(september, result: gain, language: .german) == "September, Summe plus 513\u{a0}€")
        #expect(ResultWording.spoken(october, result: loss, language: .english) == "October so far, result minus €315")
        #expect(ResultWording.spoken(october, result: loss, language: .german) == "Oktober bisher, Summe minus 315\u{a0}€")
        #expect(ResultWording.spoken(0.2, language: .english) == "€0")
    }
}
