import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// A screen in a window of its own on the app's scene, found and used as with VoiceOver: by what a control is called
/// or its identifier.
@MainActor
private class HostedScreen {
    let window: UIWindow

    init(_ root: some View) throws {
        LookedAutomation.turnOn
        window = UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first))
        window.rootViewController = UIHostingController(rootView: root)
        window.layer.speed = 4                                                          // the motions, for a quick test
        window.makeKeyAndVisible()
    }

    func close() {
        window.rootViewController?.dismiss(animated: false)
        window.isHidden = true
        window.rootViewController = nil
    }

    /// The app's own windows over its screen, the lowest first.
    var windows: [UIViewController] {
        Array(sequence(first: window.rootViewController, next: { $0?.presentedViewController }).compactMap(\.self).dropFirst())
    }

    var rests: Bool {
        func rests(_ controller: UIViewController) -> Bool {
            !controller.isBeingPresented && !controller.isBeingDismissed && controller.transitionCoordinator == nil
                && controller.children.allSatisfy(rests)
        }
        return ([window.rootViewController].compactMap(\.self) + windows).allSatisfy(rests)
    }

    /// Every control on the window on top, in the order VoiceOver reads them.
    var elements: [NSObject] {
        var parts: [NSObject] = []
        func collect(_ node: NSObject) {
            if node.isAccessibilityElement { parts.append(node) }
            ((node.accessibilityElements as? [NSObject]) ?? (node as? UIView)?.subviews ?? []).forEach(collect)
        }
        if let top = (windows.last ?? window.rootViewController)?.view { collect(top) }
        return parts
    }

    func control(_ name: String) -> NSObject? {
        elements.first { $0.accessibilityLabel == name } ?? elements.first { $0.accessibilityLabel?.contains(name) == true }
    }

    /// The control with that identifier (SwiftUI's elements answer it without declaring the protocol).
    func identified(_ id: String) -> NSObject? {
        let identifier = NSSelectorFromString("accessibilityIdentifier")
        return elements.first { element in
            element.responds(to: identifier) && element.value(forKey: "accessibilityIdentifier") as? String == id
        }
    }

    func tap(_ name: String) async throws {
        try await wait(name) { self.rests && self.control(name) != nil }
        _ = control(name)?.accessibilityActivate()
    }

    func tap(id: String) async throws {
        try await wait(id) { self.rests && self.identified(id) != nil }
        _ = identified(id)?.accessibilityActivate()
    }

    /// The menu of the control with that identifier, opened as a touch opens it: the titles of its actions, and
    /// a way to choose one.
    func openMenu(id: String) async throws -> (titles: [String], choose: (String) -> Void) {
        func interactions(_ view: UIView) -> [UIContextMenuInteraction] {
            view.interactions.compactMap { $0 as? UIContextMenuInteraction } + view.subviews.flatMap(interactions)
        }
        let show = NSSelectorFromString("_presentMenuAtLocation:")
        // The control and its menu's interaction, found again until both are in place where the screen settled.
        var frame = CGRect.zero
        var found: UIContextMenuInteraction?
        try await wait("the menu \(id)") {
            guard self.rests, let control = self.identified(id) else { return false }
            frame = self.window.convert(control.accessibilityFrame, from: nil)
            found = interactions(self.window).first { interaction in
                guard let view = interaction.view, interaction.responds(to: show) else { return false }
                return view.convert(view.bounds, to: self.window).intersects(frame)
            }
            return found != nil
        }
        let menu = try #require(found)
        typealias Show = @convention(c) (AnyObject, Selector, CGPoint) -> Void
        unsafeBitCast(menu.method(for: show), to: Show.self)(menu, show, CGPoint(x: frame.midX, y: frame.midY))
        func shown(_ view: UIView) -> [UIMenu] {
            (view.responds(to: NSSelectorFromString("displayedMenu"))
                ? [view.value(forKey: "displayedMenu") as? UIMenu].compactMap(\.self) : []) + view.subviews.flatMap(shown)
        }
        func actions(_ menu: UIMenu) -> [UIAction] {
            menu.children.flatMap { ($0 as? UIMenu).map(actions) ?? [$0 as? UIAction].compactMap(\.self) }
        }
        var listed: [UIAction] = []
        try await wait("the menu's actions") {
            listed = self.rests ? shown(self.window).flatMap(actions) : []
            return !listed.isEmpty
        }
        let all = listed
        return (all.map(\.title), { title in
            all.first { $0.title == title }?.performWithSender(nil, target: nil)
            menu.dismissMenu()
        })
    }

    func wait(_ what: String, seconds: Int = 10, _ condition: () -> Bool) async throws {
        let start = ContinuousClock.now
        while !condition() {
            guard ContinuousClock.now - start < .seconds(seconds) else { throw ShownApp.TookTooLong(what: what) }
            try await Task.sleep(for: .milliseconds(4))
        }
    }
}

