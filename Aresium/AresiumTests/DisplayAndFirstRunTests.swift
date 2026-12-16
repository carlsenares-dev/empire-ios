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

/// Settings → Display (Add up same names and the light on the silver card, in place of today's Dashboard section and its
/// layout, graph and split bar rows), today's section in today's look; First run with its four actions, and Look around
/// from it; the tour's Settings in both looks.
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
        try await app.wait("Settings") { app.windows.count == 1 && app.rests && app.identified("silverLight") != nil }
        #expect(app.identified("sumEverywhere") != nil, "Add up same names, moved here")
        #expect(app.control("DISPLAY") != nil)
        for gone in ["layout", "graphMoves", "splitBar"] { #expect(app.identified(gone) == nil, "\(gone)") }
        #expect(app.control("DASHBOARD") == nil)
        let light = try #require(app.identified("silverLight")?.accessibilityLabel)
        #expect(light.contains("Light on the silver card") && light.contains("Still"), "still by default: \(light)")
    }

    @Test func todaysLookKeepsTheDashboardSection() async throws {
        let app = try await LookedApp(payments: true, todaysLook: true)
        defer { app.close() }
        app.cover.showsSettings = true
        try await app.wait("Settings") { app.windows.count == 1 && app.rests && app.identified("layout") != nil }
        #expect(app.identified("sumEverywhere") != nil && app.identified("splitBar") != nil)
        #expect(app.control("DASHBOARD") != nil)
        #expect(app.identified("silverLight") == nil && app.control("DISPLAY") == nil)
    }

    /// The light's page: a checkmark on the chosen row, each choice stored as it is tapped, the row in Display saying it.
    @Test func theLightsPageStoresEachChoice() async throws {
        let app = try await LookedApp(arguments: ["-redesignLook"], payments: true)
        defer { app.close() }
        #expect(app.defaults.string(forKey: SilverLightSetting.key) == nil)
        app.cover.showsSettings = true
        try await app.tap(id: "silverLight")
        try await app.wait("the light's page") { app.rests && app.identified("silverLight-moves") != nil }
        #expect(app.identified("silverLight-still")?.accessibilityTraits.contains(.selected) == true)
        #expect(app.identified("silverLight-moves")?.accessibilityTraits.contains(.selected) == false)

        try await app.tap(id: "silverLight-moves")
        try await app.wait("moves stored") { app.defaults.string(forKey: SilverLightSetting.key) == "moves" }
        try await app.wait("moves chosen") {
            app.identified("silverLight-moves")?.accessibilityTraits.contains(.selected) == true
        }
        #expect(app.identified("silverLight-still")?.accessibilityTraits.contains(.selected) == false)

        try await app.tap(id: "silverLight-still")
        try await app.wait("still stored") { app.defaults.string(forKey: SilverLightSetting.key) == "still" }
        try await app.tap(id: "silverLight-moves")
        try await app.wait("moves again") { app.defaults.string(forKey: SilverLightSetting.key) == "moves" }
        // Back on Settings, the row says the choice.
        func stack(_ controller: UIViewController) -> UINavigationController? {
            controller as? UINavigationController ?? controller.children.lazy.compactMap(stack).first
        }
        _ = app.windows.last.flatMap(stack)?.popViewController(animated: true)
        try await app.wait("Display's row") {
            app.rests && app.identified("silverLight")?.accessibilityLabel?.hasSuffix("Moves") == true
        }
    }

    // MARK: First run

    @Test(arguments: [
        [], ["-sampleData"], ["-redesignLook"], ["-lookSampler"],
        ["-redesignLook", "-sampleData"], ["-lookSampler", "-sampleData"],
    ])
    func firstRunShowsInTheNewLookWithoutData(arguments: [String]) async throws {
        let app = try await LookedApp(arguments: arguments, payments: false)
        defer { app.close() }
        try await app.wait("First run") { app.rests && app.identified("lookAround") != nil }
        #expect(app.identified("firstRunImport") != nil && app.identified("firstRunGuide") != nil)
        #expect(app.identified("firstRunRestore") != nil)
        #expect(app.control("Start tour") == nil, "today's first screen is not shown")

        // VoiceOver: the title first, then Import, then the rest.
        let labels = app.elements.compactMap(\.accessibilityLabel)
        let title = try #require(labels.firstIndex { $0.contains("Start with your bank's file") })
        let importing = try #require(labels.firstIndex(of: "Import"))
        let others = ["How do I get my file?", "Look around with sample data", "Restore from an export", "Settings"]
            .compactMap { labels.firstIndex(of: $0) }
        #expect(others.count == 4)
        #expect(title < importing && others.allSatisfy { importing < $0 }, "\(labels)")
    }

    @Test func todaysLookKeepsTodaysFirstScreen() async throws {
        let app = try await LookedApp(payments: false, todaysLook: true)
        defer { app.close() }
        try await app.wait("the first screen") { app.rests && app.control("Start tour") != nil }
        #expect(app.identified("lookAround") == nil)
    }

    /// Import opens the import's choices, each doing what the import button's does (Choose file: the file picker).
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

    /// Look around shows the tabs on the tour's made-up store, without the tour's cards; the person's store and light get
    /// nothing, and its "Done" brings First run back.
    @Test func lookAroundShowsTheTabsOnTheToursMadeUpStore() async throws {
        let app = try await LookedApp(payments: false)
        defer { app.close() }
        app.defaults.set(SilverLightSetting.moves.rawValue, forKey: SilverLightSetting.key)
        try await app.tap(id: "lookAround")
        // The Month screen on the made-up store once it is filled (while it is made, or could not be, only "Done").
        try await app.wait("Look around's Month screen", seconds: 30) {
            app.rests && app.identified("monthMenu") != nil && app.identified("endLookAround") != nil
        }
        #expect(app.identified("lookAround") == nil)
        #expect(app.control("Next") == nil && app.control("End tour") == nil, "no tour cards")
        #expect(app.control("Turn Wine on") == nil, "the band changes nothing here")
        try await app.tap(id: "endLookAround")
        try await app.wait("First run again", seconds: 15) { app.rests && app.identified("lookAround") != nil }
        try await app.phone.refresh()
        #expect(app.phone.summary.payments == 0, "the made-up data never reaches the person's store")
        #expect(app.defaults.string(forKey: SilverLightSetting.key) == "moves", "nor the light's setting")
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
        let tour = TourModel(layout: .numbers, graphMoves: false) {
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

    /// The tour's Settings has the section the person's Settings has in that look: Display in the new one (the light as
    /// the person chose it), Dashboard in today's (nil). Its rows only point: tapping Display writes no light.
    @Test(arguments: [
        nil, [], ["-sampleData"], ["-redesignLook"], ["-lookSampler"],
        ["-redesignLook", "-sampleData"], ["-lookSampler", "-sampleData"],
    ] as [[String]?])
    func theToursSettingsFollowsTheLook(arguments: [String]?) async throws {
        let redesign = arguments != nil
        let defaults = PhoneTest.defaults()
        let (tour, screen, close) = try await hostedTour(arguments, defaults: defaults)
        defer { close() }
        #expect(tour.phase == .running)
        tour.openSettings()
        let section = redesign ? "DISPLAY" : "DASHBOARD"
        try await screen.wait("the tour's Settings") {
            screen.windows.count == 1 && screen.rests && screen.control(section) != nil
        }
        let light = screen.control("Light on the silver card")
        if redesign {
            let row = try #require(light)
            #expect(row.accessibilityLabel?.contains("Still") == true, "\(row.accessibilityLabel ?? "")")
            #expect(screen.control("DASHBOARD") == nil)
            _ = row.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(300))
        } else {
            #expect(light == nil && screen.control("DISPLAY") == nil)
        }
        #expect(defaults.object(forKey: SilverLightSetting.key) == nil, "the tour never writes the person's light")
    }

    /// At the step that points at Display, with the person's light on Moves: the row shows Moves, a tap on it only moves
    /// the tour on (to Contact & support), and the person's light stays Moves.
    @Test func theToursDisplayRowsOnlyPoint() async throws {
        let defaults = PhoneTest.defaults()
        defaults.set(SilverLightSetting.moves.rawValue, forKey: SilverLightSetting.key)
        let (tour, screen, close) = try await hostedTour([], defaults: defaults, at: .dashboardSettings)
        defer { close() }
        #expect(tour.phase == .running && tour.step == .dashboardSettings)
        tour.openSettings()
        try await screen.wait("the tour's Settings") {
            screen.windows.count == 1 && screen.rests && screen.control("Light on the silver card") != nil
        }
        let row = try #require(screen.control("Light on the silver card"))
        #expect(row.accessibilityLabel?.contains("Moves") == true, "\(row.accessibilityLabel ?? "")")
        _ = row.accessibilityActivate()
        try await screen.wait("the next step") { tour.step == .contact }
        try await Task.sleep(for: .milliseconds(300))
        #expect(defaults.string(forKey: SilverLightSetting.key) == "moves", "the person's light as it was")
    }
}
