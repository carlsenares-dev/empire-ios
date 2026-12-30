import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// The Month screen's line for the payments not sorted: its number, when it shows, that it opens Quick sort and goes with the
/// last payment. The card on Not sorted's list shows for the same payments.
@MainActor
@Suite(.serialized)
struct UnsortedLineTests {
    private typealias Fixture = LeaveUnsortedFixture

    private func line(_ app: ShownApp) -> NSObject? { app.control(id: "unsortedLine") }

    /// The Month screen at rest with its months, and what Quick sort has to go through known: a line that isn't there now is
    /// left out, not on its way.
    private func monthScreen(_ app: ShownApp) async throws {
        try await app.wait("the Month screen") {
            app.rests && app.windows.isEmpty && app.control(id: "expensesCard") != nil && !app.identifiers("month-").isEmpty
        }
    }

    private func opensQuickSort(_ app: ShownApp) async throws {
        let line = try #require(line(app))
        #expect(line.accessibilityTraits.contains(.button))
        #expect(line.accessibilityActivate())
        try await app.wait("Quick sort") { app.windows.count == 1 && app.rests }
    }

    // MARK: its number

    /// Every month's payments, as Quick sort goes through them: not those left unsorted, in another currency or sorted.
    @Test func theNumberIsQuickSorts() async throws {
        let (_, store) = try await Fixture.setup([
            Fixture.payment("k1", "Fiktiv Kiosk", day: "2025-08-05"),
            Fixture.payment("k2", "Fiktiv Kiosk", day: "2025-10-05"),
            Fixture.payment("l1", "Fiktiv Laden", day: "2025-09-06"),
            Fixture.payment("p1", "Fiktiv Papier", source: .left),
            Fixture.payment("d1", "Fiktiv Diner", currency: "USD"),
            Fixture.payment("g1", "Fiktiv Gemüse", category: "groceries", source: .manual),
        ])
        let notSorted = try #require(store.dashboard).transactions.filter { $0.categoryName == CategoryName.uncategorised }
        try #require(Set(notSorted.map(\.id)) == ["k1", "k2", "l1", "p1", "d1"])
        #expect(store.quickSortNow?.payments == 3 && store.quickSortNow == store.quickSortTally)
        #expect(Set(QuickSortFlow(store: store).groups.flatMap(\.ids)) == ["k1", "k2", "l1"])
    }