/// The app's whole screen (`ContentView`) in the look it launches in or, for the tests of today's screens until they are
/// removed, today's (`todaysLook`), on a store of its own (empty, or with made-up payments, or keeping only a bank's file
/// layout) and defaults of its own.
@MainActor
private final class LookedApp: HostedScreen {
    let phone: PhoneBackend
    let models: ContentView.StoreModels
    let cover: DashboardCover
    let defaults: UserDefaults
    let taps = MessageTapRouter()
    private let storage: PhoneStorage
    var store: DashboardStore { models.holder.dashboard }

    init(arguments: [String] = [], payments: Bool, layout: Bool = false, todaysLook: Bool = false) async throws {
        let storage = PhoneTest.storage(), defaults = PhoneTest.defaults()
        self.storage = storage
        self.defaults = defaults
        phone = try await PhoneTest.backend(storage: storage, chosen: ["groceries", "salary"])
        if payments { _ = try await phone.importFiles([PhoneTest.vrBank(ShownApp.payments)]) }
        if layout {
            try await phone.saveLayout(CsvLayout(separator: ";", header: ["Day", "Value day", "Name", "Purpose", "Amount",
                                                                          "Currency"],
                                                 dateFormat: "YYYY-MM-DD", numberFormat: "de",
                                                 columns: .init(date: 0, valueDate: 1, amount: 4, counterparty: [2],
                                                                text: [3], currency: 5)))
        }
        let models = ContentView.StoreModels(dashboard: DashboardStore(widgetPublisher: .temporary(),
                                                                       clock: { ReceiptDay.date("2025-10-27") ?? .now }),
                                             outbox: .sample())
        let cover = DashboardCover(layout: LayoutChoice(.numbers))
        self.models = models
        self.cover = cover
        let lock = AppLock(storage: MemoryLockStorage(nil), marker: nil,
                           authenticator: SampleAuthenticator(available: false, answer: .success), widget: nil,
                           rounds: 1_000, now: { .now })
        try super.init(ContentView(lockWindow: LockWindow(lock: lock), arguments: arguments,
                                   testing: (models, cover, taps), defaults: defaults)
            .environment(\.appLook, todaysLook ? EmpireAppIdentity.aresium.look
                                               : AresiumLaunchLook.identity(arguments: arguments).look)
            .environment(\.showsRedesign, !todaysLook && AresiumLaunchLook.showsRedesign(arguments: arguments))
            .defaultAppStorage(defaults))
        await models.holder.showFixed(phone, storage: storage)
        try await wait("the store") { self.store.dashboard != nil && self.rests }
    }
}

/// SwiftUI makes its controls known only while something reads them, as VoiceOver or a UI test does.
private enum LookedAutomation {
    static let turnOn: Void = {
        typealias Switch = @convention(c) (Int32) -> Void
        guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW),
              let symbol = dlsym(library, "_AXSSetAutomationEnabled") else { return }
        unsafeBitCast(symbol, to: Switch.self)(1)
    }()
}

/// Settings → Display (the accent, what it colours, the chrome's level, the category icons and Add up same names, in
/// place of today's Dashboard section and its layout, graph and split bar rows), today's section in today's look; First
/// run with its four actions, and Look around from it; the tour's Settings in both looks.
@MainActor
@Suite(.serialized)
struct DisplayAndFirstRunTests {
    // MARK: Settings → Display

