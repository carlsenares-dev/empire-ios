import Foundation
import Testing
@testable import Aresium

@MainActor
struct WidgetStatementTests {
    private func directory() throws -> URL {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("build/WidgetStatementTests/" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    /// A snapshot as the app wrote it before it had income and the result (today's format, field for field).
    private let before = """
        {"monthKey":"2025-10","monthLabel":"October 2025","daysInMonth":31,"dayExpenseRunning":[10.51,10.51],
         "expense":10.51,"newestTransactionDate":"2025-10-02",
         "categories":[{"name":"Groceries","icon":"ShoppingCart","color":"#34E27A","total":10.51}],"phone":true}
        """

    @Test func snapshotsWrittenBeforeTheChangeDecode() throws {
        let snapshot = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(before.utf8))
        #expect(snapshot.monthKey == "2025-10" && snapshot.expense == 10.51 && snapshot.phone)
        #expect(snapshot.categories.map(\.name) == ["Groceries"])
        #expect(snapshot.income == nil && snapshot.result == nil)
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot)) == snapshot)
        // Nothing to show for the statement from such a snapshot; the widget shows what it showed.
        let now = try NumbersTest.day("2025-10-24")
        #expect(WidgetStatement(snapshot: snapshot, locked: false, now: now, calendar: WidgetFormatting.calendar) == nil)
        // The store reads it too, so a widget keeps working until the app writes a new one.
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(before.utf8).write(to: root.appendingPathComponent("widget-snapshot.json"))
        #expect(WidgetSnapshotStore(directory: root).load() == snapshot)
    }

    @Test func thePublisherWritesIncomeAndTheMonthsOwnResult() async throws {
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let files = WidgetSnapshotStore(directory: root)
        let phone = try await PhoneCountingTests.backend()
        try await phone.ledger.restore(LedgerExport(schema: 10, exported: "2025-10-30",
            accounts: [LedgerAccount(id: NumbersTest.account, name: "Fictional Bank")],
            payments: [NumbersTest.payment("pay", "2025-10-01", "10.49", category: "salary"),
                       NumbersTest.payment("shop", "2025-10-02", "-10.51", category: "groceries")],
            categories: [ChosenCategory(id: "groceries", order: 0), ChosenCategory(id: "salary", order: 1)],
            learned: [], layouts: []), catalog: #require(phone.catalog))
        try await phone.refresh()
        let store = DashboardStore(phone: phone, widgetPublisher: WidgetSnapshotPublisher(store: files, gate: WidgetGate(allowsAmounts: true), reloadTimelines: {}))
        await store.reload()
        let saved = try #require(files.load())
        #expect(saved.monthKey == "2025-10" && saved.income == 10.49 && saved.expense == 10.51)
        let month = try #require(store.monthResult(month: "2025-10"))
        #expect(saved.result == month.value && saved.result == -0.02, "the month's own result, in whole cents")
        let now = try NumbersTest.day("2025-10-24")
        let statement = try #require(WidgetStatement(snapshot: saved, locked: false, now: now,
                                                     calendar: WidgetFormatting.calendar))
        #expect(statement == WidgetStatement(snapshot: saved, locked: false, now: now, calendar: WidgetFormatting.calendar))
        #expect(statement.income == 10.49 && statement.expense == 10.51 && statement.result == -0.02)
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(saved)) == saved)
    }

    @Test func aStaleSnapshotOrALockedAppShowsNoAmounts() async throws {
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let files = WidgetSnapshotStore(directory: root)
        let store = DashboardStore(sample: try Dashboard.sample(),
                                   widgetPublisher: WidgetSnapshotPublisher(store: files, gate: WidgetGate(allowsAmounts: true), reloadTimelines: {}))
        await store.reload()
        let saved = try #require(files.load())
        #expect(saved.monthKey == "2025-10" && saved.income == 3_235 && saved.result == 2_195)
        // Noon in the widgets' own calendar (UTC), so the device's time zone can't move a day into the month before.
        let calendar = WidgetFormatting.calendar
        let october = try #require(calendar.date(from: DateComponents(year: 2025, month: 10, day: 30, hour: 12)))
        let november = try #require(calendar.date(from: DateComponents(year: 2025, month: 11, day: 1, hour: 12)))
        #expect(WidgetStatement(snapshot: saved, locked: false, now: october, calendar: calendar) != nil)
        #expect(WidgetStatement(snapshot: saved, locked: false, now: november, calendar: calendar) == nil,
                "a month the calendar has left")
        #expect(WidgetStatement(snapshot: saved, locked: true, now: october, calendar: calendar) == nil, "the lock is on")
        #expect(WidgetStatement(snapshot: nil, locked: false, now: october, calendar: calendar) == nil)
        // While the lock is on the app keeps no numbers for the widgets, the new ones included.
        try store.widgetPublisher.hideAmounts()
        #expect(files.load() == nil)
        await store.reloadAfterImport()
        #expect(files.load() == nil)
    }
}
