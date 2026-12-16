import Foundation
import SwiftUI
import Testing
@testable import Aresium

/// Look around with sample data: the tabs over the tour's made-up store, with a tab, stacks and windows of its own and
/// no steps. However it ends (its "Done", a link from outside, the data deleted) and wherever it is then, the person's
/// store, settings, tabs and widget numbers are as they were, and its folder is gone.
@MainActor
@Suite(.serialized)
struct LookAroundTests {
    private static let now = Calendar.current.date(from: DateComponents(year: 2025, month: 10, day: 27, hour: 12))!

    /// A folder of the test's own in the worktree's build folder; Look around makes its own folder inside.
    private static func parent() -> URL {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "build/test-tours/\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func folders(in parent: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix(TourWorld.folderPrefix) }
    }

    /// The person's settings and choices Look around must never write, as the app's own defaults hold them: the tour's
    /// list, the light on the silver card and Wine's flags.
    private static let personsKeys = [PaymentSums.key, DashboardLayout.key, GraphMotionSetting.key, SplitBarSetting.key,
                                      PhoneBackend.ownNamesKey, AresiumMessages.preferencesKey, AresiumMessages.historyKey,
                                      AresiumMessages.progressKey, SilverLightSetting.key, ThemeState.preferenceKey,
                                      ThemeState.sampleKey]

    private static func personsDefaults() -> [String: Data] {
        var values: [String: Data] = [:]
        for key in personsKeys {
            if let value = UserDefaults.standard.object(forKey: key) {
                values[key] = (try? NSKeyedArchiver.archivedData(withRootObject: value, requiringSecureCoding: false))
                    ?? Data()
            }
        }
        return values
    }

    /// No page, day, payment or window in any of the tabs.
    private static func empty(_ tabs: DashboardCover) -> Bool {
        DashboardTab.allCases.allSatisfy { tab in
            let place = tabs.places[tab]
            return place.path.isEmpty && place.day == nil && place.payment == nil && place.selection == nil
                && place.quickSort == nil && place.typedBalance == nil && !place.choosesCategories
        } && !tabs.showsSettings
    }

    private static func lookAround(in parent: URL, whileMade: (() -> Void)? = nil) -> TourModel {
        TourModel.lookAround {
            whileMade?()
            return try await TourWorld.make(in: parent, now: now, makeEngine: { try PhoneTest.engine() })
        }
    }

    // MARK: the model

    /// No steps and no cards: nothing it is shown or does moves it on or ends it, only its "Done" (`end`).
    @Test func lookAroundHasNoStepsAndOnlyItsDoneEndsIt() async throws {
        let tour = Self.lookAround(in: Self.parent())
        defer { tour.end() }
        #expect(!tour.guided && tour.steps.isEmpty && tour.layout == .standard)
        await tour.start()
        #expect(tour.phase == .running && tour.target == nil && !tour.holdsTheScreen)
        let world = try #require(tour.world)
        // What answers the tour's steps.
        tour.openSettings()
        for row in [TourTarget.dataRows, .messagesRow, .lockRow, .dashboardRows, .contactRow] { tour.settingsRowTapped(row) }
        tour.closeSettings()
        tour.importTapped()
        world.dashboard.sums.setEverywhere(true)
        tour.paymentRecategorised()
        tour.paymentRenamed()
        tour.monthPicked()
        #expect(tour.phase == .running && tour.step == .welcome, "still running, at no step")
        #expect(tour.tabs.tab == .month && Self.empty(tour.tabs), "its own tabs, as they open")
    }

    enum Point: CaseIterable { case whileMade, untouched, pagesInEveryTab, windowsOpen, changed }

