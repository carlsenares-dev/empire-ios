import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// What the app's windows ask, in the alerts as shown: a question stays up until it is answered, also over a window that
/// lies over a payment's page; its button does what it says; one closed without an answer changes nothing and is gone.
@MainActor
@Suite(.serialized)
struct WindowQuestionTests {
    private let nimboRow = "NIMBO Supermarkt"

    /// The page a payment's page is opened from.
    nonisolated enum From: CaseIterable { case category, day }

    private func app(arguments: [String] = []) async throws -> ShownApp {
        try await ShownApp(chosen: ["groceries", "salary", "eating-out"], arguments: arguments)
    }

    private func openPage(from: From, in app: ShownApp) async throws {
        app.cover.place.path = switch from {
        case .category: [DashboardRoute(category: "Groceries", side: .expenses, month: "2025-09", categoryID: "groceries")]
        case .day: [.dayPage("2025-09-05")]
        }
        try await app.tap(nimboRow)
        try await app.wait("the payment's page") { app.windows.count == 1 && app.rests && app.control("Change category") != nil }
    }

    /// The question over `windows` other windows, up and at rest.
    @discardableResult
    private func question(over windows: Int, in app: ShownApp, line: Int = #line) async throws -> UIAlertController {
        try await app.wait("the question, line \(line)") {
            app.windows.count == windows + 1 && app.windows.last is UIAlertController && app.rests
        }
        return try #require(app.windows.last as? UIAlertController)
    }

    /// Nothing on the screen comes or goes for a while.
    private func stays(_ app: ShownApp) async throws -> Bool {
        let windows = app.windows
        let start = ContinuousClock.now
        while ContinuousClock.now - start < .milliseconds(1200) {
            guard app.windows == windows, app.rests else { return false }
            try await Task.sleep(for: .milliseconds(4))
        }
        return true
    }

    /// Closed as iOS closes an alert it takes away: without an answer.
    private func takeAway(_ alert: UIAlertController) { alert.presentingViewController?.dismiss(animated: false) }

    private func pick(_ category: String, in app: ShownApp) async throws {
        let isPicked = { app.control(category)?.accessibilityTraits.contains(.selected) == true }
        try await app.tap(category)
        try await Task.sleep(for: .milliseconds(300))
        try await app.until("\(category) picked", isPicked) {                          // until the payment has loaded, a pick goes
            try await app.tap(category)
            try await Task.sleep(for: .milliseconds(300))
        }
    }

    /// NIMBO's two payments' categories, September's first.
    private func categories(in app: ShownApp) async throws -> [String?] {
        try await app.phone.ledger.payments().filter { $0.counterparty?.contains("NIMBO") == true }
            .sorted { $0.bookingDate < $1.bookingDate }.map(\.category)
    }

    private func extras(in app: ShownApp) async throws -> [[String]] {
        try await app.phone.ledger.payments().filter { $0.counterparty?.contains("NIMBO") == true }
            .sorted { $0.bookingDate < $1.bookingDate }.map(\.extraCategories)
    }

    // MARK: over a window that lies over a payment's page

    @Test(arguments: From.allCases, [true, false])
    func theShopsOtherPaymentsAreAskedAboutUntilAnswered(from: From, all: Bool) async throws {
        let app = try await app()
        defer { app.close() }
        try await openPage(from: from, in: app)
        try await app.tap("Change category")
        try await pick("Eating out", in: app)
        try await app.tap("Save")
        let alert = try await question(over: 2, in: app)
        try #require(try await stays(app), "the question stays")
        let answer = try #require(alert.actions.map(\.title).compactMap(\.self).first { $0.hasPrefix(all ? "All" : "Only") })
        try await app.tap(answer)
        try await app.wait("the window closed") { app.windows.count == 1 && app.rests }
        try await app.wait("the answer carried out") { app.store.dashboard != nil && !app.store.isLoading }
        #expect(try await categories(in: app) == ["eating-out", all ? "eating-out" : "groceries"])
    }

