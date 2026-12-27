import SwiftUI
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Aresium

@MainActor
@Suite(.serialized)
struct CoverSheetTests {
    nonisolated static let links: [AresiumURL] = [.category("Groceries"), .review("2025-08"), .importData]

    /// NIMBO's rows, as the payment lists show its name (`MerchantNameRule` drops the "GmbH"); its page's header and the
    /// payment page's "All from" line name it the same way.
    private let nimboRow = "NIMBO Supermarkt"

    /// The payment row showing `amount`, not the day heading above it, which shows the day's total.
    private func row(_ amount: String, in app: ShownApp) -> NSObject? {
        app.controls(amount).first { !$0.accessibilityTraits.contains(.header) }
    }

    /// Somewhere no link leads.
    private func somewhere(in app: ShownApp) {
        app.store.showCurrent(month: "2025-09")
        app.cover.place.path = [DashboardRoute(category: "Groceries", side: .expenses, month: "2025-09", categoryID: "groceries")]
    }

    private struct Dashboard: Equatable {
        let path: [DashboardRoute], payment: String?, month: String?
        @MainActor init(_ app: ShownApp) {
            let place = app.cover.place
            (path, payment, month) = (place.path, place.payment?.id, app.store.currentMonth?.key)
        }
    }

    /// Where the link leads, in Month's tab (Import's file picker over the tab shown, `over`), with nothing over it but that
    /// picker; and once.
    private func expectFollowed(_ link: AresiumURL, in app: ShownApp, over tab: DashboardTab = .month,
                                line: Int = #line) async throws {
        try await app.wait("\(link) to be followed, line \(line)") {
            app.cover.link == nil && app.rests && app.windows.count == (link == .importData ? 1 : 0)
        }
        #expect(app.cover.tab == (link.tab ?? tab), "its tab, line \(line)")
        let place = app.cover.places.month
        switch link {
        case .category: #expect(place.path.map(\.category) == ["Groceries"] && place.path.map(\.month) == ["2025-10"])
        case .review(let month): #expect(place.path.isEmpty && app.store.currentMonth?.key == month)
        case .start: #expect(place.path.isEmpty && app.store.currentMonth?.key == "2025-10")
        case .importData:
            let picker = try #require(app.windows.first as? UIDocumentPickerViewController)
            picker.delegate?.documentPickerWasCancelled?(picker)                        // its Cancel
            picker.dismiss(animated: true)
            try await app.wait("the file picker to go") { app.windows.isEmpty }
        }
        app.cover.place.path = [.fixedCosts(.expenses)]
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.windows.isEmpty && app.cover.place.path == [.fixedCosts(.expenses)], "once")
    }

    // MARK: windows that hold something

    enum Held: CaseIterable { case nameOverMonth, nameOverDay, category, bank, newCategory }

    /// The bank guide, a page over Settings' first one.
    private func openGuide(in app: ShownApp) async throws {
        app.cover.showsSettings = true
        try await app.tap("File from your bank")
        try await app.wait("the guide") { app.field != nil && app.rests }
    }

    /// What was typed or picked, as the window shows it.
    private func open(_ held: Held, in app: ShownApp) async throws -> () -> Bool {
        somewhere(in: app)
        switch held {
        case .nameOverMonth, .nameOverDay:
            if held == .nameOverDay {
                app.cover.place.path = [.dayPage("2025-09-05")]
                try await app.wait("the day’s page") { app.control(nimboRow) != nil }
            }
            try await app.tap(nimboRow)
            try await app.tap("Rename")
            try await app.type("Corner shop")
            return { app.field?.text == "Corner shop" }
        case .category:
            try await app.hold(nimboRow, then: "Change category")
            let isPicked = { app.control("Eating out")?.accessibilityTraits.contains(.selected) == true }
            try await app.tap("Eating out")
            try await Task.sleep(for: .milliseconds(300))
            try await app.until("Eating out picked", isPicked) {                       // until the payment has loaded, a pick goes
                try await app.tap("Eating out")
                try await Task.sleep(for: .milliseconds(300))
            }
            return isPicked
        case .bank:
            try await openGuide(in: app)
            try await app.type("Fiktivbank Nord")
            return { app.field?.text == "Fiktivbank Nord" }
        case .newCategory:                                                              // a name that makes none waits to be corrected
            app.cover.place.quickSort = QuickSortFlow(store: app.store)
            try await app.tap("New category")
            try await app.type("Cash")
            try await app.tap("Create")
            return {
                app.cover.place.quickSort?.card?.newCategory.name == "Cash"
                    && app.control("There is already a category with this name.") != nil
            }
        }
    }

    @Test(arguments: Held.allCases, links)
    func whatIsTypedOrPickedStaysAndTheLinkComesAfterIt(held: Held, link: AresiumURL) async throws {
        let app = try await ShownApp(chosen: ["groceries", "salary", "eating-out"])
        defer { app.close() }
        let isThere = try await open(held, in: app)
        try await app.wait("what was typed or picked") { app.rests && isThere() }
        let windows = app.windows, dashboard = Dashboard(app)

        app.receive(link)
        try await Task.sleep(for: .milliseconds(400))
        #expect(app.windows == windows, "the window stays")
        #expect(isThere(), "with what is in it")
        #expect(Dashboard(app) == dashboard, "nothing changes under it")
        #expect(app.cover.link == link)

        switch held {
        case .nameOverMonth, .nameOverDay:
            try await app.tap("Save")
            try await app.tap("Only this one")
            try await app.wait("the saved name") { app.store.dashboard?.transactions.contains { $0.place == "Corner shop" } == true }
            #expect(app.cover.link == link && app.windows.first === windows.first, "the page is the person's to close")
            try await app.tap("Done")
        case .category: try await app.tap("Cancel")
        case .bank: app.window.rootViewController?.dismiss(animated: true)              // a swipe down
        case .newCategory:
            try await app.tap("New category")
            try await app.wait("the name to correct") { app.rests && app.field?.text == "Cash" }
            try await app.tap("Cancel")
            try await app.tap("Done")
        }
        try await expectFollowed(link, in: app)
    }

    /// Also for a shared file, which waits for nothing.
    @Test func aSharedFileLeavesWhatIsTyped() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let isThere = try await open(.nameOverDay, in: app)
        let windows = app.windows, dashboard = Dashboard(app)
        app.cover.makeWay(in: app.store)
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.windows == windows && isThere() && Dashboard(app) == dashboard)
    }

    // MARK: windows that make way

    enum Free: CaseIterable { case settings, payment, quickSort }

    private func open(_ window: Free, in app: ShownApp) {
        somewhere(in: app)
        switch window {
        case .settings: app.cover.showsSettings = true
        case .payment:
            app.cover.place.payment = app.store.transactions(category: "Groceries", month: "2025-09", side: .expenses).first?.transaction
        case .quickSort: app.cover.place.quickSort = QuickSortFlow(store: app.store)
        }
    }

    @Test(arguments: Free.allCases, [links[0], links[2]])
    func aWindowThatHoldsNothingClosesAndTheLinkIsFollowed(window: Free, link: AresiumURL) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        open(window, in: app)
        try await app.wait("the window") { app.windows.count == 1 && app.rests }
        let dashboard = Dashboard(app)
        app.receive(link)
        try await app.until("the window on its way out (\(app.windows.count) open)", {
            app.windows.isEmpty || app.windows.first?.isBeingPresented == true || app.windows.first is UIDocumentPickerViewController
        }) {
            if app.cover.link != nil { #expect(app.cover.place.path == dashboard.path, "not before it has gone") }
            try await Task.sleep(for: .milliseconds(5))
        }
        try await expectFollowed(link, in: app)
        #expect(!app.cover.showsSettings && app.cover.place.payment == nil && app.cover.place.quickSort == nil)
    }

    /// "All from" closes the payment's page (over a day's, then that too), and then shows the name's page: what came from outside
    /// wins.
    @Test(arguments: [false, true], [false, true])
    func aLinkWinsOverThePageAWindowOpensAsItCloses(late: Bool, overDay: Bool) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        somewhere(in: app)
        if overDay { app.cover.place.path = [.dayPage("2025-09-05")] }
        try await app.tap(nimboRow)
        try await app.tap("All from NIMBO Supermarkt")
        if late { try await app.wait("the page on its way out") { app.cover.place.payment == nil } }
        app.receive(.category("Groceries"))
        var pages: Set<String> = []
        try await app.until("the link followed at rest (link waits: \(app.cover.link != nil), at rest: \(app.rests))",
                            { app.cover.link == nil && app.rests }) {
            pages.formUnion(app.cover.place.path.compactMap(\.name?.title))
            try await Task.sleep(for: .milliseconds(4))
        }
        #expect(pages.isEmpty, "the name's page never showed")
        try await expectFollowed(.category("Groceries"), in: app)
    }

    // MARK: windows on their way

    enum Asked: CaseIterable { case payment, paymentOfAName, quickSort }

    /// A window just asked for isn't there for iOS yet, and what waits for the screen (here the category list) must not ask too.
    @Test(arguments: Asked.allCases)
    func nothingElseAsksForTheScreenWhileAWindowIsOnItsWay(asked: Asked) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        somewhere(in: app)
        if asked == .paymentOfAName {
            let key = try #require(app.store.dashboard?.transactions.first { $0.place == "NIMBO Supermarkt GmbH" }?.nameKey)
            app.cover.place.path = [DashboardRoute(name: PaymentNameRoute(key: key, title: "NIMBO Supermarkt GmbH"), month: "2025-09")]
        }
        try await app.wait("the row") { app.rests && row("60.00", in: app) != nil }
        #expect(!app.cover.windows.areOpen)
        switch asked {
        case .payment, .paymentOfAName: _ = row("60.00", in: app)?.accessibilityActivate()
        case .quickSort: app.cover.place.quickSort = QuickSortFlow(store: app.store)
        }
        #expect(app.windows.isEmpty && app.cover.windows.areOpen, "asked for, not there yet")
        app.cover.place.choosesCategories = true
        try await app.wait("the window") { app.windows.count == 1 && app.rests }
        let window = app.windows.first
        app.window.rootViewController?.dismiss(animated: true)
        try await app.wait("the category list") { app.windows.count == 1 && app.windows.first !== window && app.rests }
        #expect(app.cover.place.choosesCategories, "it came second")
        app.window.rootViewController?.dismiss(animated: true)
        try await app.wait("the dashboard") { !app.cover.windows.areOpen }
        #expect(!app.cover.place.choosesCategories)
    }

    /// What a window opens as it closes is there as soon as nothing counts as open any more.
    @Test(arguments: [false, true])
    func aWindowIsOpenUntilItsOwnEndHasRun(overDay: Bool) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        somewhere(in: app)
        if overDay { app.cover.place.path = [.dayPage("2025-09-05")] }
        try await app.tap(nimboRow)
        // The line names the shop as its rows and the page it opens do, not by the bank's text.
        try await app.wait("the All from line") { app.control("All from NIMBO Supermarkt") != nil }
        #expect(app.controls("All from NIMBO Supermarkt GmbH").isEmpty)
        try await app.tap("All from NIMBO Supermarkt")
        try await app.until("the windows closed", { !app.cover.windows.areOpen }) { await Task.yield() }
        #expect(app.cover.place.path.last?.name?.title == "NIMBO Supermarkt GmbH")
    }

    /// Its list taken away under it, a payment's page goes and the payment stays chosen: that holds nothing back.
    @Test func aPaymentWhoseListIsGoneHoldsNothingBack() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        somewhere(in: app)
        try await app.tap(nimboRow)
        try await app.wait("its page") { app.windows.count == 1 && app.rests }
        app.cover.place.path = []
        try await app.wait("its end") { app.windows.isEmpty && app.rests }
        #expect(app.cover.place.payment != nil)
        app.receive(.importData)
        try await expectFollowed(.importData, in: app)
    }

    enum AskedFirst: CaseIterable { case question, filePicker }

    /// The app asks for a window of its own and the person for the quick sort before that is there. After the app's question
    /// SwiftUI shows the other one too. While the file picker is on its way UIKit refuses the quick sort, and SwiftUI leaves its
    /// value set for good: that holds a link back for a second, not until the app starts anew.
    @Test(arguments: AskedFirst.allCases)
    func aWindowThatNeverComesHoldsNothingBackForGood(first: AskedFirst) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        switch first {
        case .question: app.cover.place.choosesCategories = true
        case .filePicker:
            app.receive(.importData)
            try await app.until("the link taken", { app.cover.link == nil }) { await Task.yield() }
        }
        try await Task.sleep(for: .milliseconds(50))
        app.cover.place.quickSort = QuickSortFlow(store: app.store)
        try await app.wait("what came") { !app.windows.isEmpty && app.rests }
        var came = 0
        try await app.until("every window closed (\(app.windows.count) open)", { app.windows.isEmpty }) {
            came += 1
            if let picker = app.windows.first as? UIDocumentPickerViewController { picker.delegate?.documentPickerWasCancelled?(picker) }
            app.window.rootViewController?.dismiss(animated: true)
            try await Task.sleep(for: .milliseconds(900))
        }
        #expect(came == (first == .question ? 2 : 1) && (app.cover.place.quickSort != nil) == (first == .filePicker))

        app.receive(.category("Groceries"))
        try await expectFollowed(.category("Groceries"), in: app)
        app.cover.place.quickSort = nil
        try await Task.sleep(for: .milliseconds(200))
        app.cover.place.quickSort = QuickSortFlow(store: app.store)
        #expect(app.cover.windows.areOpen, "asked for anew, it counts anew")
    }

    enum Refused: CaseIterable { case fileCheck, categories, receipt, filePicker }

    /// Another window comes just as the app asks for one itself, and UIKit refuses that one: its question while a file picker is
    /// on its way, its file picker while a page's window is. It comes once the other is closed, by itself and once, and holds
    /// nothing back after it.
    @Test(arguments: Refused.allCases)
    func whatTheAppAskedForInVainIsAskedForAgain(refused: Refused) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let screen = try #require(app.window.rootViewController)
        if refused == .filePicker {
            app.cover.place.path = [DashboardRoute(category: "", side: .expenses, month: "2025-10", cash: true)]
            try await app.tap("Add spending")
            app.receive(.importData)
        } else {
            screen.present(UIViewController(), animated: false)                         // until the question waits for its turn
            switch refused {
            case .fileCheck: await app.models.imports.receive([try file(PhoneTest.fixture("unknown-fiktivbank.csv"))])
            case .categories: app.cover.place.choosesCategories = true
            default:
                try await saveReceipt(in: app)
                await app.models.imports.receive([try file([("26.10.2025", "MUSTERMARKT LINDE", "Kartenzahlung", -4_765)])])
            }
            try await app.wait("the question") {
                !app.models.imports.isBusy && (app.models.imports.layoutRequest != nil || app.cover.place.choosesCategories
                    || !app.phone.receiptQuestions.isEmpty)
            }
            screen.dismiss(animated: false)
            screen.present(UIDocumentPickerViewController(forOpeningContentTypes: [.json]), animated: true)
        }
        func picker() -> UIDocumentPickerViewController? { app.windows.first as? UIDocumentPickerViewController }
        try await app.wait("the other window") { app.windows.count == 1 && app.rests }
        #expect((picker() == nil) == (refused == .filePicker) && app.cover.link == nil)
        screen.dismiss(animated: true)
        try await app.wait("its end") { app.windows.isEmpty }
        try await app.wait("what the app asked for") { app.windows.count == 1 && app.rests }
        #expect((picker() != nil) == (refused == .filePicker))
        switch refused {
        case .fileCheck: try await app.tap("Cancel")
        case .categories: try await app.tap("Done")
        case .receipt: try await app.tap("Later")
        case .filePicker:
            picker()?.delegate?.documentPickerWasCancelled?(try #require(picker()))
            screen.dismiss(animated: true)
        }
        try await app.wait("its end") { app.windows.isEmpty }
        try await Task.sleep(for: .milliseconds(1_500))
        #expect(app.windows.isEmpty && app.models.imports.layoutRequest == nil && app.phone.receiptQuestions.isEmpty, "once")
        app.receive(.category("Groceries"))
        try await expectFollowed(.category("Groceries"), in: app)
    }

    /// Another window is up just as the notice is asked for, and a question waits too. iOS may show the notice once the way is
    /// clear or have refused it: either way both come, one at a time and once.
    @Test func aLockNoticeAskedForInVainComesBesideAWaitingQuestion() async throws {
        let root = try LockTest.folder()
        defer { LockTest.remove(root) }
        let marker = LockInstallMarker(url: root.appending(path: LockInstallMarker.fileName))
        try marker.set(true)
        let app = try await ShownApp(opened: false, lockMarker: marker)
        defer { app.close() }
        let screen = try #require(app.window.rootViewController)
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json])
        screen.present(picker, animated: false)
        try await app.open()
        try await app.wait("the competing picker") { app.windows.first === picker && app.rests }
        app.cover.showsLockNotice = true
        app.cover.place.choosesCategories = true
        #expect(app.cover.windows.areOpen)
        // Let SwiftUI process the request while the picker still holds the screen.
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.windows.count == 1 && app.lock.lockOffNoticePending)
        screen.dismiss(animated: true)

        var notices = 0, questions = 0
        while notices + questions < 2 {
            try await app.wait("the next window (\(notices) notices, \(questions) questions)") {
                app.windows.count == 1 && app.windows.first !== picker && app.rests
                    && (app.windows.first is UIAlertController || app.control("Done") != nil)
            }
            let window = app.windows.first
            if window is UIAlertController {
                notices += 1
                try await app.tap("OK")
            } else {
                questions += 1
                try await app.tap("Done")
            }
            try await app.wait("its end") { app.windows.first !== window }
        }
        #expect(notices == 1 && questions == 1)
        try await app.wait("the dashboard") { app.windows.isEmpty && !app.cover.showsLockNotice }
        try await Task.sleep(for: .milliseconds(1_500))
        #expect(app.windows.isEmpty && !app.lock.lockOffNoticePending, "once")
    }

    @Test func lockSettingsOpensBeforeAnAutomaticQuestion() async throws {
        let root = try LockTest.folder()
        defer { LockTest.remove(root) }
        let marker = LockInstallMarker(url: root.appending(path: LockInstallMarker.fileName))
        try marker.set(true)
        let app = try await ShownApp(lockMarker: marker)
        defer { app.close() }
        try await app.wait("the lock notice") { app.windows.last is UIAlertController && app.rests }
        app.cover.place.choosesCategories = true
        try await app.tap("Settings")
        try await app.wait("the next window") { app.windows.count == 1 && !(app.windows.first is UIAlertController) && app.rests }
        try #require(app.cover.showsSettings)
        #expect(!app.lock.lockOffNoticePending && app.cover.place.choosesCategories)
        try await app.wait("the lock section") { app.control("Own code") != nil }
        app.cover.showsSettings = false
        try await app.wait("the category question") {
            app.windows.count == 1 && app.rests && app.control("Own code") == nil && app.control("Done") != nil
        }
        try await app.tap("Done")
        try await app.wait("the dashboard") { app.windows.isEmpty }
    }

    /// The file picker takes seconds at times: without another window in between, it is on its way.
    @Test func whatIsOnlySlowIsNotAskedForAgain() async throws {
        let cover = DashboardCover()
        var again = 0
        let window = UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first))
        let screen = UIHostingController(rootView: Color.clear.readsWindows(cover.windows)
            .asksForWindow({ ["slow"] }, again: { again += 1 }).environment(\.dashboardCover, cover))
        window.rootViewController = screen
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(100))
        #expect(cover.windows.areOpen)
        try await Task.sleep(for: .milliseconds(1_100))
        #expect(!cover.windows.areOpen && !cover.windows.askAgain() && again == 0)

        screen.present(UIViewController(), animated: false)
        #expect(cover.windows.areOpen)
        await withCheckedContinuation { done in screen.dismiss(animated: false) { done.resume() } }
        #expect(cover.windows.areOpen, "the way is clear: it may still come")
        try await Task.sleep(for: .milliseconds(1_100))
        #expect(!cover.windows.areOpen && cover.windows.askAgain() && !cover.windows.askAgain() && again == 1)
    }

    // MARK: the slot

    @Test func theNewestLinkWins() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        _ = try await open(.bank, in: app)
        app.receive(.importData)
        app.receive(.review("2025-08"))
        app.receive(.category("Groceries"))
        app.window.rootViewController?.dismiss(animated: true)
        try await expectFollowed(.category("Groceries"), in: app)
    }

    /// A category's newest month, not its months: the link waits for the first dashboard. And for the lock.
    @Test(arguments: [nil, "123456"], [links[0], links[2]])
    func aColdStartWithALink(code: String?, link: AresiumURL) async throws {
        let app = try await ShownApp(opened: false, code: code)
        defer { app.close() }
        app.receive(link)
        try await app.open()
        if let code {
            #expect(app.lock.isLocked)
            try await Task.sleep(for: .milliseconds(200))
            #expect(app.cover.link != nil && app.cover.place.path.isEmpty, "behind the lock")
            #expect(await app.lock.enterCode(code) == .right)
        }
        try await expectFollowed(link, in: app)
    }

    /// Look around started from Settings empties the slot: the link that waited behind Settings leads nowhere, during
    /// Look around or after it.
    @Test func lookAroundEmptiesTheSlot() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        try await openGuide(in: app)
        app.receive(.category("Groceries"))
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.cover.link != nil && app.cover.showsSettings)
        try await app.goBack()
        try await app.tap("Sample data")
        try await app.endLookAround()
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.cover.link == nil && app.cover.place.path.isEmpty && app.windows.isEmpty)
    }

    @Test func deletedDataEmptiesTheSlot() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        _ = try await open(.bank, in: app)
        app.receive(.review("2025-08"))
        try await app.models.holder.deleteLocalData()
        try await app.wait("the empty store") { app.store.dashboard != nil && app.windows.isEmpty && app.rests }
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.cover.link == nil)
        _ = try await app.models.holder.phone?.importFiles([PhoneTest.vrBank(ShownApp.payments)])
        await app.store.reloadAfterImport()
        #expect(app.store.currentMonth?.key == "2025-10", "not the month of the link")
    }

    // MARK: the windows the app opens by itself

    private func file(_ rows: [(String, String, String, Int)]) throws -> URL { try file(PhoneTest.vrBank(rows)) }

    private func file(_ file: ImportFile) throws -> URL {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).csv")
        try file.data.write(to: url)
        return url
    }

    private func saveReceipt(in app: ShownApp) async throws {
        _ = try await app.phone.saveReceipt(ReceiptDraft(date: "2025-10-26", time: "12:00", shop: "MUSTERMARKT LINDE", total: 27.65,
                                                         currency: "EUR", method: .card, category: "groceries", categorySource: .starter,
                                                         rows: ["MUSTERMARKT LINDE", "SUMME EUR 27.65"], from: "text"))
    }

    /// The categories wait under Settings, and so does an import link: the file picker comes first, then the categories.
    @Test func thePromptThatWaitsAndAnImportLinkDontBlockEachOther() async throws {
        let app = try await ShownApp(chosen: [])
        defer { app.close() }
        try await openGuide(in: app)
        await app.models.imports.receive([try file([("07.10.2025", "Kiosk Fiktiv", "Zeitung", -300)])])
        try await app.wait("the import") { app.models.imports.asksForCategories }
        app.receive(.importData)
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.windows.count == 1 && app.cover.showsSettings)

        app.window.rootViewController?.dismiss(animated: true)
        try await app.wait("the file picker") { app.windows.first is UIDocumentPickerViewController && app.rests }
        #expect(app.windows.count == 1 && app.cover.link == nil)
        let picker = try #require(app.windows.first as? UIDocumentPickerViewController)
        picker.delegate?.documentPickerWasCancelled?(picker)
        picker.dismiss(animated: true)
        try await app.tap("Done")                                                       // the categories'
        try await app.tap("Not now")
        try await app.wait("the dashboard") { app.windows.isEmpty }
        #expect(!app.models.imports.asksForCategories)
    }

    /// One that is open stays until it is answered, for a link and for a shared file's import.
    @Test func aQuestionThatIsOpenStaysUntilItIsAnswered() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        try await saveReceipt(in: app)
        let twice = ["26.10.2025", "27.10.2025"].map { ($0, "MUSTERMARKT LINDE", "Kartenzahlung", -2_765) }
        await app.models.imports.receive([try file(twice)])
        try await app.wait("the receipt's question") { app.windows.count == 1 && app.rests }
        let question = app.windows
        app.receive(.importData)
        await app.models.imports.receive([try file([("28.10.2025", "Kiosk Fiktiv", "Zeitung", -300)])], source: .shared)
        #expect(app.models.imports.isBusy)
        await app.models.imports.pendingImportsFinished()
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.windows == question && app.cover.link == .importData && !app.phone.receiptQuestions.isEmpty)
        app.window.rootViewController?.dismiss(animated: true)
        try await expectFollowed(.importData, in: app)
    }

    @Test(arguments: [true, false])
    func anImportQuestionShowsTheRefusalInItsSheetOrBanner(hasAnother: Bool) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        try await saveReceipt(in: app)
        let rows = hasAnother
            ? ["27.10.2025", "28.10.2025"].map { ($0, "MUSTERMARKT LINDE", "Kartenzahlung", -2765) }
            : [("26.10.2025", "MUSTERMARKT LINDE", "Kartenzahlung", -4765)]
        _ = try await app.phone.importFiles([PhoneTest.vrBank(rows)])
        let question = try #require(app.phone.receiptQuestions.first)
        let taken = try #require(question.options.first?.id)
        try await app.wait("the receipt's question") { app.windows.count == 1 && app.rests }
        let window = app.windows
        let receipt = question.receipt
        let other = LedgerReceipt(id: "other-receipt", date: receipt.date, time: receipt.time, shop: receipt.shop, total: receipt.total,
                                  currency: receipt.currency, euroAmount: nil, method: .card, category: receipt.category,
                                  categorySource: receipt.categorySource, rows: [], from: "text", paymentID: nil, created: .now)
        try await app.phone.ledger.addReceipt(other)
        try await app.phone.join(receipt: other, to: taken)

        try await app.tap(hasAnother ? "27\u{a0}Oct\u{a0}2025" : "47.65")
        if hasAnother {
            try await app.wait("the refusal in the same question") {
                app.control("That payment belongs to another receipt now. Choose another one.") != nil
            }
            #expect(app.windows == window)
            let next = try #require(app.phone.receiptQuestions.first)
            #expect(next.options.map(\.id) == question.options.dropFirst().map(\.id))
            try await app.tap("28\u{a0}Oct\u{a0}2025")
            try await app.wait("the question closes") { app.windows.isEmpty && app.rests }
            #expect(try await app.phone.receipt(question.id)?.paymentID == next.options.first?.id)
        } else {
            try await app.wait("the refusal in the banner") {
                app.windows.isEmpty && app.models.imports.banner?.notice == "That payment belongs to another receipt now. Nothing was joined."
            }
            #expect(try await app.phone.receipt(question.id)?.state == .waiting)
        }
    }

    @Test func anErrorAfterAnAnswerKeepsTheQuestionOpenAndShowsTheError() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        try await saveReceipt(in: app)
        _ = try await app.phone.importFiles([PhoneTest.vrBank([("26.10.2025", "MUSTERMARKT LINDE", "Kartenzahlung", -4765)])])
        try await app.wait("the receipt's question") { app.windows.count == 1 && app.rests }
        let window = app.windows
        let question = try #require(app.phone.receiptQuestions.first)
        app.phone.beforeWork = { work in
            if work == .refreshReceiptAnswer { throw LedgerError.notFound }
        }

        try await app.tap("47.65")
        try await app.wait("the error in the question") {
            app.control(LedgerError.notFound.localizedDescription) != nil
        }
        #expect(app.windows == window && app.phone.receiptQuestions == [question])
        #expect(try await app.phone.receipt(question.id)?.state == .joined)
        app.phone.beforeWork = nil
        try await app.tap("47.65")
        try await app.wait("the successfully answered question closes") { app.windows.isEmpty && app.rests }
        #expect(app.phone.receiptQuestions.isEmpty)
    }

    /// But it closes by itself once an import has answered it.
    @Test func aQuestionThatAnImportAnswersCloses() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        try await saveReceipt(in: app)
        await app.models.imports.receive([try file([("26.10.2025", "MUSTERMARKT LINDE", "Kartenzahlung", -4_765)])])
        try await app.wait("the receipt's question") { app.windows.count == 1 && app.rests }
        await app.models.imports.receive([try file([("27.10.2025", "MUSTERMARKT LINDE", "Kartenzahlung", -2_765)])], source: .shared)
        await app.models.imports.pendingImportsFinished()
        try await app.wait("the question to go") { app.windows.isEmpty && app.rests }
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.windows.isEmpty && app.phone.receiptQuestions.isEmpty)
        #expect(try await app.phone.receipts().map(\.state) == [.joined])
    }

    // MARK: the tabs

    private func name(in app: ShownApp, month: String? = nil) throws -> DashboardRoute {
        let key = try #require(app.store.dashboard?.transactions.first { $0.place == "NIMBO Supermarkt GmbH" }?.nameKey)
        let name = PaymentNameRoute(key: key, title: "NIMBO Supermarkt GmbH")
        return month.map { DashboardRoute(name: name, month: $0) } ?? DashboardRoute(name: name)
    }

    /// What the page open in a tab (`pagesInEveryTab`) shows and no other page does: under its title, or for the month's
    /// category in a month, whose subtitle is the month alone as the month's own page's title is, its link to every month.
    private func page(_ tab: DashboardTab) -> String {
        switch tab {
        case .month: "Groceries in every month"
        case .history: "September 2025"
        case .accounts: "Friday"
        case .search: "All payments"
        }
    }

    /// A page open in every tab where no link leads, and `tab` shown with its page (`seen`: on the screen; behind the lock it
    /// is only laid out).
    private func pagesInEveryTab(in app: ShownApp, showing tab: DashboardTab, seen: Bool = true) async throws -> DashboardPlaces {
        app.store.showCurrent(month: "2025-09")
        app.cover.places.month.path = [DashboardRoute(category: "Groceries", side: .expenses, month: "2025-09", categoryID: "groceries")]
        app.cover.places.history.path = [.monthCategories(month: "2025-09", side: .expenses)]
        app.cover.places.search.path = [try name(in: app)]
        app.cover.places.accounts.path = [.dayPage("2025-09-05")]
        app.cover.tab = tab
        try await app.wait("\(tab)'s page") { app.rests && (!seen || app.control(page(tab)) != nil) }
        return app.cover.places
    }

    /// Each tab shows its own page again when it is chosen again.
    @Test func eachTabKeepsItsPagesWhileAnotherShows() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let places = try await pagesInEveryTab(in: app, showing: .month)
        for tab in [DashboardTab.history, .search, .accounts, .month, .search, .history, .accounts, .month] {
            app.cover.tab = tab
            try await app.wait("\(tab)'s page") { app.rests && app.control(page(tab)) != nil }
            for each in DashboardTab.allCases { #expect(app.cover.places[each].path == places[each].path) }
        }
    }

    @Test(arguments: DashboardTab.allCases, [AresiumURL.start, .review("2025-08"), .category("Groceries"), .importData])
    func aLinkLeadsIntoItsTabFromEveryTab(tab: DashboardTab, link: AresiumURL) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let before = try await pagesInEveryTab(in: app, showing: tab)
        try await app.openLink(link)
        try await app.wait("the link") { app.cover.link == nil && app.rests }
        for other in DashboardTab.allCases where other != link.tab {
            #expect(app.cover.places[other].path == before[other].path, "\(other) keeps its page")
        }
        try await expectFollowed(link, in: app, over: tab)
    }

    @Test(arguments: [DashboardTab.history, .search])
    func aLinkWaitsBehindTheLockInAnyTab(tab: DashboardTab) async throws {
        let app = try await ShownApp(code: "123456")
        defer { app.close() }
        #expect(app.lock.isLocked)
        let before = try await pagesInEveryTab(in: app, showing: tab, seen: false)
        try await app.openLink(.category("Groceries"))
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.cover.link != nil && app.cover.tab == tab && app.cover.places.month.path == before.month.path, "behind the lock")
        #expect(await app.lock.enterCode("123456") == .right)
        try await expectFollowed(.category("Groceries"), in: app, over: tab)
    }

    /// A window that holds what was typed keeps a link waiting over any tab; one that holds nothing (a day's page) makes way.
    @Test(arguments: [DashboardTab.history, .search], [false, true])
    func aLinkWaitsForTheWindowOverAnyTab(tab: DashboardTab, typed: Bool) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        _ = try await pagesInEveryTab(in: app, showing: tab)
        if typed {
            try await openGuide(in: app)
            try await app.type("Fiktivbank Nord")
        } else {
            app.cover.place.quickSort = QuickSortFlow(store: app.store)
            try await app.wait("Quick sort") { app.windows.count == 1 && app.rests }
        }
        let windows = app.windows
        try await app.openLink(.review("2025-08"))
        if typed {
            try await Task.sleep(for: .milliseconds(400))
            #expect(app.windows == windows && app.cover.link == .review("2025-08") && app.cover.tab == tab, "it waits")
            app.window.rootViewController?.dismiss(animated: true)                      // a swipe down
        }
        try await expectFollowed(.review("2025-08"), in: app, over: tab)
        #expect(app.cover.places[tab].quickSort == nil)
    }

    /// A link that comes while Look around runs, on a page of its own in another tab than the person's, ends Look around
    /// and leads into Month once; the person's other tabs are as Look around found them.
    @Test func aLinkEndsLookAroundAndLeadsIntoMonth() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let before = try await pagesInEveryTab(in: app, showing: .history)
        try await app.startLookAround()
        try await app.tapAllPayments()                                                  // a page of Look around's own
        try await app.wait("its page") { app.rests && !app.identifiers("pageTitle").isEmpty }
        let link = AresiumURL.review("2025-08")
        try await app.openLink(link)
        try await expectFollowed(link, in: app, over: .history)
        #expect(app.identifiers("endLookAround").isEmpty, "Look around has ended")
        #expect(app.cover.places.history.path == before.history.path && app.cover.places.search.path == before.search.path)
    }

    /// The app gone to the background (`DashboardCover.appLeft`, what `ContentView` does then) drops the link that waits
    /// behind the lock: unlocked, the tabs are as they were, on the month the app opens on.
    @Test func aLinkDroppedOnTheWayToTheBackgroundLeadsNowhere() async throws {
        let app = try await ShownApp(code: "123456")
        defer { app.close() }
        #expect(app.lock.isLocked)
        let before = try await pagesInEveryTab(in: app, showing: .history, seen: false)
        #expect(app.store.currentMonth?.key == "2025-09")
        try await app.openLink(.review("2025-08"))
        #expect(app.cover.link == .review("2025-08"), "it waits behind the lock")
        app.cover.appLeft(app.store)
        #expect(app.cover.link == nil)
        #expect(await app.lock.enterCode("123456") == .right)
        try await Task.sleep(for: .milliseconds(400))
        #expect(app.cover.link == nil && app.cover.tab == .history)
        #expect(app.store.currentMonth?.key == "2025-10", "the month the app opens on (the 27th), not the link's")
        for each in DashboardTab.allCases { #expect(app.cover.places[each].path == before[each].path) }
    }

    /// The windows a page asks for open once, over the tab shown, whichever it is; one asked for in a tab that does not show
    /// asks for nothing.
    @Test(arguments: DashboardTab.allCases)
    func theWindowsOpenOnceOverTheTabShown(tab: DashboardTab) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        _ = try await pagesInEveryTab(in: app, showing: tab)
        for shown in DashboardTab.allCases + [tab] {                                    // every tab's stack is there
            app.cover.tab = shown
            try await app.wait("\(shown)") { app.rests && app.control(page(shown)) != nil }
        }
        let other = try #require(DashboardTab.allCases.first { $0 != tab })
        app.cover.places[other].quickSort = QuickSortFlow(store: app.store)
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.windows.isEmpty && !app.cover.windows.areOpen, "a tab that does not show asks for nothing")
        app.cover.places[other].quickSort = nil

        app.cover.place.quickSort = QuickSortFlow(store: app.store)
        try await app.wait("the quick sort") { app.windows.count == 1 && app.rests }
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.windows.count == 1)
        app.window.rootViewController?.dismiss(animated: true)
        try await app.wait("its end") { app.windows.isEmpty && !app.cover.windows.areOpen }
        #expect(app.cover.place.quickSort == nil)
    }

    /// A category renamed: the pages and the selection of a tab that does not show follow it.
    @Test func aRenamedCategoryFollowsInATabThatDoesNotShow() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let groceries = DashboardRoute(category: "Groceries", side: .expenses, month: "2025-09", categoryID: "groceries")
        app.cover.places.history.path = [groceries]
        let payment = try #require(app.store.transactions(category: "Groceries", month: "2025-09", side: .expenses).first?.transaction)
        app.cover.places.history.selection = PaymentSelection(route: groceries, ids: [payment.id])
        app.cover.tab = .search
        try await app.wait("Search") { app.rests }
        try await app.phone.rename("groceries", to: "Fiktiv Vorrat")
        await app.store.reloadAfterTransactionChange()
        try await app.wait("the page follows") { app.cover.places.history.path.last?.category == "Fiktiv Vorrat" }
        #expect(app.cover.places.history.selection?.route == app.cover.places.history.path.last, "the selection follows its list")
        #expect(app.cover.places.history.selection?.ids == [payment.id])
        app.cover.places.history.selection = nil                                        // its header names the list again
        app.cover.tab = .history
        try await app.wait("the renamed page") { app.rests && app.control("Fiktiv Vorrat") != nil }
    }

    /// Payments an import edit took away leave the selection of a tab that does not show.
    @Test func paymentsAnImportEditRemovedLeaveASelectionInATabThatDoesNotShow() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let kiosk = ImportAttempt(file: PhoneTest.vrBank([("12.09.2025", "NIMBO Supermarkt GmbH", "NIMBO Kiosk", -300)]))
        _ = try await app.phone.importFiles(attempts: [kiosk])
        await app.store.reloadAfterImport()
        let groceries = DashboardRoute(category: "Groceries", side: .expenses, month: "2025-09", categoryID: "groceries")
        let rows = app.store.transactions(category: "Groceries", month: "2025-09", side: .expenses).map(\.transaction)
        let ids = Set(rows.map(\.id))
        let kept = try #require(rows.first { $0.amount == -60 }?.id)
        #expect(ids.count == 2 && rows.contains { $0.amount == -3 })
        app.cover.places.history.path = [groceries]
        app.cover.places.history.selection = PaymentSelection(route: groceries, ids: ids)
        try await app.wait("the dashboard") { app.rests }
        try await app.phone.deleteImport(kiosk.id, plan: app.phone.deletionPlan(kiosk.id))
        await app.store.reloadAfterTransactionChange()
        try await app.wait("the removed payment leaves the selection") { app.cover.places.history.selection?.ids.count == 1 }
        #expect(app.cover.places.history.selection?.ids == [kept], "the payment of the import kept stays selected")
    }

    /// Payments of an import left out leave the selection of a tab that does not show, as deleting takes them, and do
    /// not come back ticked when the import is included again.
    @Test func paymentsOfAnImportLeftOutLeaveASelectionAndComeBackUnticked() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let kiosk = ImportAttempt(file: PhoneTest.vrBank([("12.09.2025", "NIMBO Supermarkt GmbH", "NIMBO Kiosk", -300)]))
        _ = try await app.phone.importFiles(attempts: [kiosk])
        await app.store.reloadAfterImport()
        let groceries = DashboardRoute(category: "Groceries", side: .expenses, month: "2025-09", categoryID: "groceries")
        let rows = app.store.transactions(category: "Groceries", month: "2025-09", side: .expenses).map(\.transaction)
        let ids = Set(rows.map(\.id))
        let kept = try #require(rows.first { $0.amount == -60 }?.id)
        #expect(ids.count == 2)
        app.cover.places.history.path = [groceries]
        app.cover.places.history.selection = PaymentSelection(route: groceries, ids: ids)
        try await app.wait("the dashboard") { app.rests }
        try await app.phone.setImportLeftOut(kiosk.id, to: true)
        await app.store.reloadAfterTransactionChange()
        try await app.wait("the import's payment leaves the selection") { app.cover.places.history.selection?.ids.count == 1 }
        #expect(app.cover.places.history.selection?.ids == [kept])
        try await app.phone.setImportLeftOut(kiosk.id, to: false)
        await app.store.reloadAfterTransactionChange()
        try await app.wait("the import back") { app.store.transactions(category: "Groceries", month: "2025-09", side: .expenses).count == 2 }
        #expect(app.cover.places.history.selection?.ids == [kept], "it comes back unticked")
    }

    /// Settings' "Delete all data" asks first, in the alert as shown: Cancel and an alert closed without an answer leave
    /// every payment; only Delete deletes.
    @Test func settingsDeleteAllDataDeletesOnlyOnDelete() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let payments = try #require(app.store.dashboard?.transactions.count)
        #expect(payments > 0)
        app.cover.showsSettings = true
        try await app.wait("Settings") { app.windows.count == 1 && app.rests && app.control("Delete all data") != nil }
        try await app.tap("Delete all data")
        try await app.wait("the question") { app.windows.last is UIAlertController && app.rests }
        try await app.tap("Cancel")
        try await app.wait("the question closed") { app.windows.count == 1 && app.rests }
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.store.dashboard?.transactions.count == payments, "Cancel leaves every payment")
        try await app.tap("Delete all data")
        try await app.wait("the question again") { app.windows.last is UIAlertController && app.rests }
        app.windows.last?.presentingViewController?.dismiss(animated: false)            // closed without an answer
        try await app.wait("the question closed") { app.windows.count == 1 && app.rests }
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.store.dashboard?.transactions.count == payments, "closing it leaves every payment")
        try await app.tap("Delete all data")
        try await app.wait("the question a third time") { app.windows.last is UIAlertController && app.rests }
        try await app.tap("Delete")
        // The dashboard goes before the store is deleted: wait for the store opened again, then read it.
        try await app.wait("the data deleted") {
            app.models.holder.phone.map { $0 !== app.phone } == true && app.store.dashboard?.transactions.isEmpty == true
        }
        let reopened = try #require(app.models.holder.phone)
        #expect(try await reopened.ledger.allStoredPayments().isEmpty, "the store holds no payment")
    }

    /// The lock screen's "Forgot the code?" asks first, in the alert as shown: Cancel and an alert closed without an
    /// answer leave every payment and the code; only "Delete Aresium data" deletes them.
    @Test func forgotTheCodeDeletesOnlyOnDelete() async throws {
        let app = try await ShownApp(code: "123456")
        defer { app.close() }
        #expect(app.lock.isLocked)
        let payments = try #require(app.store.dashboard?.transactions.count)
        app.looksAtLock = true
        try await app.tap("Forgot the code?")
        try await app.wait("the question") { app.windows.last is UIAlertController && app.rests }
        try await app.tap("Cancel")
        try await app.wait("the question closed") { app.windows.isEmpty && app.rests }
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.lock.isLocked && app.lock.hasCode && app.store.dashboard?.transactions.count == payments, "Cancel")
        try await app.tap("Forgot the code?")
        try await app.wait("the question again") { app.windows.last is UIAlertController && app.rests }
        app.windows.last?.presentingViewController?.dismiss(animated: false)            // closed without an answer
        try await app.wait("the question closed") { app.windows.isEmpty && app.rests }
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.lock.isLocked && app.lock.hasCode && app.store.dashboard?.transactions.count == payments, "closed")
        try await app.tap("Forgot the code?")
        try await app.wait("the question a third time") { app.windows.last is UIAlertController && app.rests }
        try await app.tap("Delete Aresium data")
        try await app.wait("the data and the code deleted") {
            !app.lock.hasCode && (app.store.dashboard?.transactions.isEmpty ?? true)
        }
    }

    /// A name renamed from one tab's page follows on the name's pages in the other tabs.
    @Test func aRenamedNameFollowsInTheTabsThatDoNotShow() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        app.cover.places.month.path = [try name(in: app, month: "2025-09")]
        app.cover.places.history.path = [try name(in: app), try name(in: app, month: "2025-10")]
        app.cover.places.search.path = [try name(in: app)]
        try await app.wait("the name's month") { app.rests && row("60.00", in: app) != nil }
        _ = row("60.00", in: app)?.accessibilityActivate()
        try await app.tap("Rename")
        try await app.type("Corner shop")
        try await app.tap("Save")
        try await app.tap("All 2")
        try await app.wait("the saved name") { app.store.dashboard?.transactions.contains { $0.place == "Corner shop" } == true }
        try await app.tap("Done")
        try await app.wait("every page of the name follows") {
            app.windows.isEmpty && DashboardTab.allCases.allSatisfy { tab in
                app.cover.places[tab].path.allSatisfy { $0.name?.title == "Corner shop" }
            }
        }
        #expect(app.cover.places.history.path.map(\.month) == [nil, "2025-10"] && app.cover.places.month.path.count == 1)
    }

    /// A name renamed from a category's list (the whole shop, or the payment alone) reaches the name's pages in the tabs that
    /// do not show: they show the name the payments go by now, and a month left without payments of the name goes.
    @Test(arguments: [true, false])
    func aNameRenamedFromACategoryListFollowsInEveryTab(all: Bool) async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let groceries = DashboardRoute(category: "Groceries", side: .expenses, month: "2025-09", categoryID: "groceries")
        app.cover.places.month.path = [groceries]
        app.cover.places.history.path = [try name(in: app), try name(in: app, month: "2025-09")]
        app.cover.places.search.path = [try name(in: app)]
        try await app.wait("the category's list") { app.rests && app.control(nimboRow) != nil }
        try await app.tap(nimboRow)
        try await app.tap("Rename")
        try await app.type("Corner shop")
        try await app.tap("Save")
        try await app.tap(all ? "All 2" : "Only this one")
        try await app.wait("the saved name") { app.store.dashboard?.transactions.contains { $0.place == "Corner shop" } == true }
        try await app.tap("Done")
        let key = try #require(app.store.dashboard?.transactions.first { $0.place == "Corner shop" }?.nameKey)
        let corner = PaymentNameRoute(key: key, title: "Corner shop")
        let history = all ? [DashboardRoute(name: corner), DashboardRoute(name: corner, month: "2025-09")] : [try name(in: app)]
        let search = all ? [DashboardRoute(name: corner)] : [try name(in: app)]
        try await app.wait("the name's pages follow") {
            app.windows.isEmpty && app.cover.places.history.path == history && app.cover.places.search.path == search
        }
        #expect(app.cover.places.month.path == [groceries] && app.cover.tab == .month)
        app.cover.tab = .search
        try await app.wait("Search's page") { app.rests && app.control(all ? "Corner shop" : nimboRow) != nil }
        #expect(app.control("No payments with this name any more.") == nil)
    }

    /// The last import deleted: the first screen comes on Month with no page of the data before in any tab, and the next
    /// import brings none of them back.
    @Test func theFirstScreenLeavesNoPageInAnyTab() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        _ = try await pagesInEveryTab(in: app, showing: .history)
        for record in try await app.phone.export().imports {
            try await app.phone.deleteImport(record.id, plan: app.phone.deletionPlan(record.id))
        }
        await app.store.reloadAfterTransactionChange()
        try await app.wait("the first screen") {
            app.rests && app.cover.tab == .month && DashboardTab.allCases.allSatisfy { app.cover.places[$0].path.isEmpty }
        }
        _ = try await app.phone.importFiles([PhoneTest.vrBank(ShownApp.payments)])
        await app.store.reloadAfterImport()
        try await app.wait("the dashboard") { app.rests && app.store.dashboard?.transactions.isEmpty == false }
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.cover.tab == .month)
        for each in DashboardTab.allCases { #expect(app.cover.places[each].path.isEmpty, "\(each)") }
    }

    @Test func firstRunResetsTheTabsAndMonthBeforeTheNextImport() async throws {
        let app = try await ShownApp(arguments: ["-redesignLook"], defaults: PhoneTest.defaults())
        defer { app.close() }
        try await app.wait("Month's initial root") { app.rests && app.control("Turn Wine on") != nil }
        _ = try await pagesInEveryTab(in: app, showing: .history)
        let imports = try await app.phone.export().imports
        app.store.showCurrent(month: "2025-09")
        #expect(app.store.currentMonth?.key == "2025-09")

        for record in imports {
            try await app.phone.deleteImport(record.id, plan: app.phone.deletionPlan(record.id))
        }
        await app.store.reloadAfterTransactionChange()
        try await app.wait("First run") { app.rests && app.identifiers("lookAround").contains("lookAround") }
        #expect(app.cover.tab == .month)
        for tab in DashboardTab.allCases { #expect(app.cover.places[tab].path.isEmpty, "\(tab)") }

        _ = try await app.phone.importFiles([PhoneTest.vrBank(ShownApp.payments)])
        await app.store.reloadAfterImport()
        #expect(app.cover.tab == .month)
        for tab in DashboardTab.allCases { #expect(app.cover.places[tab].path.isEmpty, "\(tab)") }
        #expect(app.store.currentMonth?.key == "2025-10")
        try await app.wait("Month's root") { app.rests && app.control("Turn Wine on") != nil }
    }

    /// The import's result stands once over every tab, above the tab bar: the same card, still typed into, as another tab
    /// is chosen.
    @Test func theImportResultStandsOnceOverEveryTab() async throws {
        let app = try await ShownApp()
        defer { app.close() }
        let card = try #require(app.models.outbox.card(for: [BankFormatTests.format]))
        app.models.imports.show("3 new · 0 already there", success: true, share: card)
        try await app.wait("the card") { app.rests && app.field != nil }
        let field = try #require(app.field)
        field.becomeFirstResponder()
        field.insertText("Fiktivbank")
        for tab in [DashboardTab.history, .month, .history] {
            app.cover.tab = tab
            try await app.wait("\(tab)") { app.rests }
            #expect(field.window != nil && field.isFirstResponder && field.text == "Fiktivbank", "the same card in \(tab)")
            #expect(app.controls("Help Aresium learn your bank").count == 1, "once in \(tab)")
        }
        field.resignFirstResponder()
        try await Task.sleep(for: .milliseconds(500))                                   // the keyboard goes
        func tabBar(_ view: UIView) -> UITabBar? { view as? UITabBar ?? view.subviews.lazy.compactMap(tabBar).first }
        let bar = try #require(tabBar(app.window))
        #expect(field.convert(field.bounds, to: nil).maxY < bar.convert(bar.bounds, to: nil).minY, "above the tab bar")
    }
}
