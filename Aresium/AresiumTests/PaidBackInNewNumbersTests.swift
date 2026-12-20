import Foundation
import Testing
@testable import Aresium

/// "Take off money paid back" (Settings) changes every new figure, the widget's included: each sum uses the counted
/// amounts (`countedAmount`) or the engine's totals, which follow the setting.
@MainActor
struct PaidBackInNewNumbersTests {
    @Test func takeOffMoneyPaidBackOnAndOffChangesEveryNewFigure() async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("build/PaidBackInNewNumbersTests/" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = WidgetSnapshotStore(directory: root)
        let phone = try await PhoneCountingTests.backend()
        try await phone.ledger.restore(LedgerExport(schema: 10, exported: "2025-10-30",
            accounts: [LedgerAccount(id: NumbersTest.account, name: "Fictional Bank")],
            payments: [NumbersTest.payment("pay", "2025-10-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
                       NumbersTest.payment("trip", "2025-10-10", "-1000.00", category: "groceries", name: "Fiktiv Reise"),
                       NumbersTest.payment("shop", "2025-10-12", "-250.00", category: "other", name: "Fiktiv Laden"),
                       NumbersTest.payment("back", "2025-10-20", "400.00", category: "salary", name: "Fiktiv Freundin")],
            categories: ["other", "groceries", "salary"].enumerated().map { ChosenCategory(id: $0.element, order: $0.offset) },
            learned: [], layouts: []), catalog: #require(phone.catalog))
        try await phone.refresh()
        let store = DashboardStore(phone: phone, widgetPublisher: WidgetSnapshotPublisher(store: files, gate: WidgetGate(allowsAmounts: true), reloadTimelines: {}))
        await store.reload(language: .english)
        _ = try await store.setPayback(from: "back", to: "trip", amount: 400)
        let trip = try AverageData.key(store, payment: "trip")

        // On (the default): the trip counts €600, the €400 back is in no income.
        #expect(store.subtractPaybacks)
        let on = try #require(store.statement(.month("2025-10"), language: .english))
        #expect(on.income == "+€2,000" && on.expenses == "−€850" && on.result == "+€1,150")
        let sharesOn = try #require(store.shares(side: .expenses, scope: .month("2025-10"), language: .english))
        #expect(sharesOn.shares.map(\.id) == ["Groceries", "Other"])
        #expect(sharesOn.shares.map(\.fraction) == [600.0 / 850, 250.0 / 850] && sharesOn.shares.map(\.label) == ["71%", "29%"])
        let rankingOn = try #require(store.nameRanking)
        #expect(rankingOn.rows.map(\.name) == ["Fiktiv Reise", "Fiktiv Laden", "Fiktiv Werke"])
        #expect(rankingOn.rows.map(\.amount) == [600, 250, 2_000])
        #expect(store.namePeriod(trip)?.spent == 600)
        #expect(store.categorySummary("Groceries", side: .expenses, month: "2025-10", language: .english)?.total == "€600")
        let widgetOn = try #require(files.load())
        #expect(widgetOn.expense == 850 && widgetOn.income == 2_000 && widgetOn.result == 1_150)

        // Off: everything counts as booked.
        await store.setSubtractPaybacks(false)
        let off = try #require(store.statement(.month("2025-10"), language: .english))
        #expect(off.income == "+€2,400" && off.expenses == "−€1,250" && off.result == "+€1,150")
        let sharesOff = try #require(store.shares(side: .expenses, scope: .month("2025-10"), language: .english))
        #expect(sharesOff.shares.map(\.fraction) == [0.8, 0.2] && sharesOff.shares.map(\.label) == ["80%", "20%"])
        let rankingOff = try #require(store.nameRanking)
        #expect(rankingOff.rows.map(\.name) == ["Fiktiv Reise", "Fiktiv Laden", "Fiktiv Werke", "Fiktiv Freundin"])
        #expect(rankingOff.rows.map(\.amount) == [1_000, 250, 2_000, 400])
        #expect(store.namePeriod(trip)?.spent == 1_000)
        #expect(store.categorySummary("Groceries", side: .expenses, month: "2025-10", language: .english)?.total
                == "€1,000")
        let widgetOff = try #require(files.load())
        #expect(widgetOff.expense == 1_250 && widgetOff.income == 2_400 && widgetOff.result == 1_150)

        await store.setSubtractPaybacks(true)
        #expect(store.statement(.month("2025-10"), language: .english) == on)
        let widgetAgain = try #require(files.load())
        #expect(widgetAgain.income == 2_000)
    }

    @Test func aRepaymentInTheFollowingMonthMovesBothMonthsAsItShould() async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("build/PaidBackInNewNumbersTests/" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = WidgetSnapshotStore(directory: root)
        let phone = try await PhoneCountingTests.backend()
        try await phone.ledger.restore(LedgerExport(schema: 10, exported: "2025-10-30",
            accounts: [LedgerAccount(id: NumbersTest.account, name: "Fictional Bank")],
            payments: [NumbersTest.payment("pay9", "2025-09-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
                       NumbersTest.payment("trip", "2025-09-10", "-1000.00", category: "groceries", name: "Fiktiv Reise"),
                       NumbersTest.payment("shop", "2025-09-12", "-250.00", category: "other", name: "Fiktiv Laden"),
                       NumbersTest.payment("pay10", "2025-10-01", "2000.00", category: "salary", name: "Fiktiv Werke"),
                       NumbersTest.payment("food", "2025-10-03", "-100.00", category: "groceries", name: "Fiktiv Markt"),
                       NumbersTest.payment("back", "2025-10-20", "400.00", category: "salary", name: "Fiktiv Freundin")],
            categories: ["other", "groceries", "salary"].enumerated().map { ChosenCategory(id: $0.element, order: $0.offset) },
            learned: [], layouts: []), catalog: #require(phone.catalog))
        try await phone.refresh()
        let store = DashboardStore(phone: phone, widgetPublisher: WidgetSnapshotPublisher(store: files, gate: WidgetGate(allowsAmounts: true), reloadTimelines: {}))
        await store.reload(language: .english)
        // September's trip, €400 of it paid back in October.
        _ = try await store.setPayback(from: "back", to: "trip", amount: 400)
        func categories(_ side: DashboardSide, _ month: String) -> [String] {
            store.rows(side: side, scope: .month(month)).map { "\($0.category.name) \($0.total)" }
        }

        // On: the €400 comes off September's trip and is no income in October.
        #expect(store.subtractPaybacks)
        let septemberOn = try #require(store.statement(.month("2025-09"), language: .english))
        #expect(septemberOn.income == "+€2,000" && septemberOn.expenses == "−€850" && septemberOn.result == "+€1,150")
        #expect(categories(.expenses, "2025-09") == ["Groceries 600.0", "Other 250.0"])
        let octoberOn = try #require(store.statement(.month("2025-10"), language: .english))
        #expect(octoberOn.income == "+€2,000" && octoberOn.expenses == "−€100" && octoberOn.result == "+€1,900")
        #expect(store.rows(side: .income, scope: .month("2025-10")).map(\.total) == [2_000])
        #expect(categories(.expenses, "2025-10") == ["Groceries 100.0"])
        // The widget shows October: its result follows the setting; its spending categories are October's, which the
        // payback (on September's trip) doesn't touch.
        let widgetOn = try #require(files.load())
        #expect(widgetOn.monthKey == "2025-10")
        #expect(widgetOn.income == 2_000 && widgetOn.expense == 100 && widgetOn.result == 1_900)
        #expect(widgetOn.categories.filter { $0.total != 0 }.map { "\($0.name) \($0.total)" } == ["Groceries 100.0"])

        // Off: everything counts as booked, the trip in full in September and the €400 as October's income.
        await store.setSubtractPaybacks(false)
        let septemberOff = try #require(store.statement(.month("2025-09"), language: .english))
        #expect(septemberOff.income == "+€2,000" && septemberOff.expenses == "−€1,250" && septemberOff.result == "+€750")
        #expect(categories(.expenses, "2025-09") == ["Groceries 1000.0", "Other 250.0"])
        let octoberOff = try #require(store.statement(.month("2025-10"), language: .english))
        #expect(octoberOff.income == "+€2,400" && octoberOff.expenses == "−€100" && octoberOff.result == "+€2,300")
        #expect(store.rows(side: .income, scope: .month("2025-10")).map(\.total) == [2_400])
        #expect(categories(.expenses, "2025-10") == ["Groceries 100.0"])
        let widgetOff = try #require(files.load())
        #expect(widgetOff.monthKey == "2025-10")
        #expect(widgetOff.income == 2_400 && widgetOff.expense == 100 && widgetOff.result == 2_300)
        #expect(widgetOff.categories == widgetOn.categories)
    }
}
