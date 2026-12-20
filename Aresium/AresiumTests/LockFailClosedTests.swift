import Foundation
import Testing
@testable import Aresium

/// The lock fails closed: a step that fails, or can't tell, never opens the app, keeps amounts for the widgets or
/// removes a lock (`AppLock`, `WidgetSnapshotPublisher`, `PhoneStorage.delete`, `PhoneStoreHolder`).
@MainActor
struct LockFailClosedTests {
    private typealias T = LockTest

    // MARK: the widgets

    @Test func turningTheLockOnFailsWhenTheWidgetsCannotBeSilenced() async throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let files = WidgetSnapshotStore(directory: folder)
        let publisher = WidgetSnapshotPublisher(store: files, reloadTimelines: {})
        let storage = T.Storage()
        let lock = T.lock(storage, widget: publisher)
        try publisher.publish(Dashboard.sample())
        try #require(files.load() != nil)
        try T.chmod(folder, 0o555)                                      // the snapshot can't be removed
        await #expect(throws: (any Error).self) { try await lock.setCode(T.code) }
        #expect(storage.state == nil && storage.saves == 0, "nothing in the Keychain")
        #expect(!lock.isOn && !lock.hasCode)
    }

    @Test func aLockNeverPublishesWhateverTheFlagSays() throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let files = WidgetSnapshotStore(directory: folder)
        let publisher = WidgetSnapshotPublisher(store: files, reloadTimelines: {})
        let lock = T.lock(T.Storage(T.coded()), widget: publisher)
        try #require(lock.isLocked)
        let flag = folder.appending(path: "widget-locked.json")
        try? FileManager.default.removeItem(at: flag)
        try publisher.publish(Dashboard.sample())
        #expect(!files.hasSnapshotFile, "no flag")
        try JSONEncoder().encode(false).write(to: flag)
        try publisher.publish(Dashboard.sample())
        #expect(!files.hasSnapshotFile, "a flag that says false")
    }

    @Test func aPublisherNobodyOpenedPublishesNothing() throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let files = WidgetSnapshotStore(directory: folder)
        try WidgetSnapshotPublisher(store: files, reloadTimelines: {}).publish(Dashboard.sample())
        #expect(!files.hasSnapshotFile)
    }

    @Test func aCountedWrongCodeSurvivesAWidgetFailure() async throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let publisher = WidgetSnapshotPublisher(store: WidgetSnapshotStore(directory: folder), reloadTimelines: {})
        let storage = T.Storage(T.coded())
        let lock = T.lock(storage, widget: publisher)
        // A snapshot that can't be removed: every try to hide the widgets' amounts fails.
        try T.earlierBuildsSnapshot.write(to: folder.appending(path: "widget-snapshot.json"))
        try T.chmod(folder, 0o555)
        #expect(await lock.enterCode("000000") == .wrong)
        #expect(storage.state?.wrong.count == 1 && lock.wrong.count == 1)
    }

    @Test func anInstallWithoutALockKeepsItsWidgets() throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let files = WidgetSnapshotStore(directory: folder)
        let snapshot = folder.appending(path: "widget-snapshot.json")
        try T.earlierBuildsSnapshot.write(to: snapshot)
        let publisher = WidgetSnapshotPublisher(store: files, reloadTimelines: {})
        let lock = T.lock(T.Storage(), widget: publisher)
        #expect(!lock.isLocked && !lock.isOn)
        #expect(T.exists(snapshot), "kept until the app publishes")
        #expect(!T.exists(folder.appending(path: "widget-locked.json")), "no flag written")
        let dashboard = try Dashboard.sample()
        try publisher.publish(dashboard)
        #expect(files.load() == WidgetSnapshot(dashboard: dashboard))
    }

    @Test func anOldFalseFlagOverALockIsSilencedAtLaunch() throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let files = WidgetSnapshotStore(directory: folder)
        try files.saveLocked(false)
        try T.earlierBuildsSnapshot.write(to: folder.appending(path: "widget-snapshot.json"))
        let marker = LockInstallMarker(url: folder.appending(path: "Aresium/lock-in-use"))
        try marker.set(true)
        let lock = T.lock(T.Storage(T.coded()), marker: marker,
                          widget: WidgetSnapshotPublisher(store: files, reloadTimelines: {}))
        #expect(lock.isLocked)
        #expect(!files.hasSnapshotFile && files.isLocked)
    }

    @Test func aSuccessfulRetryBringsTheWidgetsBack() async throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let files = WidgetSnapshotStore(directory: folder)
        let publisher = WidgetSnapshotPublisher(store: files, reloadTimelines: {})
        let storage = T.Storage()
        storage.readFails = true
        let lock = T.lock(storage, widget: publisher)
        let dashboard = DashboardStore(sample: try Dashboard.sample(), widgetPublisher: publisher)
        await dashboard.reload()
        try #require(dashboard.dashboard != nil)
        #expect(lock.unreadable && lock.isLocked && !files.hasSnapshotFile)
        storage.readFails = false
        lock.retryReadingSettings()                                     // the screen's Retry
        #expect(!lock.unreadable && !lock.isLocked && !files.isLocked)
        #expect(files.load() == WidgetSnapshot(dashboard: try #require(dashboard.dashboard)), "published again")
    }

    @Test func theWidgetsGetTheNumbersOnceAFailedSyncSucceeds() async throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let files = WidgetSnapshotStore(directory: folder)
        try files.saveLocked(true)                                      // left by a lock that is gone now
        try T.chmod(folder, 0o555)                                      // the flag can't be changed
        let publisher = WidgetSnapshotPublisher(store: files, reloadTimelines: {})
        let lock = T.lock(T.Storage(), widget: publisher)
        let dashboard = DashboardStore(sample: try Dashboard.sample(), widgetPublisher: publisher)
        await dashboard.reload()
        #expect(!lock.isLocked && files.isLocked && !files.hasSnapshotFile)
        try T.chmod(folder, 0o755)
        lock.enteredBackground()
        lock.willEnterForeground()
        #expect(!files.isLocked)
        #expect(files.load() == WidgetSnapshot(dashboard: try #require(dashboard.dashboard)), "published again")
    }

    // MARK: an earlier install, and version 1.2's lock without its marker

    @Test(arguments: [false, true])
    func aMarkerThatCannotBeLookedUpKeepsTheLock(closedFolder: Bool) async throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let root = folder.appending(path: "Aresium", directoryHint: .isDirectory)
        let marker = LockInstallMarker(url: root.appending(path: "lock-in-use"))
        if closedFolder {
            try marker.set(true)
            try T.chmod(root, 0o000)
        } else {
            try Data().write(to: root)                                  // a file where the folder should be
        }
        let storage = T.Storage(T.coded())
        let lock = T.lock(storage, marker: marker)
        #expect(lock.unreadable && lock.isLocked)
        #expect(storage.deletes == 0 && storage.state != nil, "the lock is kept")

        if closedFolder {
            try T.chmod(root, 0o755)
        } else {
            try FileManager.default.removeItem(at: root)
            try marker.set(true)
        }
        lock.retryReadingSettings()
        #expect(!lock.unreadable && lock.isLocked && lock.hasCode)
        #expect(await lock.enterCode(T.code) == .right && !lock.isLocked, "the code still opens it")
    }

    @Test func aLockWithoutItsMarkerBesideItsDataIsKept() throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        // Version 1.2 saved the Keychain item first and the marker best-effort: the marker is missing, the data is there.
        let storage = PhoneStorage(root: folder.appending(path: "Aresium", directoryHint: .isDirectory))
        try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
        try Data("made-up store".utf8).write(to: storage.storeURL)
        let marker = LockInstallMarker(url: storage.root.appending(path: "lock-in-use"))
        let keychain = T.Storage(T.coded())
        let lock = T.lock(keychain, marker: marker)
        #expect(lock.isOn && lock.isLocked && lock.hasCode && !lock.unreadable)
        #expect(keychain.state != nil && keychain.deletes == 0)
        #expect(T.exists(marker.url), "the marker is written again")
    }

    @Test func aLockWithoutMarkerOrStorageFolderIsRemoved() throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        // A new install: the Keychain kept an earlier install's lock, the container is empty.
        let marker = LockInstallMarker(url: folder.appending(path: "Aresium/lock-in-use"))
        let keychain = T.Storage(T.coded())
        let lock = T.lock(keychain, marker: marker)
        #expect(!lock.isOn && !lock.isLocked && !lock.unreadable)
        #expect(keychain.state == nil)
    }

    // MARK: answers from before

    @Test func aCodeCheckedAcrossTheBackgroundSavesNothing() async throws {
        let storage = T.Storage(T.coded(rounds: 200_000))
        let lock = T.lock(storage)
        let checking = Task { await lock.enterCode("000000") }
        try await T.checking(lock)
        lock.enteredBackground()
        let result = await checking.value
        #expect(result != .wrong && result != .right)
        #expect(storage.saves == 0 && lock.wrong.count == 0 && lock.isLocked)
    }

    @Test func aFaceIDAnswerWhileOnlyInactiveStillOpens() async throws {
        let face = T.HeldAuthenticator()
        let lock = T.lock(T.Storage(LockState(faceID: true)), authenticator: face)
        let unlocking = Task { await lock.unlockWithBiometrics() }
        try await face.prompted()
        lock.becameActive()                                             // the prompt went away, no background between
        face.answer(.success)
        await unlocking.value
        #expect(!lock.isLocked)
    }

    @Test func turningFaceIDOnAcrossTheBackgroundChangesNothing() async throws {
        let face = T.HeldAuthenticator()
        let storage = T.Storage()
        let lock = T.lock(storage, authenticator: face)
        let turning = Task { await lock.setFaceID(true) }
        try await face.prompted()
        lock.enteredBackground()
        face.answer(.success)
        #expect(await turning.value == false)
        #expect(!lock.faceID && storage.state == nil)
    }

    @Test func anAcceptedCurrentCodeLapsesInTheBackground() async throws {
        let storage = T.Storage(T.coded())
        let lock = T.lock(storage)
        try #require(await lock.enterCode(T.code) == .right)
        let change = LockCodeChange(goal: .change, lock: lock)
        for digit in T.code { await change.type(digit) }
        try #require(change.step == .new)
        lock.enteredBackground()
        lock.willEnterForeground()
        for digit in "654321654321" { await change.type(digit) }
        #expect(!change.isDone && change.step == .current, "the current code is asked again")
        #expect(storage.state?.code?.matches(T.code) == true)
    }

    // MARK: "Forgot the code?"

    @Test func nothingAuthenticatesDuringRecovery() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let face = T.CountingAuthenticator(answer: .success)
        let keychain = T.Storage(T.coded(faceID: true))
        let lock = T.lock(keychain, authenticator: face)
        let opening = TestSignal(), release = TestSignal(), deleting = TestSignal()
        let denied = CocoaError(.fileWriteNoPermission)
        let holder = PhoneStoreHolder(dashboard: DashboardStore(), defaults: PhoneTest.defaults(), storage: storage,
                                      openStore: { _ in
                                          opening.send()
                                          await release.wait()
                                          throw CancellationError()
                                      },
                                      deleteStore: { _ in throw denied }, makeEngine: { try PhoneTest.engine() })
        holder.onStoreDeletionStarted = { deleting.send() }
        let starting = Task { await holder.start() }
        await opening.wait()
        let forgetting = Task { try await holder.deleteLocalDataAndReset(lock) }
        await deleting.wait()                       // the deletion waits for the store's opening to end

        await lock.unlockWithBiometrics()
        lock.becameActive()
        #expect(await lock.enterCode(T.code) != .right)
        await Task.yield()
        #expect(face.asked == 0 && lock.isLocked, "nothing was asked or opened while it ran")

        release.send()
        await #expect(throws: denied) { try await forgetting.value }
        await starting.value
        #expect(lock.isLocked && keychain.state != nil, "a failed deletion keeps the lock")
        await lock.unlockWithBiometrics()
        #expect(face.asked == 1 && !lock.isLocked, "Face ID works again")
    }

    @Test func deletingFailsWhenTheFolderCannotBeListed() async throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let storage = PhoneStorage(root: folder.appending(path: "Aresium", directoryHint: .isDirectory))
        try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
        try Data("made-up store".utf8).write(to: storage.storeURL)
        let old = storage.root.appending(path: "fictionalAccountA", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try Data("made-up older store".utf8).write(to: old.appending(path: PhoneStorage.storeName))
        let marker = LockInstallMarker(url: storage.root.appending(path: "lock-in-use"))
        try marker.set(true)
        try T.chmod(storage.root, 0o000)

        #expect(throws: (any Error).self) { try storage.delete() }

        let keychain = T.Storage(T.coded())
        let lock = T.lock(keychain)
        let holder = PhoneStoreHolder(dashboard: DashboardStore(), defaults: PhoneTest.defaults(), storage: storage,
                                      makeEngine: { try PhoneTest.engine() })
        await #expect(throws: (any Error).self) { try await holder.deleteLocalDataAndReset(lock) }
        try T.chmod(storage.root, 0o755)
        #expect(lock.isLocked && lock.hasCode && keychain.state != nil && keychain.deletes == 0)
        #expect(T.exists(marker.url) && T.exists(storage.storeURL) && T.exists(old))
        #expect(await lock.enterCode(T.code) == .right, "the code opens it again")
    }

    @Test func deletingLeavesNoStoreFolder() throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let storage = PhoneStorage(root: folder.appending(path: "Aresium", directoryHint: .isDirectory))
        let manager = FileManager.default
        try manager.createDirectory(at: storage.directory, withIntermediateDirectories: true)
        try Data("made-up store".utf8).write(to: storage.storeURL)
        try Data("made-up log".utf8).write(to: storage.directory.appending(path: "ledger.store-wal"))
        for (account, file) in [("fictionalAccountA", PhoneStorage.storeName), ("fictionalAccountB", "notes")] {
            let old = storage.root.appending(path: account, directoryHint: .isDirectory)
            try manager.createDirectory(at: old, withIntermediateDirectories: true)
            try Data("made-up".utf8).write(to: old.appending(path: file))
        }
        try Data("[]".utf8).write(to: storage.bankOutboxURL)
        try Data("half written".utf8).write(to: storage.root.appending(path: ".bank-outbox.json.tmp"))
        let marker = LockInstallMarker(url: storage.root.appending(path: "lock-in-use"))
        try marker.set(true)

        try storage.delete()
        let left = try manager.contentsOfDirectory(atPath: storage.root.path)
        #expect(left == ["lock-in-use"], "\(left)")
    }

    @Test func aSnapshotThatCannotBeDeletedKeepsTheLock() async throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let storage = PhoneStorage(root: folder.appending(path: "Aresium", directoryHint: .isDirectory))
        let widgetFolder = folder.appending(path: "widget", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: widgetFolder, withIntermediateDirectories: true)
        try T.earlierBuildsSnapshot.write(to: widgetFolder.appending(path: "widget-snapshot.json"))
        try T.chmod(widgetFolder, 0o555)
        let publisher = WidgetSnapshotPublisher(store: WidgetSnapshotStore(directory: widgetFolder), reloadTimelines: {})
        let keychain = T.Storage(T.coded())
        let lock = T.lock(keychain)
        let holder = PhoneStoreHolder(dashboard: DashboardStore(widgetPublisher: publisher), defaults: PhoneTest.defaults(),
                                      storage: storage, makeEngine: { try PhoneTest.engine() })
        await #expect(throws: (any Error).self) { try await holder.deleteLocalDataAndReset(lock) }
        #expect(lock.isLocked && lock.hasCode && keychain.state != nil && keychain.deletes == 0)
    }

    @Test func theStoreOpensOnlyOnceTheLockIsGone() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let keychain = T.Storage(T.coded())
        let lock = T.lock(keychain)
        let holder = PhoneStoreHolder(dashboard: DashboardStore(), defaults: PhoneTest.defaults(), storage: storage,
                                      makeEngine: { try PhoneTest.engine() })
        await holder.start()
        try #require(holder.phone != nil)
        keychain.deleteFails = true
        try await holder.deleteLocalDataAndReset(lock)
        #expect(lock.isLocked && lock.unreadable && keychain.state != nil)
        #expect(holder.phone == nil && holder.state == .opening, "the store stays closed")
        await holder.start()
        await holder.retry()
        #expect(holder.phone == nil, "also at a return to the app")

        keychain.deleteFails = false
        lock.retryReadingSettings()                                     // the screen's Retry
        #expect(!lock.isLocked && !lock.unreadable && keychain.state == nil)
        await waitForState { holder.state != .opening }
        #expect(holder.state == .open)
        let opened = try #require(holder.phone)
        #expect(try await opened.ledger.summary().isEmpty)
    }
}