    /// Without any launch argument, as a release build starts, and with the argument that chose the new look before.
    @Test(arguments: [[], ["-redesignLook"]])
    func theNewLookShowsDisplayInPlaceOfDashboard(arguments: [String]) async throws {
        let app = try await LookedApp(arguments: arguments, payments: true)
        defer { app.close() }
        app.cover.showsSettings = true
        try await app.wait("Settings") { app.windows.count == 1 && app.rests && app.identified("settingsLook") != nil }
        #expect(app.identified("settingsLists") != nil && app.identified("accent-silver") == nil)
        try await app.tap(id: "settingsLook")
        try await app.wait("Look") { app.rests && app.identified("accent-silver") != nil }
        #expect(app.identified("sumEverywhere") == nil, "Add up same names is on Lists")
        #expect(app.control("Colours") != nil && app.control("Style") == nil, "the new look's Settings headings are not in capitals")
        for gone in ["layout", "graphMoves", "splitBar", "silverLight"] { #expect(app.identified(gone) == nil, "\(gone)") }
        #expect(app.control("DASHBOARD") == nil && app.control("Dashboard") == nil)
        // Six swatches, Silver chosen; each choice's row says its default.
        for finish in ChromeFinish.allCases {
            let swatch = try #require(app.identified("accent-\(finish.rawValue)"), "\(finish)")
            #expect(swatch.accessibilityTraits.contains(.selected) == (finish == .silver), "\(finish)")
        }
        #expect(app.identified("accent-gold")?.accessibilityLabel == "Gold")
        #expect(app.identified("accentScope") == nil, "Accent on shows only with a colour")
        for (id, words) in [("chromeLevel", ["Chrome", "Number and graph only"]),
                            ("categoryIconStyle", ["Category icons", "Steel"])] {
            let label = try #require(app.identified(id)?.accessibilityLabel, "\(id)")
            #expect(words.allSatisfy(label.contains), "\(label)")
        }
        func stack(_ controller: UIViewController) -> UINavigationController? {
            controller as? UINavigationController ?? controller.children.lazy.compactMap(stack).first
        }
        _ = app.windows.last.flatMap(stack)?.popViewController(animated: true)
        try await app.wait("Settings again") { app.rests && app.identified("settingsLists") != nil }
        try await app.tap(id: "settingsLists")
        try await app.wait("Lists") { app.rests && app.identified("sumEverywhere") != nil }
        #expect(app.identified("ownNames") != nil && app.identified("subtractPaybacks") != nil)
    }

    @Test func theDisplayChoicesStoreEachChoice() async throws {
        let app = try await LookedApp(arguments: ["-redesignLook"], payments: true)
        defer { app.close() }
        for key in [ChromeChoice.finishKey, ChromeChoice.scopeKey, ChromeChoice.levelKey, ChromeChoice.iconsKey] {
            #expect(app.defaults.object(forKey: key) == nil, "\(key)")
        }
        app.cover.showsSettings = true
        try await app.tap(id: "settingsLook")
        try await app.tap(id: "accent-gold")
        try await app.wait("gold stored") { app.defaults.string(forKey: ChromeChoice.finishKey) == "gold" }
        try await app.wait("gold marked") {
            app.identified("accent-gold")?.accessibilityTraits.contains(.selected) == true
                && app.identified("accent-silver")?.accessibilityTraits.contains(.selected) == false
        }
        func stack(_ controller: UIViewController) -> UINavigationController? {
            controller as? UINavigationController ?? controller.children.lazy.compactMap(stack).first
        }
        for (row, first, other, stored, name) in [
            ("accentScope", "numberAndName", "everything", ChromeChoice.scopeKey, "Everything"),
            ("chromeLevel", "numberAndGraph", "strong", ChromeChoice.levelKey, "Everywhere"),
            ("categoryIconStyle", "steel", "colour", ChromeChoice.iconsKey, "Colour"),
        ] {
            try await app.tap(id: row)
            try await app.wait("\(row)'s page") { app.rests && app.identified("\(row)-\(other)") != nil }
            #expect(app.identified("\(row)-\(first)")?.accessibilityTraits.contains(.selected) == true, "the default")
            #expect(app.identified("\(row)-\(other)")?.accessibilityTraits.contains(.selected) == false)
            try await app.tap(id: "\(row)-\(other)")
            try await app.wait("\(other) stored") { app.defaults.string(forKey: stored) == other }
            try await app.wait("\(other) chosen") {
                app.identified("\(row)-\(other)")?.accessibilityTraits.contains(.selected) == true
            }
            _ = app.windows.last.flatMap(stack)?.popViewController(animated: true)
            try await app.wait("Display's \(row)") {
                app.rests && app.identified(row)?.accessibilityLabel?.hasSuffix(name) == true
            }
        }
    }

    /// Every look choice goes through the window's fade (`changeLook`) and is stored; the one already chosen is stored
    /// without a fade.
    @Test func everyLookChoiceFades() async throws {
        let defaults = PhoneTest.defaults()
        var fades = 0
        func shown(_ view: some View) throws -> HostedScreen {
            try HostedScreen(NavigationStack { view }
                .environment(\.changeLook, ChangeLookAction { write in fades += 1; write() })
                .environment(\.appLook, AresiumLaunchLook.identity(arguments: []).look)
                .defaultAppStorage(defaults))
        }
        func choose(_ choices: [(String, String, Int)], key: String, on screen: HostedScreen) async throws {
            for (control, value, expected) in choices {
                fades = 0
                try await screen.wait(control) {
                    screen.rests && (screen.identified(control) ?? screen.control(control)) != nil
                }
                #expect((screen.identified(control) ?? screen.control(control))?.accessibilityActivate() == true, "\(control) tapped")
                try await screen.wait("\(value) stored") { defaults.string(forKey: key) == value }
                #expect(fades == expected, "\(control)")
                // The screen shows the choice before the next one is made.
                try await screen.wait("\(control) chosen") {
                    (screen.identified(control) ?? screen.control(control))?.accessibilityTraits.contains(.selected) == true
                }
            }
        }
        let look = try shown(ScrollView { DisplaySettingsSection() })
        try await choose([("accent-silver", "silver", 0), ("accent-gold", "gold", 1), ("accent-gold", "gold", 0)],
                         key: ChromeChoice.finishKey, on: look)
        look.close()
        let level = try shown(DisplayChoiceScreen(title: "Chrome", key: ChromeChoice.levelKey, fallback: ChromeChoice.defaultLevel,
                                                  name: \.name, id: "chromeLevel", note: nil))
        try await choose([("chromeLevel-numberAndGraph", "numberAndGraph", 0), ("chromeLevel-strong", "strong", 1),
                          ("chromeLevel-strong", "strong", 0)], key: ChromeChoice.levelKey, on: level)
        level.close()
        let appearance = try shown(AppearanceScreen(app: SettingsApp(name: "Aresium", accent: Palette.appAccent)))
        try await choose([("Dark", "dark", 1), ("Dark", "dark", 0), ("Light", "light", 1)], key: Appearance.key, on: appearance)
        appearance.close()
    }

    /// Aresium's Settings shows Appearance on Look, not under General; Accent on only for a finish other than silver.
    @Test func appearanceIsOnLookNotUnderGeneral() async throws {
        let app = try await LookedApp(arguments: ["-redesignLook"], payments: true)
        defer { app.close() }
        app.cover.showsSettings = true
        try await app.wait("Settings") {
            app.rests && app.identified("settingsLook") != nil && app.control("Language") != nil
        }
        #expect(app.control("Appearance") == nil, "not under General")
        try await app.tap(id: "settingsLook")
        try await app.wait("Look") { app.rests && app.identified("chromeLevel") != nil }
        #expect(app.control("Appearance") != nil)
        #expect(app.identified("accentScope") == nil, "silver colours nothing")
        try await app.tap(id: "accent-gold")
        try await app.wait("Accent on for gold") { app.identified("accentScope") != nil }
    }

    /// Shared Settings keeps Appearance under General unless the app's identity puts it on its own look page, in every
    /// look the app chooses.
    @Test(arguments: [true, false])
    func sharedSettingsPlaceAppearanceByTheIdentity(underGeneral: Bool) async throws {
        let identity: EmpireAppIdentity = underGeneral ? .arestemis : .aresium
        let screen = try HostedScreen(SettingsScreen(app: SettingsApp(name: identity.name), identity: identity) {
            EmptyView()
        })
        defer { screen.close() }
        try await screen.wait("Settings") { screen.rests && screen.control("Language") != nil }
        #expect((screen.control("Appearance") != nil) == underGeneral, "\(identity.name)")
        #expect(identity.styled(.aresium).appearanceInOwnLook == !underGeneral)
    }

    /// A stored chrome level no longer offered ("subtle") reads as the default on Look and on Chrome's page, and stays
    /// stored as it was.
    @Test func anOldChromeLevelReadsAsTheDefaultAndStaysStored() async throws {
        let app = try await LookedApp(arguments: ["-redesignLook"], payments: true)
        defer { app.close() }
        app.defaults.set("subtle", forKey: ChromeChoice.levelKey)
        let fallback = ChromeChoice.defaultLevel
        #expect(ChromeChoice.level(app.defaults.string(forKey: ChromeChoice.levelKey)) == fallback)
        app.cover.showsSettings = true
        try await app.tap(id: "settingsLook")
        try await app.wait("Look's Chrome row") {
            app.rests && app.identified("chromeLevel")?.accessibilityLabel?.hasSuffix(fallback.name) == true
        }
        try await app.tap(id: "chromeLevel")
        try await app.wait("Chrome's page") { app.rests && app.identified("chromeLevel-\(fallback.rawValue)") != nil }
        #expect(app.identified("chromeLevel-\(fallback.rawValue)")?.accessibilityTraits.contains(.selected) == true)
        #expect(app.identified("chromeLevel-subtle") == nil)
        #expect(app.defaults.string(forKey: ChromeChoice.levelKey) == "subtle", "stored as it was")
    }

    // MARK: First run

    @Test(arguments: [
        [], ["-sampleData"], ["-redesignLook"],
        ["-redesignLook", "-sampleData"],
    ])
    func firstRunShowsInTheNewLookWithoutData(arguments: [String]) async throws {
        let app = try await LookedApp(arguments: arguments, payments: false)
        defer { app.close() }
        try await app.wait("First run") { app.rests && app.identified("lookAround") != nil }
        #expect(app.identified("firstRunImport") != nil && app.identified("firstRunGuide") != nil)
        #expect(app.identified("firstRunRestore") != nil)
        #expect(app.control("Start tour") == nil, "today's first screen is not shown")

        // The example appears between the app header and the import actions.
        let labels = app.elements.compactMap(\.accessibilityLabel)
        let title = try #require(labels.firstIndex(of: "Aresium"))
        let example = try #require(labels.firstIndex(of: "Example"))
        let caption = try #require(labels.firstIndex(of: "Sorts your bank's payments. Everything stays on this iPhone."))
        let importing = try #require(labels.firstIndex(of: "Import"))
        let others = ["How do I get my file?", "Look around with sample data", "Restore from an export"]
            .compactMap { labels.firstIndex(of: $0) }
        #expect(others.count == 3)
        #expect(title < example && example < caption && caption < importing && others.allSatisfy { importing < $0 }, "\(labels)")
    }

    @Test func importOpensTheImportChoices() async throws {
        let app = try await LookedApp(arguments: ["-redesignLook"], payments: false)
        defer { app.close() }
        let menu = try await app.openMenu(id: "firstRunImport")
        let scan = ImportChoices(chooseFile: {}, scanReceipt: {}, choosePhoto: {}, addCash: {}).scanReceipt != nil
        #expect(menu.titles == ["Choose file"] + (scan ? ["Scan receipt"] : []) + ["Choose receipt photo", "Add cash"])
        menu.choose("Choose file")
        try await app.wait("the file picker") { app.windows.first is UIDocumentPickerViewController && app.rests }
        let picker = try #require(app.windows.first as? UIDocumentPickerViewController)
        picker.delegate?.documentPickerWasCancelled?(picker)
        picker.dismiss(animated: true)
        try await app.wait("the picker to go") { app.windows.isEmpty && app.rests }
    }

    @Test func restoreOpensTheRestoresPicker() async throws {
        let app = try await LookedApp(arguments: ["-redesignLook"], payments: false)
        defer { app.close() }
        try await app.wait("First run") { app.rests && app.identified("firstRunRestore") != nil }
        #expect(app.identified("firstRunRestore")?.accessibilityTraits.contains(.notEnabled) == false)
        #expect(app.control(Self.restoreOff) == nil)
        try await app.tap(id: "firstRunRestore")
        try await app.wait("the restore's picker") { app.windows.first is UIDocumentPickerViewController && app.rests }
        let picker = try #require(app.windows.first as? UIDocumentPickerViewController)
        picker.delegate?.documentPickerWasCancelled?(picker)
        picker.dismiss(animated: true)
        try await app.wait("the picker to go") { app.windows.isEmpty && app.rests }
        #expect(app.phone.summary.payments == 0)
    }

    /// Where an export cannot be restored (Aresium keeps something already, here only a bank's file layout, so First run
    /// still shows), Restore is off and says why, as Settings has it.
    @Test func restoreIsOffWhereSettingsHasItOff() async throws {
        let app = try await LookedApp(arguments: ["-redesignLook"], payments: false, layout: true)
        defer { app.close() }
        try await app.wait("First run") { app.rests && app.identified("firstRunRestore") != nil }
        #expect(!(app.models.phoneData.canRestore), "Settings has it off too")
        let restore = try #require(app.identified("firstRunRestore"))
        #expect(restore.accessibilityTraits.contains(.notEnabled))
        #expect(app.control(Self.restoreOff) != nil)
        _ = restore.accessibilityActivate()
        try await Task.sleep(for: .milliseconds(400))
        #expect(app.windows.isEmpty, "no picker")
    }

    /// What Settings says where an export cannot be restored.
    private static let restoreOff = "Only while Aresium has no data on this iPhone"

    @Test func howDoIGetMyFileOpensTheGuide() async throws {
        let app = try await LookedApp(arguments: ["-redesignLook"], payments: false)
        defer { app.close() }
        try await app.tap(id: "firstRunGuide")
        try await app.wait("the guide") {
            app.windows.count == 1 && app.rests && app.control("File from your bank") != nil
        }
    }

    /// Look around shows the tabs on the tour's made-up store, without the tour's cards; the person's store and Display
    /// choices get nothing, and its "Done" brings First run back.
    @Test func lookAroundShowsTheTabsOnTheToursMadeUpStore() async throws {
        let app = try await LookedApp(payments: false)
        defer { app.close() }
        app.defaults.set(ChromeFinish.gold.rawValue, forKey: ChromeChoice.finishKey)
        try await app.tap(id: "lookAround")
        // The Month screen on the made-up store once it is filled (while it is made, or could not be, only "Done").
        try await app.wait("Look around's Month screen", seconds: 30) {
            app.rests && app.identified("heroResult") != nil && app.identified("endLookAround") != nil
        }
        #expect(app.identified("lookAround") == nil)
        #expect(app.control("Next") == nil && app.control("End tour") == nil, "no tour cards")
        #expect(app.control("Turn Wine on") == nil, "the band changes nothing here")
        try await app.tap(id: "endLookAround")
        try await app.wait("First run again", seconds: 15) { app.rests && app.identified("lookAround") != nil }
        try await app.phone.refresh()
        #expect(app.phone.summary.payments == 0, "the made-up data never reaches the person's store")
        #expect(app.defaults.string(forKey: ChromeChoice.finishKey) == "gold", "nor the Display choices")
    }

    // MARK: the tour's Settings

    /// A tour on a made-up store in a folder of the test's own, and the tour's screen hosted in the look the arguments
    /// launch (nil: today's), on defaults of the test's own.
    private func hostedTour(_ arguments: [String]?, defaults: UserDefaults,
                            at step: TourStep = .welcome) async throws -> (TourModel, HostedScreen, () -> Void) {
        let parent = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "build/test-tours/\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let now = try #require(Calendar.current.date(from: DateComponents(year: 2025, month: 10, day: 27, hour: 12)))
        let tour = TourModel(layout: .standard, newLook: true, graphMoves: false) {
            try await TourWorld.make(in: parent, now: now, makeEngine: { try PhoneTest.engine() })
        }
        let palette = Palette(theme: .light)
        let screen = try HostedScreen(TourScreen(tour: tour, palette: palette,
                                                 band: AresiumBand(palette: palette, width: 402, hidden: false) { _ in }) {
            _, _ in EmptyView()
        }
        .environment(\.appLook, arguments.map { AresiumLaunchLook.identity(arguments: $0).look }
                                ?? EmpireAppIdentity.aresium.look)
        .environment(\.showsRedesign, arguments.map { AresiumLaunchLook.showsRedesign(arguments: $0) } ?? false)
        .defaultAppStorage(defaults))
        await tour.start(at: step)
        return (tour, screen, {
            tour.end()
            screen.close()
            try? FileManager.default.removeItem(at: parent)
        })
    }

    /// The tour's Settings opens as the person's Settings does in that look: Look and Lists in the new one, Dashboard in
    /// today's (nil). Its rows only point: tapping Look and Lists writes no choice.
    @Test(arguments: [
        [], ["-sampleData"], ["-redesignLook"],
        ["-redesignLook", "-sampleData"],
    ] as [[String]?])
    func theToursSettingsFollowsTheLook(arguments: [String]?) async throws {
        let defaults = PhoneTest.defaults()
        let (tour, screen, close) = try await hostedTour(arguments, defaults: defaults)
        defer { close() }
        #expect(tour.phase == .running)
        tour.openSettings()
        let section = "Lists"
        try await screen.wait("the tour's Settings") {
            screen.windows.count == 1 && screen.rests && screen.control(section) != nil
        }
        do {
            let row = try #require(screen.control("Lists"))
            #expect(row.accessibilityLabel?.contains("Look") == true, "\(row.accessibilityLabel ?? "")")
            #expect(screen.control("DASHBOARD") == nil && screen.control("Display") == nil)
            _ = row.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(300))
        }
        for key in [ChromeChoice.finishKey, ChromeChoice.scopeKey, ChromeChoice.levelKey, ChromeChoice.iconsKey] {
            #expect(defaults.object(forKey: key) == nil, "the tour never writes the person's \(key)")
        }
    }

    /// At the step that points at Look and Lists, with the person's chrome on a level other than the default: a tap on
    /// them only moves the tour on (to Contact & support), and the person's choice stays as it was.
    @Test func theToursLookRowsOnlyPoint() async throws {
        let defaults = PhoneTest.defaults()
        let chosen: ChromeLevel = ChromeChoice.defaultLevel == .strong ? .numberAndGraph : .strong
        defaults.set(chosen.rawValue, forKey: ChromeChoice.levelKey)
        let (tour, screen, close) = try await hostedTour([], defaults: defaults, at: .dashboardSettings)
        defer { close() }
        #expect(tour.phase == .running && tour.step == .dashboardSettings)
        tour.openSettings()
        try await screen.wait("the tour's Settings") {
            screen.windows.count == 1 && screen.rests && screen.control("Lists") != nil
        }
        let row = try #require(screen.control("Lists"))
        _ = row.accessibilityActivate()
        try await screen.wait("the next step") { tour.step == .contact }
        try await Task.sleep(for: .milliseconds(300))
        #expect(defaults.string(forKey: ChromeChoice.levelKey) == chosen.rawValue, "the person's choice as it was")
    }
}
