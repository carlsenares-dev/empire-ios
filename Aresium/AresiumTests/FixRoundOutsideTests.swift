import Foundation
import Testing
@testable import Aresium

@MainActor
struct FixRoundOutsideTests {
    @Test func allMonthsKeepsTheTotalAndAverageWithoutMonthlyDetails() async throws {
        let (_, store) = try await NumbersTest.store([
            NumbersTest.payment("august-shop", "2025-08-03", "-80.00", category: "groceries"),
            NumbersTest.payment("september-shop", "2025-09-04", "-150.00", category: "groceries"),
            NumbersTest.payment("repayment", "2025-09-22", "30.00", category: "salary"),
            NumbersTest.payment("october-shop", "2025-10-06", "-27.00", category: "groceries"),
        ])
        _ = try await store.setPayback(from: "repayment", to: "september-shop", amount: 30)

        let month = "2025-09"
        let monthly = try #require(store.categoryPage("Groceries", side: .expenses, month: month,
                                                       allMonths: false, language: .english))
        let all = try #require(store.categoryPage("Groceries", side: .expenses, month: month,
                                                   allMonths: true, language: .english))

        #expect(monthly.amount == "€120")
        #expect(monthly.paymentsRoute == DashboardRoute(category: "Groceries", side: .expenses, month: month,
                                                        categoryID: "groceries"))
        #expect(monthly.payback == "excluding €30 paid back")
        #expect(monthly.average == "Ø\u{a0}€100")
        #expect(all.months.map(\.key) == ["2025-10", "2025-09", "2025-08"])
        #expect(all.amount == "€227") // €80 in August, €120 in September, and €27 in October so far.
        #expect(all.monthName == "All months")
        #expect(all.average == monthly.average)
        #expect(all.paymentsRoute == nil)
        #expect(all.payback == nil)
    }

    @Test func balancesKeepTheMinusAndShowCentsBelowOneEuro() {
        for (cents, english, german) in amounts {
            #expect(AccountsPage.balance(cents, language: .english) == english, "\(cents) cents in English")
            #expect(AccountsPage.balance(cents, language: .german) == german, "\(cents) cents in German")
        }
    }

    @Test func graphPointsKeepTheMinusAndShowCentsBelowOneEuro() {
        for (cents, english, german) in amounts {
            let euros = Double(cents) / 100
            #expect(MonthGraph.amount(euros, language: .english) == english, "\(cents) cents in English")
            #expect(MonthGraph.amount(euros, language: .german) == german, "\(cents) cents in German")
        }
    }

    @Test(arguments: [false, true])
    func widgetsHideSnapshotsUntilSettingsConfirmNoLock(hasStoredCode: Bool) throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = WidgetSnapshotStore(directory: folder)
        let publisher = WidgetSnapshotPublisher(store: files, gate: WidgetGate(allowsAmounts: true), reloadTimelines: {})
        let dashboard = try Dashboard.sample()
        try publisher.publish(dashboard)
        try #require(files.load() != nil)
        try #require(!files.isLocked)

        let storage = FallibleStorage(hasStoredCode ? codedState() : nil)
        storage.readFails = true
        let lock = makeLock(storage, widget: publisher)
        #expect(lock.isLocked)
        #expect(lock.unreadable)
        #expect(files.isLocked)
        #expect(files.load() == nil)
        #expect(!files.hasSnapshotFile)

        storage.readFails = false
        lock.retryReadingSettings()
        #expect(!lock.unreadable)
        #expect(lock.isLocked == hasStoredCode)
        #expect(files.isLocked == hasStoredCode)
        try publisher.publish(dashboard)
        #expect(files.hasSnapshotFile == !hasStoredCode)
    }

    @Test func aDamagedWidgetFlagLocksAndAMissingFlagUnlocks() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = WidgetSnapshotStore(directory: folder)
        #expect(!files.isLocked)

        try files.saveLocked(true)
        let flagFiles = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        try #require(flagFiles.count == 1)
        let flag = try #require(flagFiles.first)
        try Data("invalid flag".utf8).write(to: flag)
        #expect(files.isLocked)

        try FileManager.default.removeItem(at: flag)
        #expect(!files.isLocked)
    }

    @Test func lockingAgainRemovesADamagedSnapshot() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = WidgetSnapshotStore(directory: folder)
        let publisher = WidgetSnapshotPublisher(store: files, reloadTimelines: {})
        try publisher.hideAmounts()
        try #require(files.isLocked)

        let snapshotURL = folder.appending(path: "widget-snapshot.json")
        try Data("invalid snapshot".utf8).write(to: snapshotURL)
        try #require(files.hasSnapshotFile)
        #expect(files.load() == nil)

        try publisher.hideAmounts()
        #expect(files.isLocked)
        #expect(!files.hasSnapshotFile)
    }

    @Test func anUnwritableMarkerPreventsSavingALock() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let blockedFolder = folder.appending(path: "install")
        try Data("plain file".utf8).write(to: blockedFolder)
        let marker = LockInstallMarker(url: blockedFolder.appending(path: "lock-in-use"))
        let storage = FallibleStorage()
        let lock = makeLock(storage, marker: marker)

        await #expect(throws: (any Error).self) { try await lock.setCode(code) }
        #expect(!lock.isOn)
        #expect(!FileManager.default.fileExists(atPath: marker.url.path))
        #expect(storage.saveCount == 0)
        #expect(storage.state == nil)

        let fresh = makeLock(storage, marker: marker)
        #expect(!fresh.isOn)
        #expect(!fresh.hasCode)
        #expect(!fresh.isLocked)
        #expect(storage.deleteCount == 0)
    }

    @Test func settingACodeWritesTheMarkerAndLocksTheNextLaunch() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let marker = LockInstallMarker(url: folder.appending(path: "install/lock-in-use"))
        let storage = FallibleStorage()
        storage.willSave = { #expect((try? marker.isPresent()) == true, "the marker exists when the code is saved") }
        let lock = makeLock(storage, marker: marker)
        try #require(try !marker.isPresent())

        try await lock.setCode(code)
        #expect(lock.isOn)
        #expect(try marker.isPresent())
        #expect(storage.state?.isOn == true)

        let fresh = makeLock(storage, marker: marker)
        #expect(fresh.isOn)
        #expect(fresh.hasCode)
        #expect(fresh.isLocked)
    }

    @Test func turningOffTheLockKeepsItsMarkerUntilTheCodeIsDeleted() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let marker = LockInstallMarker(url: folder.appending(path: "lock-in-use"))
        try marker.set(true)
        let storage = FallibleStorage(codedState())
        let lock = makeLock(storage, marker: marker)
        try #require(lock.isOn)

        storage.deleteFails = true
        #expect(throws: StorageError.unavailable) { try lock.removeCode() }
        #expect(try marker.isPresent())
        #expect(storage.state?.isOn == true)
        #expect(makeLock(storage, marker: marker).isLocked)

        storage.deleteFails = false
        try lock.removeCode()
        #expect(storage.state == nil)
        #expect(try !marker.isPresent())
        #expect(!lock.isOn)
    }

    @Test(arguments: [false, true])
    func resettingUnreadableSettingsOpensOnlyAfterDeletion(deleteFails: Bool) throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let marker = LockInstallMarker(url: folder.appending(path: "lock-in-use"))
        try marker.set(true)
        let storage = FallibleStorage(codedState())
        storage.readFails = true
        storage.deleteFails = deleteFails
        let lock = makeLock(storage, marker: marker)
        try #require(lock.unreadable && lock.isLocked)

        lock.reset()
        #expect(storage.deleteCount == 1)
        #expect((storage.state != nil) == deleteFails)
        #expect(lock.unreadable == deleteFails)
        #expect(lock.isLocked == deleteFails)
        if !deleteFails { #expect(!lock.isOn) }
    }

    @Test func aFailedResetKeepsTheAppLockedUntilARetryCanDeleteTheCode() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let marker = LockInstallMarker(url: folder.appending(path: "lock-in-use"))
        try marker.set(true)
        let storage = FallibleStorage(codedState())
        let lock = makeLock(storage, marker: marker)
        try #require(lock.isLocked && lock.hasCode && !lock.unreadable)

        storage.deleteFails = true
        lock.reset()
        #expect(storage.state?.isOn == true)
        #expect(lock.isLocked)
        #expect(lock.unreadable)
        #expect(try marker.isPresent(), "the marker stays until the Keychain item is gone")

        lock.retryReadingSettings()
        #expect(storage.state?.isOn == true)
        #expect(lock.isLocked)
        #expect(lock.unreadable)
        #expect(try marker.isPresent())

        storage.deleteFails = false
        lock.retryReadingSettings()
        #expect(storage.state == nil)
        #expect(try !marker.isPresent())
        #expect(!lock.unreadable)
        #expect(!lock.isOn)
        #expect(!lock.isLocked)
    }

    private let amounts = [
        (-1, "−€0.01", "−0,01\u{a0}€"),
        (-25, "−€0.25", "−0,25\u{a0}€"),
        (-49, "−€0.49", "−0,49\u{a0}€"),
        (-50, "−€0.50", "−0,50\u{a0}€"),
        (-99, "−€0.99", "−0,99\u{a0}€"),
        (-100, "−€1", "−1\u{a0}€"),
        (-12_000, "−€120", "−120\u{a0}€"),
        (0, "€0", "0\u{a0}€"),
        (25, "€0.25", "0,25\u{a0}€"),
        (100, "€1", "1\u{a0}€"),
    ]

    private let code = "573826"

    private func codedState() -> LockState {
        LockState(code: LockCodeHash.make(code, rounds: 1_000))
    }

    private func makeLock(_ storage: any LockStorage, marker: LockInstallMarker? = nil,
                          widget: WidgetSnapshotPublisher? = nil) -> AppLock {
        AppLock(storage: storage, marker: marker, authenticator: SampleAuthenticator(), widget: widget, rounds: 1_000)
    }

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder
    }

    private enum StorageError: Error {
        case unavailable
    }

    private final class FallibleStorage: LockStorage {
        private(set) var state: LockState?
        private(set) var saveCount = 0
        private(set) var deleteCount = 0
        var readFails = false
        var deleteFails = false
        var willSave: (() -> Void)?

        init(_ state: LockState? = nil) {
            self.state = state
        }

        func read() throws -> LockState? {
            if readFails { throw StorageError.unavailable }
            return state
        }

        func save(_ state: LockState) throws {
            saveCount += 1
            willSave?()
            self.state = state
        }

        func delete() throws {
            deleteCount += 1
            if deleteFails { throw StorageError.unavailable }
            state = nil
        }
    }
}
