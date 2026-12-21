import Foundation
import Observation
import Testing
import UIKit
@testable import Aresium

@MainActor
@Suite(.serialized)
struct LockDesignOutsideTests {
    private let code = "246810"
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let files = FileManager.default

    private struct Unavailable: Error {}

    private final class Storage: LockStorage {
        var state: LockState?
        var readFails = false
        var saveFails = false
        var deleteFails = false
        var reads = 0
        var saves = 0
        var deletes = 0
        var onSave: (() -> Void)?
        var onDelete: (() -> Void)?

        init(_ state: LockState? = nil) { self.state = state }

        func read() throws -> LockState? {
            reads += 1
            if readFails { throw Unavailable() }
            return state
        }

        func save(_ state: LockState) throws {
            saves += 1
            onSave?()
            if saveFails { throw Unavailable() }
            self.state = state
        }

        func delete() throws {
            deletes += 1
            onDelete?()
            if deleteFails { throw Unavailable() }
            state = nil
        }
    }

    private final class FaceID: LockAuthenticator {
        let biometry: Biometry = .faceID
        let started = TestSignal()
        private let answer: LockAuthResult
        private let suspended: Bool
        private var pending: CheckedContinuation<LockAuthResult, Never>?
        private(set) var calls = 0

        init(_ answer: LockAuthResult = .success, suspended: Bool = false) {
            self.answer = answer
            self.suspended = suspended
        }

        func canEvaluate(_ policy: LockPolicy) -> Bool { true }
        func availability() async -> LockAvailability {
            LockAvailability(biometry: .faceID, canUseFaceID: true)
        }

        func authenticate(_ policy: LockPolicy, reason: String) async -> LockAuthResult {
            calls += 1
            guard suspended else { return answer }
            return await withCheckedContinuation { continuation in
                pending = continuation
                started.send()
            }
        }

        func finish() {
            pending?.resume(returning: answer)
            pending = nil
        }
    }

    private struct Widgets {
        let directory: URL
        let store: WidgetSnapshotStore
        let gate = WidgetGate()
        var flag: URL { directory.appending(path: "widget-locked.json") }
        var snapshot: URL { directory.appending(path: "widget-snapshot.json") }
        var publisher: WidgetSnapshotPublisher {
            WidgetSnapshotPublisher(store: store, gate: gate, reloadTimelines: {})
        }

        init(_ directory: URL) {
            self.directory = directory
            store = WidgetSnapshotStore(directory: directory)
        }
    }

    private func temporaryDirectory() throws -> URL {
        let root = files.temporaryDirectory.appending(path: "lock-outside-\(UUID().uuidString)")
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        return root
    }

    private func makeLock(_ storage: any LockStorage, marker: LockInstallMarker? = nil,
                          auth: FaceID = FaceID(), widgets: Widgets? = nil) -> AppLock {
        AppLock(storage: storage, marker: marker, authenticator: auth,
                widget: widgets?.publisher, rounds: 1_000, now: { now })
    }

    private func coded(faceID: Bool = false, rounds: Int = 1_000) -> LockState {
        LockState(faceID: faceID, code: LockCodeHash.make(code, rounds: rounds))
    }

    private func setPermissions(_ mode: Int, on path: URL) throws {
        try files.setAttributes([.posixPermissions: mode], ofItemAtPath: path.path)
    }

    private func writeLegacySnapshot(to url: URL) throws {
        let snapshot = try #require(WidgetSnapshot(dashboard: Dashboard.sample()))
        var json: [String: Any] = [
            "monthKey": snapshot.monthKey,
            "monthLabel": snapshot.monthLabel,
            "daysInMonth": snapshot.daysInMonth,
            "dayExpenseRunning": snapshot.dayExpenseRunning,
            "expense": snapshot.expense,
            "categories": snapshot.categories.map {
                ["name": $0.name, "icon": $0.icon, "color": $0.color, "total": $0.total]
            },
            "phone": snapshot.phone
        ]
        json["newestTransactionDate"] = snapshot.newestTransactionDate
        json["income"] = snapshot.income
        json["result"] = snapshot.result
        try JSONSerialization.data(withJSONObject: json).write(to: url)
    }

    private func dashboardWithDifferentExpense(from dashboard: Dashboard) throws -> Dashboard {
        let data = try JSONEncoder().encode(dashboard)
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let month = try #require(dashboard.barMonths.last)
        var byMonth = try #require(json["byMonth"] as? [String: [String: Any]])
        let expense = try #require(dashboard.byMonth[month.key]).expense
        byMonth[month.key]?["expense"] = expense + 137
        json["byMonth"] = byMonth
        return try Dashboard.decode(JSONSerialization.data(withJSONObject: json))
    }