    /// Ending at any point: the person's store and settings are as they were, its own folder and tabs are emptied.
    @Test(arguments: Point.allCases)
    func endingAtAnyPointLeavesThePersonsStoreAndDeletesItsFolder(point: Point) async throws {
        let personal = PhoneTest.storage()
        let person = try await PhoneTest.backend(storage: personal, chosen: ["groceries", "eating-out"])
        _ = try await person.importFiles([PhoneTest.vrBank([("01.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -2000),
                                                           ("02.10.2025", "Fiktiv Laden", "Einkauf", -500)])])
        let before = try await person.ledger.export(on: Self.now)
        let defaults = Self.personsDefaults()
        let parent = Self.parent()

        var tour: TourModel?
        let model = Self.lookAround(in: parent, whileMade: point == .whileMade ? { tour?.end() } : nil)
        tour = model
        await model.start()
        if point != .whileMade {
            let world = try #require(model.world)
            #expect(Self.folders(in: parent).count == 1)
            let month = try #require(world.dashboard.currentMonth?.key)
            switch point {
            case .pagesInEveryTab, .windowsOpen:
                model.tabs.places.month.open(.allPayments(month: month))
                model.tabs.places.history.open(DashboardRoute(monthPage: month, side: .expenses))
                model.tabs.places.search.open(.search)
                model.tabs.tab = .history
                if point == .windowsOpen {
                    model.tabs.places.history.day = DayRoute(date: "\(month)-01", side: .expenses)
                    model.openSettings()
                    model.setCategoriesShown(true)
                    model.showsGuide = true
                }
            case .changed:
                // A payment moved and its shop learned, a category of its own, names added up, a month chosen.
                let payment = try #require(try await world.phone.ledger.payments().first)
                let other = try #require(try await person.categories().name(of: "eating-out"))
                _ = try await world.phone.switchCategory(id: payment.id, to: other)
                try await world.phone.addCustom(named: "Look-around category", side: .spend)
                world.dashboard.sums.setEverywhere(true)
                world.dashboard.sums.toggleCategory("id:groceries", names: ["merchant:fiktiv"])
                world.dashboard.showCurrent(month: month)
            case .whileMade, .untouched:
                break
            }
        }

        model.end()
        #expect(model.phase == .ended && model.world == nil)
        #expect(Self.folders(in: parent).isEmpty, "its folder is gone")
        #expect(model.tabs.tab == .month && Self.empty(model.tabs) && model.tabs.link == nil)
        #expect(!model.showsSettings && !model.showsCategories && !model.showsGuide)
        #expect(try await person.ledger.export(on: Self.now) == before, "the person's store is untouched")
        #expect(try await PhoneTest.backend(storage: personal).ledger.export(on: Self.now) == before, "also on disk")
        #expect(Self.personsDefaults() == defaults, "the person's settings are untouched")
    }

    // MARK: in the app

    /// What the person's app shows and keeps, to compare before and after Look around.
    private struct Persons: Equatable {
        let tab: DashboardTab
        let paths: [[DashboardRoute]]
        let sides: [DashboardSide]
        let month: String?
        let defaults: [String: Data]
        let widget: WidgetSnapshot?
        let sums: SumChoices

        @MainActor init(_ app: ShownApp, tabs: [DashboardTab] = DashboardTab.allCases) {
            tab = app.cover.tab
            paths = tabs.map { app.cover.places[$0].path }
            sides = tabs.map { app.cover.places[$0].side }
            month = app.store.currentMonth?.key
            defaults = LookAroundTests.personsDefaults()
            widget = app.store.widgetPublisher.store.load()
            sums = app.store.sums.choices
        }
    }

    /// A page in each of the person's tabs, History shown, on a month other than the one the app opens on.
    private func personsPages(in app: ShownApp) async throws {
        app.store.showCurrent(month: "2025-09")
        app.cover.places.month.path = [DashboardRoute(category: "Groceries", side: .expenses, month: "2025-09",
                                                      categoryID: "groceries")]
        app.cover.places.history.path = [DashboardRoute(monthPage: "2025-09", side: .income)]
        app.cover.places.search.path = [.search]
        app.cover.tab = .history
        try await app.wait("the person's page") { app.rests && app.control("Expenses and income") != nil }
    }

    private static func tempFolders() -> Set<String> {
        Set(folders(in: FileManager.default.temporaryDirectory).map(\.lastPathComponent))
    }

    /// "Done" after a look at a page, the import button and its Settings: the person's app is as it was, on the tab and
    /// pages it showed, and Look around's folder is gone.
    @Test func doneLeavesThePersonsAppAsItWas() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        try await personsPages(in: app)
        let before = Persons(app)
        let ledger = try await app.phone.ledger.export(on: Self.now)
        let folders = Self.tempFolders()

        try await app.startLookAround()
        #expect(Self.tempFolders().subtracting(folders).count == 1, "a folder of its own")
        #expect(app.cover.tab == .history, "the person's tab stays chosen under it")
        try await app.tapAllPayments()                                                  // a page of its own
        try await app.wait("its page") { app.rests && !app.identifiers("pageTitle").isEmpty }
        #expect(app.cover.places.month.path == before.paths[0], "not on the person's stack")
        try await app.tap("Back")
        try await app.wait("its Month screen") { app.lookAroundShows }
        try await app.tap("Import bank files")                                          // no import here
        try await app.wait("what it says") { app.control("Not available with sample data") != nil }
        #expect(app.models.imports.banner == nil, "nothing on the person's import")
        try await app.tap("Settings")
        try await app.wait("its Settings") {
            app.windows.count == 1 && app.rests && app.control("Settings shows only these rows") != nil
        }
        #expect(!app.cover.showsSettings, "not the person's Settings")
        try await app.tap("Done")
        try await app.wait("its Settings closed") { app.lookAroundShows }

        try await app.endLookAround()
        try await app.wait("the person's app") { app.rests && app.control("Expenses and income") != nil }
        try await Task.sleep(for: .milliseconds(300))
        #expect(Persons(app) == before)
        #expect(!app.cover.showsSettings && app.cover.link == nil && app.windows.isEmpty)
        #expect(try await app.phone.ledger.export(on: Self.now) == ledger, "the person's store is untouched")
        #expect(Self.tempFolders().isSubset(of: folders), "its folder is gone")
    }