    @Test(arguments: From.allCases)
    func aNewCategorysNameStaysAsItIsTyped(from: From) async throws {
        let app = try await app()
        defer { app.close() }
        try await openPage(from: from, in: app)
        try await app.tap("Change category")
        try await app.tap("New category")
        try await question(over: 2, in: app)
        try #require(try await stays(app), "the question stays")
        try await app.type("Fiktiv Garten")
        try await app.tap("Create")
        try await app.wait("it is made and picked") {
            app.windows.count == 2 && app.rests && app.control("Fiktiv Garten")?.accessibilityTraits.contains(.selected) == true
        }
    }

    @Test(arguments: From.allCases)
    func theReceiptWindowDiscardsOnDiscard(from: From) async throws {
        let app = try await app()
        defer { app.close() }
        let payment = try #require(try await app.phone.ledger.payments().first { $0.bookingDate == "2025-09-05" })
        let receipt = ReceiptDraft(date: "2025-09-05", time: "12:00", shop: "NIMBO", total: 60, currency: "EUR", method: .card,
                                   category: "groceries", categorySource: .starter, rows: ["NIMBO"], from: "text").receipt()
        try await app.phone.ledger.addReceipt(receipt)
        try await app.phone.join(receipt: receipt, to: payment.id)
        await app.store.reloadAfterTransactionChange()
        try await openPage(from: from, in: app)
        try await app.tap("Edit")
        try await app.wait("the receipt's window") { app.windows.count == 2 && app.rests && app.field != nil }
        try await app.type("Fiktiv Laden")
        try await app.tap("Cancel")
        try await question(over: 2, in: app)
        try #require(try await stays(app), "the question stays")
        try await app.tap("Discard")
        try await app.wait("the window closed") { app.windows.count == 1 && app.rests }
        #expect(try await app.phone.receipt(receipt.id)?.shop == "NIMBO")
    }

    // MARK: the category window's questions