    @Test func withOnlyPaymentsLeftUnsortedOrInAnotherCurrencyThereIsNothingToSort() async throws {
        let (_, store) = try await Fixture.setup([
            Fixture.payment("p1", "Fiktiv Papier", source: .left), Fixture.payment("d1", "Fiktiv Diner", currency: "USD"),
        ])
        #expect(store.dashboard?.transactions.count == 2 && store.quickSortNow == nil)
        #expect(!store.offersQuickSort(on: store.route(category: CategoryName.uncategorised, side: .expenses,
                                                       scope: .month("2025-10"))))
    }

    // MARK: its words

    @Test func itsWordsInBothLanguages() {
        let many = QuickSortTally(names: 12, payments: 66), one = QuickSortTally(names: 1, payments: 1)
        #expect(QuickSortWording.monthLine(many) == "66 not sorted" && QuickSortWording.monthLine(one) == "1 not sorted")
        #expect(QuickSortWording.monthLine(many, language: .german) == "66 nicht sortiert")
        #expect(QuickSortWording.monthLine(one, language: .german) == "1 nicht sortiert")
    }

    // MARK: on the screen

    /// A short line, a button all the same: the figures' whole width takes the tap, and VoiceOver says what is counted and
    /// where it leads.
    @Test func itIsAButtonOfTheScreensWidth() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        try await monthScreen(app)
        let line = try #require(line(app))
        #expect(line.accessibilityLabel == "1 payment not sorted" && line.accessibilityHint == "Opens the sorting.")
        let income = try #require(app.control(id: "incomeCard")).accessibilityFrame
        let expenses = try #require(app.control(id: "expensesCard")).accessibilityFrame
        let frame = line.accessibilityFrame
        #expect(frame.height >= 44 && frame.minX <= income.minX && frame.maxX >= expenses.maxX && frame.minY >= income.maxY)
    }

    @Test func itOpensQuickSortAndGoesWithTheLastPayment() async throws {
        let app = try await ShownApp(payments: ShownApp.payments + [("07.09.2025", "Fiktiv Kiosk", "Einkauf", -500)])
        defer { app.close() }
        try await monthScreen(app)
        #expect(line(app)?.accessibilityLabel == "2 payments not sorted", "of every month")
        try await opensQuickSort(app)
        let flow = try #require(app.cover.places.month.quickSort)
        await flow.card?.sort("Groceries")
        #expect(flow.sortedPayments == 1)
        try await app.tap("Done")
        try await monthScreen(app)
        #expect(line(app)?.accessibilityLabel == "1 payment not sorted")

        try await opensQuickSort(app)
        let last = try #require(app.cover.places.month.quickSort)
        #expect(last !== flow && last.groups.count == 1)
        await last.card?.sort("Groceries")
        #expect(last.isFinished)
        try await app.tap("Done")
        try await monthScreen(app)
        #expect(line(app) == nil && app.cover.places.month.quickSort == nil)
    }

    /// Before a category is chosen the notice for that stands there, as Quick sort would have no categories to offer.
    @Test func itWaitsForACategory() async throws {
        let app = try await ShownApp(chosen: [])
        defer { app.close() }
        try await monthScreen(app)
        #expect(app.store.quickSortTally.payments == 4)
        #expect(app.control(id: "chooseCategories") != nil && line(app) == nil)
        try await app.phone.choose("groceries")
        await app.store.reloadAfterTransactionChange()
        try await app.wait("the notice to go") { app.rests && app.control(id: "chooseCategories") == nil }
        #expect(line(app) != nil)
    }

    /// Not while an import runs, nor beside its result and its own offer to sort; once that is answered.
    @Test func itWaitsForAnImportAndItsOffer() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let imports = app.models.imports
        try await monthScreen(app)
        #expect(line(app) != nil)

        let storing = TestSuspension()
        app.phone.beforeStore = { try await storing.sleep() }
        imports.debugImport([PhoneTest.vrBank([("20.10.2025", "Fiktiv Kiosk", "Einkauf", -500)], name: "next.csv")])
        let importing = Task { await imports.importAndWait() }
        await storing.entered()
        #expect(imports.isBusy && !imports.offersQuickSort && app.store.quickSortNow == nil)
        try await app.wait("the line to go while an import runs") { app.rests && line(app) == nil }
        app.phone.beforeStore = nil
        storing.release()
        await importing.value

        try #require(!imports.isBusy && imports.offersQuickSort && imports.banner != nil)
        #expect(app.store.quickSortNow?.payments == 2)
        try await monthScreen(app)
        #expect(line(app) == nil, "beside the result")
        imports.close()
        try await app.wait("the offer") { app.rests && app.control("Later") != nil }
        #expect(line(app) == nil, "beside the offer")
        try await app.tap("Later")
        try await app.wait("the line again") { app.rests && line(app) != nil }
        #expect(line(app)?.accessibilityLabel == "2 payments not sorted")
    }

    /// The import result for screenshots (`-sampleImportResult`) leaves the offer waiting as a real import does, so the line
    /// doesn't stand beside it with another number.
    @Test func itIsNotBesideTheSamplesImportResult() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let imports = app.models.imports
        try await monthScreen(app)
        imports.debugShowResult([PhoneImportResult(name: "bank.csv", already: 3)])
        #expect(!imports.offersQuickSort, "nothing added: no offer after a real import either")
        imports.debugShowResult([PhoneImportResult(name: "bank.csv", added: 42, already: 3, sorted: 38, waiting: 4)])
        #expect(imports.offersQuickSort)
        try await app.wait("the result") { app.rests && app.control("42 new") != nil }
        #expect(line(app) == nil && app.store.quickSortNow != nil)
    }

    /// Look around has it, over its own store; the tour, whose steps lead to Quick sort another way, doesn't.
    @Test func lookAroundHasItAndTheTourDoesNot() async throws {
        let app = try await ShownApp(payments: [("01.08.2025", "Fiktiv Werke GmbH", "Gehalt", 200_000)])
        defer { app.close() }
        try await monthScreen(app)
        #expect(line(app) == nil, "everything is sorted")
        try await app.startLookAround()
        let lookAround = try #require(app.tour)
        try await opensQuickSort(app)
        #expect(lookAround.tabs.places.month.quickSort != nil && app.cover.places.month.quickSort == nil)
        lookAround.tabs.places.month.quickSort = nil
        try await app.wait("Quick sort to close") { app.windows.isEmpty && app.rests }
        try await app.endLookAround()

        let parent = FileManager.default.temporaryDirectory
            .appending(path: "tours-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: parent) }
        let tour = TourModel { try await TourWorld.make(in: parent, now: .now, makeEngine: { try PhoneTest.engine() }) }
        await tour.start()
        defer { tour.end() }
        let palette = Palette(theme: .light)
        app.window.rootViewController = UIHostingController(rootView: TourScreen(
            tour: tour, palette: palette, band: AresiumBand(palette: palette, width: 390, hidden: true) { _ in }) { _, _ in
                EmptyView()
            }
            .environment(\.appLook, .aresium))
        try await app.wait("the tour") { app.rests && app.control(id: "expensesCard") != nil && app.control("End tour") != nil }
        #expect(try #require(tour.world).dashboard.quickSortNow != nil)
        #expect(line(app) == nil)
    }

    @Test func itComesAfterTheNotices() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        app.window.rootViewController = UIHostingController(rootView: MonthRootScreen(
            store: app.store, paymentsToCheck: 3, imports: nil, wine: false,
            actions: MonthRootActions(open: { _ in }, chooseCategories: {}, reviewPayments: {}, openImports: {},
                                      openSettings: {}, sortPayments: {}, band: nil))
            .environment(\.appLook, .aresium))
        try await monthScreen(app)
        #expect(app.identifiers("expensesCard", "paymentsToCheck", "unsortedLine", "year-")
                == ["expensesCard", "paymentsToCheck", "unsortedLine", "year-2025"])
    }

    // MARK: Not sorted's list

    /// The card shows also when every name has only one payment.
    @Test func theListsCardShowsForASinglePayment() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        try await monthScreen(app)
        #expect(app.store.quickSortTally == QuickSortTally(names: 1, payments: 1))
        app.cover.places.month.open(app.store.route(category: CategoryName.uncategorised, side: .expenses,
                                                    scope: .month("2025-10")))
        try await app.wait("Not sorted's list") { app.rests && !app.identifiers("day-").isEmpty }
        let card = try #require(app.control(id: "quickSortListCard"))
        #expect(card.accessibilityLabel?.contains("1 name, 1 payment, all months") == true)
        #expect(card.accessibilityActivate())
        try await app.wait("Quick sort") { app.windows.count == 1 && app.rests }
        #expect(app.cover.places.month.quickSort?.groups.count == 1)
    }
}