    @Test(arguments: [false, true])
    func enablingLockRequiresTheSnapshotToBeGone(deletionFails: Bool) async throws {
        let root = try temporaryDirectory()
        defer { try? files.removeItem(at: root) }
        let widgets = Widgets(root)
        let storage = Storage()
        let lock = makeLock(storage, widgets: widgets)
        try widgets.publisher.publish(Dashboard.sample())
        let before = try #require(widgets.store.shown().snapshot)
        storage.onSave = {
            #expect(widgets.store.shown().snapshot == nil)
            #expect(!widgets.store.hasSnapshotFile, "Delete the snapshot before saving the lock.")
        }

        if deletionFails { try setPermissions(0o555, on: root) }
        defer { try? setPermissions(0o700, on: root) }

        if deletionFails {
            await #expect(throws: (any Error).self) { try await lock.setCode(code) }
            #expect(storage.state == nil && storage.saves == 0)
            #expect(lock.knowledge == .off)
            #expect(widgets.store.shown().snapshot == before)
        } else {
            try await lock.setCode(code)
            #expect(lock.knowledge == .on && storage.state?.code != nil)
            #expect(widgets.store.shown().snapshot == nil)
            #expect(widgets.store.shownCategories().isEmpty)
        }
    }

    enum WidgetState: CaseIterable {
        case beforeLockRead, locked, unlockedWithLockOn, unreadable, unreadableWithStampedSnapshot,
             unreadableWithLegacySnapshot
    }

    enum Flag: CaseIterable {
        case missing, unlocked, damaged
    }

    private func writeFlag(_ flag: Flag, to widgets: Widgets) throws {
        switch flag {
        case .missing:
            if files.fileExists(atPath: widgets.flag.path) {
                try files.removeItem(at: widgets.flag)
            }
        case .unlocked:
            try Data("false".utf8).write(to: widgets.flag)
        case .damaged:
            try Data("damaged flag".utf8).write(to: widgets.flag)
        }
    }

    @Test(arguments: WidgetState.allCases, Flag.allCases)
    func publishingRequiresConfirmedNoLock(state: WidgetState, flag: Flag) async throws {
        let root = try temporaryDirectory()
        defer { try? files.removeItem(at: root) }
        let widgets = Widgets(root)
        let previous = try Dashboard.sample()
        let next = try dashboardWithDifferentExpense(from: previous)
        let nextSnapshot = try #require(WidgetSnapshot(dashboard: next))
        let previousSnapshot = try #require(WidgetSnapshot(dashboard: previous))
        try #require(nextSnapshot.expense != previousSnapshot.expense)
        let storage = Storage()
        var expected: WidgetSnapshot?
        var expectedCategories: [String] = []
        let cleanupFails = state == .unreadableWithStampedSnapshot || state == .unreadableWithLegacySnapshot

        if state == .unreadableWithStampedSnapshot {
            let open = makeLock(storage, widgets: widgets)
            try #require(open.knowledge == .off)
            try widgets.publisher.publish(previous)
            try #require(widgets.store.shown().snapshot == previousSnapshot)
            try #require(!widgets.store.shownCategories().isEmpty)
            if flag != .damaged {
                expected = previousSnapshot
                expectedCategories = widgets.store.shownCategories()
            }
        } else if state == .unreadableWithLegacySnapshot {
            try writeLegacySnapshot(to: widgets.snapshot)
        }
        defer { try? setPermissions(0o700, on: root) }

        if cleanupFails {
            try writeFlag(flag, to: widgets)
            try setPermissions(0o555, on: root)
        }
        switch state {
        case .beforeLockRead:
            break
        case .locked, .unlockedWithLockOn:
            storage.state = coded()
            let lock = makeLock(storage, widgets: widgets)
            #expect(lock.knowledge == .on && lock.isLocked)
            if state == .unlockedWithLockOn {
                #expect(await lock.enterCode(code) == .right)
                #expect(lock.knowledge == .on && !lock.isLocked)
            }
        case .unreadable, .unreadableWithStampedSnapshot, .unreadableWithLegacySnapshot:
            storage.readFails = true
            let lock = makeLock(storage, widgets: widgets)
            #expect(lock.knowledge == .unknown && lock.isLocked)
        }
        if !cleanupFails { try writeFlag(flag, to: widgets) }

        try? widgets.publisher.publish(next)
        #expect(widgets.store.shown().snapshot == expected)
        #expect(widgets.store.shownCategories() == expectedCategories)
        #expect(widgets.store.hasSnapshotFile == cleanupFails)
    }

