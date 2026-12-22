import Foundation
import Observation
import Testing
@testable import Aresium

/// Looks at the numbers, the currency they are written in and the widgets' file at every publish and change, and says
/// where they do not belong together.
@MainActor
private final class ShownWatch {
    let files: WidgetSnapshotStore
    private(set) var publisher: WidgetSnapshotPublisher
    private weak var store: DashboardStore?
    /// Every pair of currency and spending that was on the screens, in order.
    private(set) var seen: [String] = []
    private(set) var widgetWrites = 0
    /// While the widgets' folder can't be written, their file may be an older one.
    var folderIsClosed = false

    init(gate: WidgetGate = WidgetGate(allowsAmounts: true)) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "home-change-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.folder = folder
        files = WidgetSnapshotStore(directory: folder)
        publisher = WidgetSnapshotPublisher(store: files, gate: gate, reloadTimelines: {})
        publisher.reloadTimelines = { [weak self] in
            self?.widgetWrites += 1
            self?.check("a write to the widgets")
        }
    }

    let folder: URL

    func watch(_ store: DashboardStore) {
        self.store = store
        observe()
    }

    private func observe() {
        withObservationTracking { _ = store?.dashboard?.total.expense } onChange: { [weak self] in
            // After the turn that changed it.
            Task { @MainActor in
                self?.check("a change")
                self?.observe()
            }
        }
    }

    /// The numbers' own currency is the shown one, and the widgets have these numbers or none.
    func check(_ place: String) {
        guard let store else { return }
        let shown = store.dashboard
        if let shown {
            let line = "\(shown.homeCurrency.code) \(shown.total.expense)"
            if seen.last != line { seen.append(line) }
            #expect(shown.homeCurrency == HomeCurrency.current,
                    "\(place): numbers in \(shown.homeCurrency.code) are written in \(HomeCurrency.current.code)")
        }
        if !folderIsClosed, let widget = files.load() {
            #expect(widget == shown.flatMap { WidgetSnapshot(dashboard: $0) },
                    "\(place): the widgets have \(widget.expense), the app \(shown.map { "\($0.total.expense)" } ?? "nothing")")
        }
    }

    func remove() { LockTest.remove(folder) }
}

/// Numbers and the currency they are written in change together, whatever goes wrong on the way.
@MainActor
@Suite(.serialized)
struct HomeCurrencyChangeTests {
    private typealias T = HomeTest

    private struct Shown {
        let phone: PhoneBackend
        let store: DashboardStore
        let work: PhoneWork
        let watch: ShownWatch
    }

