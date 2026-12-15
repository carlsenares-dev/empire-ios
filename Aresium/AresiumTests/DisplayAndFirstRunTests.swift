import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// The app's whole screen (`ContentView`) in today's look or the new one, on a store of its own (empty, or with made-up
/// payments) and defaults of its own, found and used as with VoiceOver: by what a control is called or its identifier.
@MainActor
private final class LookedApp {
    let phone: PhoneBackend
    let models: ContentView.StoreModels
    let cover: DashboardCover
    let defaults = PhoneTest.defaults()
    let window: UIWindow
    private let storage = PhoneTest.storage()
    var store: DashboardStore { models.holder.dashboard }

    init(look: AppLook, payments: Bool) async throws {
        phone = try await PhoneTest.backend(storage: storage, chosen: ["groceries", "salary"])
        if payments { _ = try await phone.importFiles([PhoneTest.vrBank(ShownApp.payments)]) }
        models = ContentView.StoreModels(dashboard: DashboardStore(widgetPublisher: .temporary(),
                                                                   clock: { ReceiptDay.date("2025-10-27") ?? .now }),
                                         outbox: .sample())
        cover = DashboardCover(layout: LayoutChoice(.numbers))
        let lock = AppLock(storage: MemoryLockStorage(nil), marker: nil,
                           authenticator: SampleAuthenticator(available: false, answer: .success), widget: nil,
                           rounds: 1_000, now: { .now })
        LookedAutomation.turnOn
        window = UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first))
        window.rootViewController = UIHostingController(rootView: ContentView(lockWindow: LockWindow(lock: lock),
                                                                              arguments: [], testing: (models, cover))
            .environment(\.appLook, look)
            .defaultAppStorage(defaults))
        window.layer.speed = 4                                                          // the motions, for a quick test
        window.makeKeyAndVisible()
        await models.holder.showFixed(phone, storage: storage)
        try await wait("the store") { self.store.dashboard != nil && self.rests }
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

/// SwiftUI makes its controls known only while something reads them, as VoiceOver or a UI test does.
private enum LookedAutomation {
    static let turnOn: Void = {
        typealias Switch = @convention(c) (Int32) -> Void
        guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW),
              let symbol = dlsym(library, "_AXSSetAutomationEnabled") else { return }
        unsafeBitCast(symbol, to: Switch.self)(1)
    }()
}

/// Settings → Display in the new look (Add up same names and the light on the silver card, in place of today's
/// Dashboard section and its layout, graph and split bar rows), today's section without it; and First run in the new
/// look with its four actions.
@MainActor
@Suite(.serialized)
struct DisplayAndFirstRunTests {
    // MARK: Settings → Display

    @Test func theNewLookShowsDisplayInPlaceOfDashboard() async throws {
        let app = try await LookedApp(look: .aresium, payments: true)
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
        let app = try await LookedApp(look: .empire, payments: true)
        defer { app.close() }
        app.cover.showsSettings = true
        try await app.wait("Settings") { app.windows.count == 1 && app.rests && app.identified("layout") != nil }
        #expect(app.identified("sumEverywhere") != nil && app.identified("splitBar") != nil)
        #expect(app.control("DASHBOARD") != nil)
        #expect(app.identified("silverLight") == nil && app.control("DISPLAY") == nil)
    }

    /// The light's page: a checkmark on the chosen row, each choice stored as it is tapped, the row in Display saying it.
    @Test func theLightsPageStoresEachChoice() async throws {
        let app = try await LookedApp(look: .aresium, payments: true)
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

    @Test func firstRunShowsInTheNewLookWithoutData() async throws {
        let app = try await LookedApp(look: .aresium, payments: false)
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
        let app = try await LookedApp(look: .empire, payments: false)
        defer { app.close() }
        try await app.wait("the first screen") { app.rests && app.control("Start tour") != nil }
        #expect(app.identified("lookAround") == nil)
    }

    /// Import opens the import's choices, each doing what the import button's does (Choose file: the file picker).
    @Test func importOpensTheImportChoices() async throws {
        let app = try await LookedApp(look: .aresium, payments: false)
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
        let app = try await LookedApp(look: .aresium, payments: false)
        defer { app.close() }
        try await app.tap(id: "firstRunRestore")
        try await app.wait("the restore's picker") { app.windows.first is UIDocumentPickerViewController && app.rests }
        let picker = try #require(app.windows.first as? UIDocumentPickerViewController)
        picker.delegate?.documentPickerWasCancelled?(picker)
        picker.dismiss(animated: true)
        try await app.wait("the picker to go") { app.windows.isEmpty && app.rests }
        #expect(app.phone.summary.payments == 0)
    }

    @Test func howDoIGetMyFileOpensTheGuide() async throws {
        let app = try await LookedApp(look: .aresium, payments: false)
        defer { app.close() }
        try await app.tap(id: "firstRunGuide")
        try await app.wait("the guide") {
            app.windows.count == 1 && app.rests && app.control("File from your bank") != nil
        }
    }

    /// Look around starts the tour on its own made-up store; the person's store gets nothing, and ending it brings First
    /// run back.
    @Test func lookAroundStartsTheToursMadeUpStore() async throws {
        let app = try await LookedApp(look: .aresium, payments: false)
        defer { app.close() }
        try await app.tap(id: "lookAround")
        try await app.wait("the tour", seconds: 30) { app.rests && app.control("End tour") != nil }
        #expect(app.identified("lookAround") == nil)
        try await app.tap("End tour")
        try await app.wait("First run again", seconds: 15) { app.rests && app.identified("lookAround") != nil }
        try await app.phone.refresh()
        #expect(app.phone.summary.payments == 0, "the made-up data never reaches the person's store")
    }
}