    @Test func unstampedSnapshotWithFalseFlagShowsNoAmountsOrCategories() throws {
        let root = try temporaryDirectory()
        defer { try? files.removeItem(at: root) }
        let widgets = Widgets(root)
        try writeLegacySnapshot(to: widgets.snapshot)
        try writeFlag(.unlocked, to: widgets)

        try #require(!widgets.store.isLocked, "The fixture must represent a readable false flag.")
        let decoded = try #require(widgets.store.load(), "The old snapshot must still decode.")
        try #require(decoded.expense > 0 && !decoded.categories.isEmpty)
        #expect(widgets.store.shown().snapshot == nil)
        #expect(widgets.store.shownCategories().isEmpty)
    }

    enum Install: CaseIterable {
        case noRoot, localStore, oldAccount, markerLookupFails, rootLookupFails, rootCreatedBeforeRetry
    }

    @Test(arguments: Install.allCases)
    func reinstallDeletesTheLockOnlyWhenTheRootWasConfirmedAbsent(install: Install) async throws {
        let temporary = try temporaryDirectory()
        defer { try? files.removeItem(at: temporary) }
        let parent = temporary.appending(path: "Application Support")
        let root = parent.appending(path: "Aresium")
        if install == .rootLookupFails {
            try Data().write(to: parent)
        } else {
            try files.createDirectory(at: parent, withIntermediateDirectories: false)
        }
        let marker = LockInstallMarker(url: root.appending(path: LockInstallMarker.fileName))
        switch install {
        case .localStore, .oldAccount:
            let folder = root.appending(path: install == .localStore ? "local" : "fictional000001")
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("sample ledger".utf8).write(to: folder.appending(path: "ledger.store"))
        case .markerLookupFails:
            try Data().write(to: root)
        default:
            break
        }

        let original = coded(faceID: true)
        let storage = Storage(original)
        storage.readFails = install == .rootCreatedBeforeRetry
        let auth = FaceID()
        let lock = makeLock(storage, marker: marker, auth: auth)

        switch install {
        case .rootCreatedBeforeRetry:
            #expect(lock.knowledge == .unknown && lock.isLocked)
            try files.createDirectory(at: root, withIntermediateDirectories: false)
            storage.readFails = false
            lock.retryReadingSettings()
            #expect(lock.knowledge == .off && !lock.isLocked)
            #expect(storage.deletes == 1 && storage.state == nil)
        case .noRoot:
            #expect(lock.knowledge == .off && !lock.isLocked)
            #expect(storage.deletes == 1 && storage.state == nil)
        case .localStore, .oldAccount:
            #expect(lock.knowledge == .on && lock.isLocked && lock.hasCode)
            #expect(storage.deletes == 0 && storage.state == original)
            #expect(await lock.enterCode(code) == .right)
            #expect(!lock.isLocked)
        case .markerLookupFails, .rootLookupFails:
            #expect(lock.knowledge == .unknown && lock.isLocked)
            await lock.unlockWithBiometrics()
            #expect(await lock.enterCode(code) != .right)
            #expect(lock.isLocked && auth.calls == 0)
            #expect(storage.saves == 0 && storage.deletes == 0 && storage.state == original)
            if install == .rootLookupFails {
                try files.removeItem(at: parent)
                try files.createDirectory(at: root, withIntermediateDirectories: true)
                lock.retryReadingSettings()
                #expect(lock.knowledge == .unknown && lock.isLocked)
                #expect(storage.deletes == 0 && storage.state == original)
            }
        }
    }

    enum Wipe: CaseIterable {
        case succeeds, keychainDeletePending, cannotListRoot, cannotRemoveFolder
    }