    /// With pounds proposed and a shown currency of its own.
    private func inPounds(_ body: () async throws -> Void) async throws {
        try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) {
            try await T.open { try await body() }
        }
    }

    private static let rows = [T.row("pounds"), T.row("euros", "EUR", amount: "-30.00"), T.row("dollars", "USD", amount: "-40.00")]

    /// A store in euros, on the screens: 30 euros spent beside 20 pounds and 40 dollars.
    private func shown(gate: WidgetGate = WidgetGate(allowsAmounts: true)) async throws -> Shown {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        _ = try await phone.ledger.add(T.file(Self.rows), account: T.account, fileName: "fictional.csv", home: .euro)
        try await phone.refresh()
        let watch = try ShownWatch(gate: gate)
        let store = DashboardStore(phone: phone, widgetPublisher: watch.publisher)
        watch.watch(store)
        await store.reload()
        #expect(store.error == nil && store.dashboard?.total.expense == 30 && HomeCurrency.current == .euro,
                "before: \(store.error ?? "") \(HomeCurrency.current.code)")
        return Shown(phone: phone, store: store, work: PhoneWork(phone), watch: watch)
    }

    /// No numbers anywhere, an error, and what is typed next is in `home`, which is saved.
    private func expectNothing(_ s: Shown, in home: HomeCurrency, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        #expect(s.store.dashboard == nil, "numbers in \(s.store.dashboard?.homeCurrency.code ?? "")", sourceLocation: sourceLocation)
        #expect(s.store.error != nil, "no error is shown", sourceLocation: sourceLocation)
        #expect(HomeCurrency.current == home, "typed next: \(HomeCurrency.current.code)", sourceLocation: sourceLocation)
        #expect(try await s.phone.ledger.homeCurrency() == home, sourceLocation: sourceLocation)
        #expect(s.watch.files.load() == nil, "the widgets still have numbers", sourceLocation: sourceLocation)
        #expect(!s.store.isLoading, sourceLocation: sourceLocation)
    }

    private func expect(_ expense: Double, in home: HomeCurrency, _ s: Shown, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(s.store.error == nil, "\(s.store.error ?? "")", sourceLocation: sourceLocation)
        #expect(s.store.dashboard?.homeCurrency == home && s.store.dashboard?.total.expense == expense,
                "\(s.store.dashboard.map { "\($0.homeCurrency.code) \($0.total.expense)" } ?? "no numbers")", sourceLocation: sourceLocation)
        #expect(HomeCurrency.current == home, "written in \(HomeCurrency.current.code)", sourceLocation: sourceLocation)
        s.watch.check("at the end")
    }

    // MARK: a change that works

    @Test func theNumbersAndTheirCurrencyChangeTogether() async throws {
        try await inPounds {
            let s = try await shown()
            defer { s.watch.remove() }
            s.phone.beforeSort = { Issue.record("a sort ran") }
            try await s.store.changeHome(to: T.pounds)
            expect(20, in: T.pounds, s)
            #expect(s.watch.files.load()?.expense == 20)
            let revision = s.store.revision, writes = s.watch.widgetWrites
            try await s.store.changeHome(to: T.pounds)
            #expect(s.store.revision == revision && s.watch.widgetWrites == writes, "the same currency again does nothing")
            try await s.store.changeHome(to: .euro)
            expect(30, in: .euro, s)
            await Task.yield()
            #expect(s.watch.seen == ["EUR 30.0", "GBP 20.0", "EUR 30.0"], "\(s.watch.seen)")
        }
    }

    @Test func aReloadFromBeforeTheChangeIsNotShown() async throws {
        try await inPounds {
            let s = try await shown()
            defer { s.watch.remove() }
            let gate = TestSuspension()
            var held = false
            s.store.beforePublish = { built in
                guard !held else { return }
                held = true
                #expect(built.homeCurrency == .euro)
                try? await gate.sleep()
            }
            let old = Task { await s.store.reload() }
            await gate.entered()
            try await s.store.changeHome(to: T.pounds)
            expect(20, in: T.pounds, s)
            gate.release()
            await old.value
            expect(20, in: T.pounds, s)
            #expect(s.watch.files.load()?.expense == 20)
        }
    }

    // MARK: one that does not

    @Test func aChangeThatIsNotSavedChangesNothing() async throws {
        try await inPounds {
            let s = try await shown()
            defer { s.watch.remove() }
            let revision = s.store.revision, writes = s.watch.widgetWrites
            await s.phone.ledger.failNextSaveForTesting()
            await #expect(throws: (any Error).self) { try await s.store.changeHome(to: T.pounds) }
            expect(30, in: .euro, s)
            #expect(s.store.revision == revision && s.watch.widgetWrites == writes && s.watch.files.load()?.expense == 30)
            #expect(try await s.phone.ledger.homeCurrency() == .euro)
        }
    }

    enum Trouble: CaseIterable { case failed, cancelledWhileBuilding, cancelledBeforeShowing, everyTryOvertaken }

    @Test(arguments: Trouble.allCases) func aRebuildThatDoesNotComeThroughLeavesNoNumbers(trouble: Trouble) async throws {
        try await inPounds {
            let s = try await shown()
            defer { s.watch.remove() }
            var tries = 0
            switch trouble {
            case .failed: s.work.intercept[.dashboard] = { throw PhoneWork.Failure() }
            case .cancelledWhileBuilding:
                s.work.intercept[.dashboard] = {
                    withUnsafeCurrentTask { $0?.cancel() }
                    try Task.checkCancellation()
                }
            case .cancelledBeforeShowing: s.store.beforePublish = { _ in withUnsafeCurrentTask { $0?.cancel() } }
            case .everyTryOvertaken:
                s.store.beforePublish = { _ in
                    tries += 1
                    do { try await s.phone.ledger.choose(["rent", "salary", "cash", "other"][tries - 1]) }
                    catch { Issue.record("choose: \(error)") }
                }
            }
            let change = Task { try await s.store.changeHome(to: T.pounds) }
            try await change.value
            try await expectNothing(s, in: T.pounds)
            if trouble == .everyTryOvertaken { #expect(tries == 3, "\(tries) tries") }
            s.store.beforePublish = nil
            // The next reload repairs the rest.
            await s.store.refreshOnForeground()
            expect(20, in: T.pounds, s)
            #expect(s.watch.files.load()?.expense == 20)
        }
    }

    @Test func aLockedAppPublishesNothing() async throws {
        try await inPounds {
            let gate = WidgetGate()
            let s = try await shown(gate: gate)
            defer { s.watch.remove() }
            #expect(!s.watch.files.hasSnapshotFile)
            try await s.store.changeHome(to: T.pounds)
            expect(20, in: T.pounds, s)
            #expect(!gate.allowsAmounts && !s.watch.files.hasSnapshotFile, "the widgets got numbers while the app is locked")
            // Unlocked: the numbers shown now.
            try s.watch.publisher.allowAmounts()
            #expect(s.watch.files.load()?.expense == 20)
        }
    }

    @Test func dataDeletedMeanwhileStaysAway() async throws {
        try await inPounds {
            let s = try await shown()
            defer { s.watch.remove() }
            let gate = TestSuspension()
            s.store.beforePublish = { _ in try? await gate.sleep() }
            let change = Task { try await s.store.changeHome(to: T.dollars) }
            await gate.entered()
            #expect(s.store.dashboard == nil && HomeCurrency.current == T.dollars)
            s.store.use(nil)
            #expect(HomeCurrency.current == T.pounds, "without a store, what is proposed")
            gate.release()
            try await change.value
            #expect(s.store.dashboard == nil && s.store.error == nil && HomeCurrency.current == T.pounds,
                    "\(s.store.error ?? "") \(HomeCurrency.current.code)")
            #expect(s.watch.files.load() == nil)
            // The other way to an empty app.
            await #expect(throws: BatchChangeError.self) { try await s.store.changeHome(to: .euro) }
            s.store.clear()
            #expect(HomeCurrency.current == T.pounds)
        }
    }

    @Test func numbersThatCannotBeTakenFromTheWidgetsAreTakenLater() async throws {
        try await inPounds {
            let s = try await shown()
            defer { s.watch.remove() }
            #expect(s.watch.files.load()?.expense == 30)
            // Nothing in the folder can be removed or written, and the rebuild fails too.
            s.watch.folderIsClosed = true
            try LockTest.chmod(s.watch.folder, 0o555)
            s.work.intercept[.dashboard] = { throw PhoneWork.Failure() }
            try await s.store.changeHome(to: T.pounds)
            #expect(s.store.dashboard == nil && s.store.error != nil && HomeCurrency.current == T.pounds)
            #expect(s.watch.files.load()?.expense == 30, "the folder can't be written, so the file is still there")
            try LockTest.chmod(s.watch.folder, 0o755)
            // The next reload fails as well, but takes the old numbers away first.
            s.work.intercept[.dashboard] = { throw PhoneWork.Failure() }
            await s.store.reload()
            #expect(s.watch.files.load() == nil, "euros stayed on the widgets of an app in pounds")
            s.watch.folderIsClosed = false
            await s.store.reload()
            expect(20, in: T.pounds, s)
            #expect(s.watch.files.load()?.expense == 20)
        }
    }

    // MARK: a store beside the person's own

    @Test func anotherStoreNeverChangesTheShownCurrency() async throws {
        try await inPounds {
            let s = try await shown()
            defer { s.watch.remove() }
            try await s.store.changeHome(to: T.pounds)
            let writes = s.watch.widgetWrites
            let parent = PhoneTest.storage().root
            defer { try? FileManager.default.removeItem(at: parent) }
            var tour: TourModel?
            var home: HomeCurrency?
            let model = TourModel(layout: .numbers) {
                tour?.end()                                         // left while its store is being filled
                return try await T.open("DE") {
                    let world = try await TourWorld.make(in: parent, now: try #require(ReceiptDay.date("2025-10-28")),
                                                         makeEngine: { try PhoneTest.engine() })
                    home = world.dashboard.dashboard?.homeCurrency
                    return world
                }
            }
            tour = model
            await model.start()
            #expect(model.phase == .ended && home == .euro, "\(model.phase), the tour's: \(home?.code ?? "none")")
            expect(20, in: T.pounds, s)
            #expect(s.watch.widgetWrites == writes && s.watch.files.load()?.expense == 20, "the person's widgets changed")

            try await T.open("US") {
                let other = DashboardStore(phone: try await PhoneCountingTests.backend(engine: s.phone.engine), showsCurrency: false)
                await other.reload()
                #expect(other.dashboard?.homeCurrency == T.dollars && HomeCurrency.current == T.pounds, "\(other.error ?? "")")
                await other.homeSettled()
                other.clear()
                other.use(nil)
                #expect(HomeCurrency.current == T.pounds)
            }
        }
    }

    // MARK: a store that opens, a restore and a first import

    private func holder(for phone: PhoneBackend, watch: ShownWatch) -> PhoneStoreHolder {
        let dashboard = DashboardStore(widgetPublisher: watch.publisher)
        watch.watch(dashboard)
        return PhoneStoreHolder(dashboard: dashboard, defaults: PhoneTest.defaults(), storage: PhoneTest.storage(),
                                openStore: { _ in phone.ledger }, makeEngine: { phone.engine })
    }

    @Test func anOpeningStoreShowsItsOwnCurrencyBeforeItsNumbers() async throws {
        try await inPounds {
            for (home, expected) in [(T.dollars, T.dollars), (nil, T.pounds)] as [(HomeCurrency?, HomeCurrency)] {
                let phone = try await PhoneCountingTests.backend()
                if let home { _ = try await phone.ledger.setHomeCurrency(home) }
                let watch = try ShownWatch()
                defer { watch.remove() }
                let holder = holder(for: phone, watch: watch)
                holder.configureOpeningBackend = { opening in
                    opening.beforeWork = { if $0 == .dashboard { throw PhoneWork.Failure() } }
                }
                await holder.start()
                #expect(holder.state == .open && holder.dashboard.dashboard == nil, "\(holder.state)")
                #expect(HomeCurrency.current == expected, "\(HomeCurrency.current.code) before the numbers")
            }
        }
    }

    enum After: CaseIterable { case failed, cancelled }

    @Test(arguments: After.allCases) func aRestoreInAnotherCurrencyNeverShowsTheOldNumbers(after: After) async throws {
        try await inPounds {
            let source = try await PhoneCountingTests.backend()
            _ = try await source.ledger.add(T.file(Self.rows), account: T.account, fileName: "fictional.csv", home: .euro)
            let backup = try await source.export()
            #expect(backup.homeCurrency == "EUR")

            // An empty store in the proposed pounds is on the screens.
            let watch = try ShownWatch()
            defer { watch.remove() }
            let holder = holder(for: try await PhoneCountingTests.backend(engine: source.engine), watch: watch)
            await holder.start()
            let phone = try #require(holder.phone)
            #expect(holder.dashboard.dashboard?.homeCurrency == T.pounds && HomeCurrency.current == T.pounds)

            let folder = PhoneTest.storage().root
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let file = folder.appending(path: backup.fileName)
            try backup.encoded().write(to: file)
            let work = PhoneWork(phone)
            switch after {
            case .failed:
                work.intercept[.restoreRefresh] = {
                    work.intercept[.restoreRefresh] = { throw PhoneWork.Failure() }
                    throw PhoneWork.Failure()
                }
                work.intercept[.dashboard] = { throw PhoneWork.Failure() }
            case .cancelled: work.intercept[.restoreRefresh] = { withUnsafeCurrentTask { $0?.cancel() } }
            }
            let data = PhoneDataModel(holder: holder)
            await Task { await data.restore(from: file) }.value

            #expect(data.problem != nil, "nothing said that the numbers are missing")
            #expect(try await phone.ledger.payments().count == 3, "the backup is there")
            let s = Shown(phone: phone, store: holder.dashboard, work: work, watch: watch)
            try await expectNothing(s, in: .euro)
            try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 5, date: T.day, what: "Fictional kiosk"))
            #expect(try await phone.ledger.homeCurrency() == .euro)
            await holder.dashboard.reload()
            expect(35, in: .euro, s)
        }
    }

    @Test(arguments: After.allCases) func aFirstImportInAnotherCurrencyNeverShowsTheOldNumbers(after: After) async throws {
        try await inPounds {
            let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
            let watch = try ShownWatch()
            defer { watch.remove() }
            let store = DashboardStore(widgetPublisher: watch.publisher)
            watch.watch(store)
            store.use(phone, home: try await phone.ledger.homeCurrency())
            await store.reload()
            #expect(store.dashboard?.homeCurrency == T.pounds && HomeCurrency.current == T.pounds)
            let work = PhoneWork(phone)
            // The person's file is in dollars, and its currency is taken: the first payments decide it.
            work.intercept[.importFiles] = {
                let added = try await phone.ledger.add(T.file(Self.rows), account: T.account, fileName: "dollars.csv", home: T.dollars)
                #expect(added.firstHome == T.dollars)
            }
            switch after {
            case .failed: work.intercept[.dashboard] = { throw PhoneWork.Failure() }
            // The background time ran out after the file was saved.
            case .cancelled: phone.beforeSort = { throw CancellationError() }
            }
            if after == .cancelled { work.intercept[.dashboard] = { throw CancellationError() } }
            let imports = ImportStore(dashboard: store, background: PhoneActivity())
            imports.debugImport([PhoneTest.vrBank([("02.10.2025", "Fictional Kiosk", "Purchase", -500)])])
            await imports.importAndWait()

            #expect(try await phone.ledger.payments().count == 4, "both files are saved")
            let s = Shown(phone: phone, store: store, work: work, watch: watch)
            try await expectNothing(s, in: T.dollars)
            phone.beforeSort = nil
            await store.reload()
            expect(40, in: T.dollars, s)
            #expect(watch.files.load()?.expense == 40)
        }
    }

    /// A payment added to a store that has its currency: the numbers stay up until the new ones are there.
    @Test func aLaterImportKeepsTheNumbersUp() async throws {
        try await inPounds {
            let s = try await shown()
            defer { s.watch.remove() }
            _ = try await s.phone.ledger.add(T.file([T.row("more", "EUR", name: "Fictional Kiosk", day: "2025-10-12", amount: "-4.00")]),
                                             account: T.account, fileName: "more.csv", home: T.dollars)
            await s.store.homeSettled()
            #expect(s.store.dashboard?.total.expense == 30 && s.watch.files.load()?.expense == 30 && !s.store.awaitsRebuild)
            await s.store.reloadAfterImport()
            expect(34, in: .euro, s)
        }
    }
}