    enum Open: CaseIterable { case page, payment, settings }

    /// A link from outside while Look around shows a page, a payment or its Settings ends it and is followed in the
    /// person's app; the person's other tabs are as they were and Look around's folder is gone.
    @Test(arguments: Open.allCases)
    func aLinkEndsLookAroundWhereverItIs(open: Open) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        try await personsPages(in: app)
        let before = Persons(app, tabs: [.history, .search])
        let ledger = try await app.phone.ledger.export(on: Self.now)
        let folders = Self.tempFolders()

        try await app.startLookAround()
        switch open {
        case .page, .payment:
            try await app.tapAllPayments()
            try await app.wait("its page") { app.rests && !app.identifiers("payment-").isEmpty }
            if open == .payment {
                let row = try #require(app.identifiers("payment-").first)
                _ = app.control(id: row)?.accessibilityActivate()
                try await app.wait("its payment") { app.windows.count == 1 && app.rests }
            }
        case .settings:
            try await app.tap("Settings")
            try await app.wait("its Settings") { app.windows.count == 1 && app.rests }
        }

        let link = AresiumURL.review("2025-08")
        try await app.openLink(link)
        try await app.wait("the link followed") { app.cover.link == nil && app.rests && app.windows.isEmpty }
        #expect(app.identifiers("endLookAround").isEmpty, "Look around has ended")
        #expect(app.cover.tab == .month && app.cover.places.month.path.isEmpty && app.store.currentMonth?.key == "2025-08")
        let after = Persons(app, tabs: [.history, .search])
        #expect(after.paths == before.paths && after.sides == before.sides, "the person's other tabs")
        #expect(after.defaults == before.defaults && after.sums == before.sums)
        #expect(try await app.phone.ledger.export(on: Self.now) == ledger, "the person's store is untouched")
        #expect(Self.tempFolders().isSubset(of: folders), "its folder is gone")
    }

    /// The person's data deleted while Look around runs (Settings' Delete all data, from another window): it ends with
    /// the person's store, and leaves no folder.
    @Test func deletingThePersonsDataEndsLookAround() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let folders = Self.tempFolders()
        try await app.startLookAround()
        try await app.models.holder.deleteLocalData()
        try await app.wait("First run", seconds: 15) {
            app.rests && app.identifiers("endLookAround").isEmpty && !app.identifiers("lookAround").isEmpty
        }
        #expect(Self.tempFolders().isSubset(of: folders), "its folder is gone")
    }
}
