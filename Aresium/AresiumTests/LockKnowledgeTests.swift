import Foundation
import Testing
@testable import Aresium

/// What the lock knows (`AppLock.knowledge`), the widgets' gate, the answers' epochs and "Forgot the code?" while it
/// runs.
@MainActor
struct LockKnowledgeTests {
    private typealias T = LockTest

    private func folderWithFiles() throws -> (URL, WidgetSnapshotStore, WidgetSnapshotPublisher) {
        let folder = try T.folder()
        let files = WidgetSnapshotStore(directory: folder)
        return (folder, files, WidgetSnapshotPublisher(store: files, reloadTimelines: {}))
    }

    /// A dashboard other than the sample, for a publish that must not reach the widgets.
    private func otherDashboard() throws -> Dashboard {
        try Dashboard.decode(Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appending(path: "server-dashboard.sample.json")))
    }

    @Test func theMissingLockNoticeWaitsForAConfirmedReadAndSurvivesAStart() throws {
        let root = try T.folder()
        defer { T.remove(root) }
        let marker = LockInstallMarker(url: root.appending(path: LockInstallMarker.fileName))
        try marker.set(true)
        let storage = T.Storage()
        storage.readFails = true
        let first = T.lock(storage, marker: marker)
        #expect(first.isLocked && !first.lockOffNoticePending)
        #expect(try marker.isPresent())
        first.storeOpened(payments: 1)
        storage.readFails = false
        first.retryReadingSettings()
        #expect(!first.isLocked && first.lockOffNoticePending)
        #expect(try !marker.isPresent())
        let next = T.lock(storage, marker: marker)
        #expect(!next.isLocked && next.lockOffNoticePending)
        next.endLockOffNotice()
        #expect(!T.lock(storage, marker: marker).lockOffNoticePending)
    }

    @Test func emptyOpeningAndLockChangesEndTheNotice() async throws {
        let root = try T.folder()
        defer { T.remove(root) }
        let marker = LockInstallMarker(url: root.appending(path: LockInstallMarker.fileName))
        let storage = T.Storage()
        try marker.set(true)
        let empty = T.lock(storage, marker: marker)
        #expect(empty.lockOffNoticePending)
        empty.storeOpened(payments: 0)
        #expect(!empty.lockOffNoticePending)
        #expect(!T.lock(storage, marker: marker).lockOffNoticePending)
        try marker.set(true)
        let lock = T.lock(storage, marker: marker)
        #expect(lock.lockOffNoticePending)
        try await lock.setCode(T.code)
        #expect(!lock.lockOffNoticePending)
        try lock.removeCode()
        #expect(!T.lock(storage, marker: marker).lockOffNoticePending)
    }

    @Test func anEmptyOpeningBeforeRetryCannotAnnounceTheLockAfterAnImport() throws {
        let root = try T.folder()
        defer { T.remove(root) }
        let marker = LockInstallMarker(url: root.appending(path: LockInstallMarker.fileName))
        try marker.set(true)
        let storage = T.Storage()
        storage.readFails = true
        let lock = T.lock(storage, marker: marker)
        lock.storeOpened(payments: 0)
        storage.readFails = false
        lock.retryReadingSettings()
        #expect(!lock.isLocked && !lock.lockOffNoticePending)
        #expect(try !marker.isPresent())
        #expect(!T.lock(storage, marker: marker).lockOffNoticePending)
    }

    // MARK: the widgets' gate

    @Test func noCommittedStateButOffPublishes() throws {
        enum Start: CaseIterable { case code, faceID, unreadable, resetFailed }
        for start in Start.allCases {
            let (folder, files, publisher) = try folderWithFiles()
            defer { T.remove(folder) }
            let storage = T.Storage(start == .faceID ? LockState(faceID: true) : T.coded())
            storage.readFails = start == .unreadable
            let lock = T.lock(storage, widget: publisher)
            if start == .resetFailed {
                storage.deleteFails = true
                lock.reset()
            }
            #expect(lock.knowledge == ((start == .code || start == .faceID) ? .on : .unknown), "\(start)")
            #expect(lock.hidesAmounts && !publisher.gate.allowsAmounts, "\(start)")
            let flag = folder.appending(path: "widget-locked.json")
            for label in ["as left", "no flag", "false"] {
                if label == "no flag" { try? FileManager.default.removeItem(at: flag) }
                if label == "false" { try JSONEncoder().encode(false).write(to: flag) }
                try publisher.publish(Dashboard.sample())
                #expect(!files.hasSnapshotFile, "\(start), flag \(label)")
                #expect(files.shown().snapshot == nil && files.shownCategories().isEmpty, "\(start), flag \(label)")
            }
        }
        // Off: amounts.
        let (folder, files, publisher) = try folderWithFiles()
        defer { T.remove(folder) }
        let lock = T.lock(T.Storage(), widget: publisher)
        #expect(lock.knowledge == .off && !lock.hidesAmounts && publisher.gate.allowsAmounts)
        try publisher.publish(Dashboard.sample())
        #expect(files.shown().snapshot != nil && !files.shownCategories().isEmpty)
    }

    @Test func anEarlierBuildsSnapshotShowsNoAmounts() throws {
        let (folder, files, _) = try folderWithFiles()
        defer { T.remove(folder) }
        try T.earlierBuildsSnapshot.write(to: folder.appending(path: "widget-snapshot.json"))
        try files.saveLocked(false)
        #expect(files.load()?.expense == 12.5 && files.load()?.gated == false)
        let shown = files.shown()
        #expect(shown.snapshot == nil && !shown.locked, "the widgets say Open Aresium")
        #expect(files.shownCategories().isEmpty, "the category picker offers none")
        // What the app saves now carries the gate's stamp and shows.
        let open = WidgetSnapshotPublisher(store: files, gate: WidgetGate(allowsAmounts: true), reloadTimelines: {})
        try open.publish(Dashboard.sample())
        #expect(files.shown().snapshot?.gated == true && !files.shownCategories().isEmpty)
    }

    @Test(arguments: [false, true])
    func unknownSettingsPublishNothingEvenWhenNothingCanBeWritten(writtenByThisBuild: Bool) throws {
        let (folder, files, publisher) = try folderWithFiles()
        defer { T.remove(folder) }
        if writtenByThisBuild {
            // Saved while there was no lock (the only time this build saves amounts).
            let earlier = WidgetSnapshotPublisher(store: files, gate: WidgetGate(allowsAmounts: true), reloadTimelines: {})
            try earlier.publish(Dashboard.sample())
        } else {
            try T.earlierBuildsSnapshot.write(to: folder.appending(path: "widget-snapshot.json"))
        }
        try files.saveLocked(false)
        let before = files.shown().snapshot
        try T.chmod(folder, 0o555)                                      // cleanup fails: nothing can be written
        let storage = T.Storage(T.coded())
        storage.readFails = true
        let lock = T.lock(storage, widget: publisher)
        #expect(lock.knowledge == .unknown && lock.isLocked && !publisher.gate.allowsAmounts)
        let other = try otherDashboard()
        #expect(throws: (any Error).self) { try publisher.publish(other) }

        // What the widgets' timelines and the category picker get.
        let shown = files.shown()
        if writtenByThisBuild {
            #expect(shown.snapshot == before && before != nil, "only what was saved while there was no lock")
            #expect(files.shownCategories() == before?.categories.map(\.name))
        } else {
            #expect(shown.snapshot == nil && files.shownCategories().isEmpty, "an earlier build's: none")
        }
        #expect(shown.snapshot != WidgetSnapshot(dashboard: other), "never the new numbers")

        try T.chmod(folder, 0o755)
        lock.willEnterForeground()
        #expect(!files.hasSnapshotFile && files.isLocked && files.shown().locked)
    }

    // MARK: what is known

    @Test func aMarkerLookupErrorIsUnknown() throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let root = folder.appending(path: "Aresium", directoryHint: .isDirectory)
        let marker = LockInstallMarker(url: root.appending(path: "lock-in-use"))
        try marker.set(true)
        try T.chmod(root, 0o000)
        let storage = T.Storage(T.coded())
        let lock = T.lock(storage, marker: marker)
        #expect(lock.knowledge == .unknown && lock.hidesAmounts && lock.isLocked && storage.writes == 0)
        try T.chmod(root, 0o755)
        lock.retryReadingSettings()
        #expect(lock.knowledge == .on && lock.isLocked)
    }

    @Test func aStorageFolderThatCouldNotBeLookedUpAtLaunchKeepsItUnknown() throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let marker = LockInstallMarker(url: folder.appending(path: "Aresium/lock-in-use"))
        try T.chmod(folder, 0o000)
        let storage = T.Storage(T.coded())
        let lock = T.lock(storage, marker: marker)
        #expect(lock.knowledge == .unknown && storage.writes == 0)
        // Looked up again, the marker is missing; whether this install had data at launch stays unknown.
        try T.chmod(folder, 0o755)
        lock.retryReadingSettings()
        #expect(lock.knowledge == .unknown && lock.isLocked && storage.state != nil)
    }

    @Test func aFailedSaveReadsTheSettingsAgain() async throws {
        let (folder, files, publisher) = try folderWithFiles()
        defer { T.remove(folder) }
        let storage = T.Storage()
        let lock = T.lock(storage, widget: publisher)
        storage.saveFails = true
        #expect(await lock.setFaceID(true) == false)
        #expect(lock.knowledge == .off && !lock.faceID && publisher.gate.allowsAmounts, "nothing was saved")
        try publisher.publish(Dashboard.sample())
        #expect(files.shown().snapshot != nil)

        // The Keychain kept it but said it did not: read again, the lock is on.
        storage.saveFails = false
        storage.saveFailsAfterWriting = true
        #expect(await lock.setFaceID(true) == false)
        #expect(lock.knowledge == .on && lock.faceID && !publisher.gate.allowsAmounts)
        #expect(!files.hasSnapshotFile && files.isLocked)
    }

    @Test func aWaitSurvivesAFailedSaveAndARead() async throws {
        let storage = T.Storage(T.coded(faceID: true))
        let clock = LockTests.Clock()
        let lock = AppLock(storage: storage, marker: nil, authenticator: SampleAuthenticator(answer: .success),
                           widget: nil, rounds: 1_000, now: { clock.now })
        storage.saveFails = true                                        // no wrong code reaches the Keychain
        for _ in 0..<5 { #expect(await lock.enterCode("000000") == .wrong) }
        #expect(lock.wrong.count == 5 && lock.remainingWait() == 60 && storage.state?.wrong.count == 0)
        #expect(throws: (any Error).self) { try lock.removeCode() }   // fails, and reads the settings again
        #expect(lock.knowledge == .on && lock.hasCode)
        #expect(lock.wrong.count == 5 && lock.remainingWait() == 60, "the wait is kept")
        storage.saveFails = false
        clock.advance(61)
        #expect(await lock.check("000000") == .wrong)
        #expect(storage.state?.wrong.count == 6, "counted on from the five in memory")
    }

    // MARK: answers from before

    @Test(arguments: ["Face ID", "code", "no iPhone code"])
    func anAnswerFromBeforeRecoveryOpensNothing(answer: String) async throws {
        let face = T.HeldAuthenticator()
        let earlier = WrongCodes(count: 2, last: Date(timeIntervalSince1970: 1_000))
        let state = answer == "no iPhone code" ? LockState(faceID: true, wrong: earlier)
            : T.coded(faceID: true, wrong: earlier, rounds: answer == "code" ? 200_000 : 1_000)
        let storage = T.Storage(state)
        let lock = T.lock(storage, authenticator: face)
        let pending: Task<AppLock.CodeResult?, Never>
        if answer == "code" {
            pending = Task { await lock.enterCode("000000") }
            try await T.checking(lock)
        } else {
            pending = Task {
                await lock.unlockWithBiometrics()
                return nil
            }
            try await face.prompted()
        }
        lock.beginRecovery()
        storage.deleteFails = true
        #expect(lock.reset() == false)
        let writes = storage.writes
        if answer == "Face ID" { face.answer(.success) }
        if answer == "no iPhone code" { face.answer(.unavailable(noIPhoneCode: true)) }
        let result = await pending.value
        lock.endRecovery()
        #expect(lock.isLocked && lock.knowledge == .unknown)
        #expect(storage.writes == writes, "no Keychain write from the earlier answer")
        if answer == "code" { #expect(result == .stale && lock.wrong.count == 2) }
    }

    @Test func aStaleCodeCheckAcrossRecoverySavesNothing() async throws {
        let storage = T.Storage(T.coded(rounds: 200_000))
        let lock = T.lock(storage)
        let checking = Task { await lock.check("000000") }
        try await T.checking(lock)
        lock.beginRecovery()
        #expect(await checking.value == .stale)
        lock.endRecovery()
        #expect(storage.writes == 0 && lock.wrong.count == 0)
        #expect(await lock.check("000000") == .wrong && storage.saves == 1, "counted again once it ended")
    }

    @Test func nothingAuthenticatesWhileRecovering() async throws {
        let face = T.CountingAuthenticator(answer: .success)
        let lock = T.lock(T.Storage(T.coded(faceID: true)), authenticator: face)
        lock.beginRecovery()
        #expect(lock.isRecovering)
        await lock.unlockWithBiometrics()
        lock.becameActive()
        #expect(await lock.enterCode(T.code) == .stale)
        #expect(await lock.setFaceID(false) == false)
        await Task.yield()
        #expect(face.asked == 0 && lock.isLocked)
        lock.endRecovery()
        await lock.unlockWithBiometrics()
        #expect(face.asked == 1 && !lock.isLocked)
    }

    // MARK: words

    @Test func theNewErrorsSayWhatHappenedInEnglishAndGerman() {
        #expect(PhoneStorage.NotDeleted().localizedDescription
                == "Aresium couldn’t delete all of its data on this iPhone. Try again.")
        #expect(LockError.changed.localizedDescription == "The lock changed meanwhile. Start again.")
        AppLanguage.$scoped.withValue(.german) {
            #expect(PhoneStorage.NotDeleted().localizedDescription
                    == "Aresium konnte nicht alle Daten auf diesem iPhone löschen. Versuch es noch mal.")
            #expect(LockError.changed.localizedDescription
                    == "Die Sperre hat sich inzwischen geändert. Fang noch mal an.")
        }
    }
}