    @Test(arguments: Wipe.allCases)
    func forgotVerifiesTheWipeBeforeDeletingTheLock(wipe: Wipe) async throws {
        let temporary = try temporaryDirectory()
        defer { try? files.removeItem(at: temporary) }
        let root = temporary.appending(path: "Aresium")
        let store = PhoneStorage(root: root)
        let marker = LockInstallMarker(url: root.appending(path: LockInstallMarker.fileName))
        try marker.set(true)
        let widgetDirectory = temporary.appending(path: "Widgets")
        try files.createDirectory(at: widgetDirectory, withIntermediateDirectories: false)
        let widgets = Widgets(widgetDirectory)
        let original = coded()
        let storage = Storage(original)
        let lock = makeLock(storage, marker: marker, widgets: widgets)
        try #require(lock.knowledge == .on && lock.isLocked)

        let defaultsName = "lock-outside-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: defaultsName))
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let dashboard = DashboardStore(widgetPublisher: widgets.publisher)
        let holder = PhoneStoreHolder(dashboard: dashboard, defaults: defaults, storage: store)
        await holder.start()
        try #require(holder.state == .open && holder.phone != nil)
        let oldFolder = root.appending(path: "fictional000001")
        for folder in [oldFolder, root.appending(path: ".hidden-store")] {
            try files.createDirectory(at: folder, withIntermediateDirectories: false)
            try Data("sample ledger".utf8).write(to: folder.appending(path: "ledger.store"))
        }
        try Data("{}".utf8).write(to: root.appending(path: "bank-outbox.json"))
        try Data("leftover".utf8).write(to: root.appending(path: ".leftover"))
        // A leftover snapshot must be removed even when the flag already hides it.
        try widgets.store.save(#require(WidgetSnapshot(dashboard: Dashboard.sample())))
        try #require(widgets.store.hasSnapshotFile)
        storage.onDelete = {
            #expect((try? files.contentsOfDirectory(atPath: root.path)) == [LockInstallMarker.fileName])
            #expect(!widgets.store.hasSnapshotFile)
            #expect(holder.phone == nil)
        }
        defer { storage.onDelete = nil }

        if wipe == .cannotListRoot || wipe == .cannotRemoveFolder {
            let blocked = wipe == .cannotListRoot ? root : oldFolder
            try setPermissions(0o000, on: blocked)
            defer { try? setPermissions(0o700, on: blocked) }
            await #expect(throws: PhoneStorage.NotDeleted.self) { try await holder.deleteLocalDataAndReset(lock) }
            #expect(lock.knowledge == .on && lock.isLocked && !lock.isRecovering)
            #expect(storage.deletes == 0 && storage.state == original)
            try setPermissions(0o700, on: blocked)
            #expect(try marker.isPresent())
            #expect(await lock.enterCode(code) == .right)
            return
        }

        storage.deleteFails = wipe == .keychainDeletePending
        try await holder.deleteLocalDataAndReset(lock)
        if wipe == .keychainDeletePending {
            #expect(lock.knowledge == .unknown && lock.isLocked && !lock.isRecovering)
            #expect(storage.deletes == 1 && storage.state == original)
            #expect(try files.contentsOfDirectory(atPath: root.path) == [LockInstallMarker.fileName])
            await holder.retry()
            #expect(holder.phone == nil, "The store stays closed while the Keychain delete is pending.")
            storage.deleteFails = false
            lock.retryReadingSettings()
            #expect(storage.deletes == 2)
        } else {
            #expect(storage.deletes == 1)
        }
        #expect(lock.knowledge == .off && !lock.isLocked && !lock.isRecovering && storage.state == nil)
        #expect(try !marker.isPresent())
        let deadline = ContinuousClock.now + .seconds(5)
        while holder.state != .open && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(holder.state == .open && holder.phone?.summary.payments == 0)
    }

    enum Answer: CaseIterable {
        case faceID, correctCode, noIPhoneCode, wrongCode
    }

    enum Boundary: CaseIterable {
        case recovery, background, inactive
    }

    private func cross(_ boundary: Boundary, lock: AppLock, scene: UIWindowScene?) {
        switch boundary {
        case .recovery:
            lock.beginRecovery()
            lock.endRecovery() // A failed or cancelled recovery must still invalidate the old answer.
        case .background:
            lock.enteredBackground()
        case .inactive:
            if let scene { NotificationCenter.default.post(name: UIScene.willDeactivateNotification, object: scene) }
        }
    }

    @Test(arguments: Answer.allCases, Boundary.allCases)
    func authenticationAnswersExpireOnRecoveryOrBackgroundButNotInactivity(
        answer: Answer, boundary: Boundary
    ) async throws {
        let checksCode = answer == .correctCode || answer == .wrongCode
        var original = checksCode ? coded(rounds: LockCodeHash.defaultRounds) : LockState(faceID: true)
        original.wrong = WrongCodes(count: 2, last: now)
        let storage = Storage(original)
        let auth = FaceID(answer == .noIPhoneCode ? .unavailable(noIPhoneCode: true) : .success, suspended: true)
        let lock = makeLock(storage, auth: auth)
        try #require(lock.isLocked)

        let scene = boundary == .inactive
            ? try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            : nil
        let appWindow = scene.map { UIWindow(windowScene: $0) }
        let lockWindow = scene.map { _ in LockWindow(lock: lock) }

        if checksCode {
            let checking = TestSignal()
            withObservationTracking { _ = lock.isChecking } onChange: {
                Task { @MainActor in checking.send() }
            }
            let typed = answer == .correctCode ? code : "000000"
            let attempt = Task {
                let result = await lock.enterCode(typed)
                checking.send()
                return result
            }
            await checking.wait()
            let inFlight = lock.isChecking
            lockWindow?.attach(to: appWindow)
            cross(boundary, lock: lock, scene: scene)
            let result = await attempt.value
            try #require(inFlight, "The lifecycle event must occur while the code check is in flight.")
            let expected: AppLock.CodeResult = boundary == .inactive ? (answer == .correctCode ? .right : .wrong) : .stale
            #expect(result == expected)
        } else {
            let attempt = Task {
                await lock.unlockWithBiometrics()
                auth.started.send()
            }
            await auth.started.wait()
            let inFlight = lock.isAuthenticating
            lockWindow?.attach(to: appWindow)
            cross(boundary, lock: lock, scene: scene)
            auth.finish()
            await attempt.value
            try #require(inFlight, "The lifecycle event must occur while Face ID is in flight.")
        }

        if boundary == .inactive {
            #expect(lock.isLocked == (answer == .wrongCode))
            if answer == .wrongCode {
                #expect(storage.state?.wrong.count == original.wrong.count + 1)
            }
        } else {
            #expect(lock.isLocked)
            #expect(storage.saves == 0 && storage.state == original)
            #expect(lock.wrong == original.wrong)
        }
    }

    @Test func wrongCodeCountsWithUnwritableWidgetsAndItsWaitHoldsWhenItsSaveFails() async throws {
        let root = try temporaryDirectory()
        defer { try? files.removeItem(at: root) }
        let widgets = Widgets(root)
        var original = coded()
        original.wrong = WrongCodes(count: 3, last: now)
        let storage = Storage(original)
        let lock = makeLock(storage, widgets: widgets)
        try files.removeItem(at: widgets.flag)
        try setPermissions(0o555, on: root)
        defer { try? setPermissions(0o700, on: root) }

        #expect(await lock.enterCode("000000") == .wrong)
        #expect(storage.state?.wrong.count == 4 && lock.wrong.count == 4)
        storage.saveFails = true
        #expect(await lock.enterCode("000000") == .wrong)
        #expect(storage.state?.wrong.count == 4)
        #expect(lock.wrong.count == 5 && lock.remainingWait() == 60)
        #expect(await lock.enterCode(code) == .waiting && lock.isLocked)
    }

    @Test func retryAfterUnreadableLaunchPublishesTheCurrentDashboard() async throws {
        let root = try temporaryDirectory()
        defer { try? files.removeItem(at: root) }
        let widgets = Widgets(root)
        let storage = Storage()
        storage.readFails = true
        let lock = makeLock(storage, widgets: widgets)
        let current = try dashboardWithDifferentExpense(from: Dashboard.sample())
        let dashboard = DashboardStore(sample: current, widgetPublisher: widgets.publisher)
        await dashboard.reload()
        try #require(dashboard.dashboard != nil)
        #expect(lock.knowledge == .unknown && lock.isLocked)
        #expect(widgets.store.shown().snapshot == nil)

        storage.readFails = false
        lock.retryReadingSettings()

        #expect(lock.knowledge == .off && !lock.isLocked)
        let expected = try #require(WidgetSnapshot(dashboard: current))
        #expect(widgets.store.shown().snapshot == expected)
        #expect(Set(widgets.store.shownCategories()) == Set(expected.categories.map(\.name)))
    }

    @Test(arguments: [false, true])
    func noIPhoneCodeOpensOnlyAFaceIDOnlyLock(hasOwnCode: Bool) async throws {
        let auth = FaceID(.unavailable(noIPhoneCode: true))
        let original = hasOwnCode ? coded(faceID: true) : LockState(faceID: true)
        let storage = Storage(original)
        let lock = makeLock(storage, auth: auth)
        try #require(lock.knowledge == .on && lock.isLocked)
        #expect(lock.policy == (hasOwnCode ? .biometrics : .biometricsOrIPhoneCode))

        await lock.unlockWithBiometrics()

        #expect(auth.calls == 1)
        #expect(lock.isLocked == hasOwnCode)
        #expect(lock.knowledge == .on && storage.state == original)
        if hasOwnCode {
            #expect(await lock.enterCode(code) == .right)
            #expect(!lock.isLocked)
        }
    }
}