    /// Add asks two questions, one after the other: each comes up once, and the first one's closing answers only itself.
    @Test func theSecondQuestionFollowsTheAnsweredOne() async throws {
        let app = try await app()
        defer { app.close() }
        try await openPage(from: .day, in: app)
        try await app.tap("Change category")
        try await app.wait("the window") { app.windows.count == 2 && app.rests && app.control("Eating out") != nil }
        try await app.tap("Add")
        try await app.wait("Add's mode") { app.control("Add")?.accessibilityTraits.contains(.selected) == true }
        try await pick("Eating out", in: app)
        try await app.tap("Save")
        let first = try await question(over: 2, in: app)
        let title = first.title
        try await app.tap("Keep both")
        try await app.wait("the first question closed") { app.windows.last !== first }
        var cameAgain = false
        try await app.wait("the second question") {
            guard let alert = app.windows.last as? UIAlertController else { return false }
            if alert.title == title { cameAgain = true }
            return alert.title != title && app.rests
        }
        #expect(!cameAgain, "an answered question does not come up again")
        #expect(try await stays(app), "the second question stays")
        #expect(try await extras(in: app) == [["eating-out"], []], "the first answer is saved")
        let second = try #require(app.windows.last as? UIAlertController)
        try await app.tap(try #require(second.actions.compactMap(\.title).first { $0.hasPrefix("All") }))
        try await app.wait("the window closed") { app.windows.count == 1 && app.rests }
        #expect(try await extras(in: app) == [["eating-out"], ["eating-out"]], "the second answer reaches the other payment")
        #expect(try await categories(in: app) == ["groceries", "groceries"])
    }

    /// The second question comes up and stays also where it is there in the moment the first one is answered.
    @Test func theSecondQuestionComesUpWhereItIsThereAtOnce() async throws {
        let app = try await app()
        defer { app.close() }
        let asking = AsksAtOnce(store: app.store)
        app.window.rootViewController?.present(UIHostingController(rootView: RecategoriseSheet(window: asking, palette: Palette(theme: .light))),
                                               animated: false)
        try await app.wait("the window") { app.windows.count == 1 && app.rests }
        asking.question = .remove(RemoveCurrentQuestion(category: "Groceries", categories: ["Eating out"]))
        try await question(over: 1, in: app)
        try await app.tap("Keep both")
        try await app.wait("the second question") {
            (app.windows.last as? UIAlertController)?.actions.contains { $0.title == "Only this one" } == true && app.rests
        }
        #expect(try await stays(app))
        #expect(asking.answers.isEmpty)
        try await app.tap("Only this one")
        try await app.wait("the question closed") { app.windows.count == 1 && app.rests }
        #expect(asking.answers == [.onlySelected])
    }

    /// Closed without an answer, the question about the others leaves them as they are, and does not come back.
    @Test func theOthersStayWhenTheirQuestionIsTakenAway() async throws {
        let app = try await app()
        defer { app.close() }
        try await openPage(from: .day, in: app)
        try await app.tap("Change category")
        try await pick("Eating out", in: app)
        try await app.tap("Save")
        takeAway(try await question(over: 2, in: app))
        try await app.wait("the window closed") { app.windows.count == 1 && app.rests }
        #expect(try await stays(app), "it does not come back")
        #expect(try await categories(in: app) == ["eating-out", "groceries"])
    }

    /// Closed without an answer, the question asked before saving saves nothing; what was picked is still there to save.
    @Test func nothingIsSavedWhenTheQuestionBeforeItIsTakenAway() async throws {
        let app = try await app()
        defer { app.close() }
        try await openPage(from: .day, in: app)
        try await app.tap("Change category")
        try await app.wait("the window") { app.windows.count == 2 && app.rests && app.control("Eating out") != nil }
        try await app.tap("Add")
        try await app.wait("Add's mode") { app.control("Add")?.accessibilityTraits.contains(.selected) == true }
        try await pick("Eating out", in: app)
        try await app.tap("Save")
        takeAway(try await question(over: 2, in: app))
        try await app.wait("the question gone") { app.windows.count == 2 && app.rests }
        #expect(try await stays(app), "it does not come back")
        #expect(try await extras(in: app) == [[], []])
        #expect(app.control("Eating out")?.accessibilityTraits.contains(.selected) == true)
        try await app.tap("Save")
        try await question(over: 2, in: app)
    }

    // MARK: Settings

    /// The question before a category goes: closed without an answer it leaves the category, its button takes it away.
    @Test func aCategoryIsRemovedOnRemove() async throws {
        let app = try await app()
        defer { app.close() }
        app.cover.showsSettings = true
        try await app.tap("Categories")
        try await app.wait("the categories") { app.rests && app.control("Eating out") != nil }
        func isChosen(_ id: String) -> Bool { app.phone.summary.chosen.contains { $0.id == id } }
        try await app.hold("Eating out", then: "Remove")
        takeAway(try await question(over: 1, in: app))
        try await app.wait("the question closed") { app.windows.count == 1 && app.rests }
        // The changes are made one after the other: once this tick is stored, a removal before it would be too.
        try await app.tap("Coffee & snacks")
        try await app.wait("the tick stored") { isChosen("coffee-snacks") }
        #expect(isChosen("eating-out"))
        try await app.hold("Eating out", then: "Remove")
        try await question(over: 1, in: app)
        try await app.tap("Remove")
        try await app.wait("the category removed") { !isChosen("eating-out") }
        try await app.wait("the question closed") { app.windows.count == 1 && app.rests }
    }

    // MARK: how they look

    /// Cancel is read on the alert's glass, not on a filled button: its words are dark in light mode, light in dark mode.
    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func aNewCategorysCancelIsReadable(style: UIUserInterfaceStyle) async throws {
        let app = try await ShownApp(chosen: ["salary"])
        defer { app.close() }
        app.window.overrideUserInterfaceStyle = style
        app.cover.place.quickSort = QuickSortFlow(store: app.store)
        try await app.tap("New category")
        let alert = try await question(over: 1, in: app)
        func label(_ view: UIView) -> UILabel? {
            (view as? UILabel).flatMap { $0.text == "Cancel" ? $0 : nil } ?? view.subviews.lazy.compactMap(label).first
        }
        let cancel = try #require(label(alert.view)), window = try #require(cancel.window)
        // As drawn, since each iOS keeps the words' colour in another place.
        let picture = UIGraphicsImageRenderer(bounds: cancel.convert(cancel.bounds, to: window)).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let image = try #require(picture.cgImage)
        var greys = [UInt8](repeating: 0, count: image.width * image.height)
        try greys.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
                                                 bitsPerComponent: 8, bytesPerRow: image.width,
                                                 space: CGColorSpaceCreateDeviceGray(),
                                                 bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        let darkest = try #require(greys.min()), lightest = try #require(greys.max())
        #expect(style == .light ? darkest < 70 : lightest > 185, "from \(darkest) to \(lightest)")
    }

    /// The tour's card looks the same over Settings, whose rows have no cards, as over the dashboard.
    @Test func theToursCardKeepsItsPanelOverSettings() async throws {
        let parent = FileManager.default.temporaryDirectory
            .appending(path: "tours-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: parent) }
        let tour = TourModel { try await TourWorld.make(in: parent, now: .now, makeEngine: { try PhoneTest.engine() }) }
        await tour.start()
        defer { tour.end() }
        #expect(tour.phase == .running && tour.guided)
        func pixels(_ view: some View) throws -> [UInt32] {
            let renderer = ImageRenderer(content: view.frame(width: 390, height: 400).environment(\.tour, tour)
                .environment(\.appLook, .aresium))
            let image = try #require(renderer.cgImage)
            var pixels = [UInt32](repeating: 0, count: image.width * image.height)
            try pixels.withUnsafeMutableBytes { bytes in
                let context = try #require(CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
                                                     bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                                     space: CGColorSpaceCreateDeviceRGB(),
                                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            }
            return pixels
        }
        let dashboard = try pixels(Color.clear.tourCard())
        let settings = try pixels(Color.clear.tourCard().settingsRowsOnWall())
        #expect(dashboard.count { $0 != 0 } > 30_000, "the card is drawn")
        let other = zip(dashboard, settings).count { $0 != $1 }
        #expect(other == 0, "\(other) of \(dashboard.count) pixels differ over Settings")
    }
}

/// A category window whose second question is there in the moment the first is answered, faster than any save.
@MainActor @Observable
private final class AsksAtOnce: CategoryWindow {
    let picks = CategoryPicks()
    let dashboardStore: DashboardStore
    var question: RecategorisationQuestion?
    private(set) var answers: [CategoryFollowUpAnswer] = []

    init(store: DashboardStore) { dashboardStore = store }

    func answerRemoveCurrent(remove: Bool) async {
        question = .merchant(id: UUID(), wording: CategoryQuestionWording(count: 1, selectedCount: 1, shopCount: 1, shop: "NIMBO",
                                                                          category: "Eating out", added: ["Eating out"]))
    }
    func answer(_ answer: CategoryFollowUpAnswer) {
        question = nil
        answers.append(answer)
    }
    func leaveQuestion(_ id: UUID) { if question?.id == id { answer(.onlySelected) } }

    var heading: CategoryWindowHeading? { nil }
    var loadError: String? { nil }
    var offered: [Aresium.Category] { [] }
    var paymentSide: CategorySide? { nil }
    var currentCategory: String? { nil }
    var isSample: Bool { false }
    var isSaving: Bool { false }
    var saveError: String? { nil }
    var canSave: Bool { false }
    func retryLoad() async {}
    func save() async {}
    func retrySave() async {}
    func working(_ work: () async throws -> Void) async {}
}
