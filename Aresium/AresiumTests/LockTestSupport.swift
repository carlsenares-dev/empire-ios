import Foundation
import Security
import Testing
@testable import Aresium

/// What the lock's tests share: folders of their own, lock settings that fail as told, and Face ID that answers when
/// the test says so.
@MainActor
enum LockTest {
    static let code = "123456"

    /// A lock with the own code `code` (few rounds, so tests are quick), optionally with Face ID and wrong codes.
    static func coded(faceID: Bool = false, wrong: WrongCodes = WrongCodes(), rounds: Int = 1_000) -> LockState {
        LockState(faceID: faceID, code: LockCodeHash.make(code, rounds: rounds), wrong: wrong)
    }

    static func lock(_ storage: any LockStorage, marker: LockInstallMarker? = nil,
                     authenticator: any LockAuthenticator = SampleAuthenticator(answer: .success),
                     widget: WidgetSnapshotPublisher? = nil) -> AppLock {
        AppLock(storage: storage, marker: marker, authenticator: authenticator, widget: widget, rounds: 1_000)
    }

    /// A new empty folder in the app's temporary folder.
    static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "lock-test-" + UUID().uuidString,
                                                                      directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Sets a file's or folder's permissions (0o555: nothing can be added or removed inside; 0o000: not even listed).
    static func chmod(_ url: URL, _ mode: Int) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
    }

    /// Removes a test's folder, making its folders writable first.
    static func remove(_ folder: URL) {
        if let inside = FileManager.default.enumerator(atPath: folder.path) {
            for case let path as String in inside {
                try? chmod(folder.appending(path: path), 0o755)
            }
        }
        try? chmod(folder, 0o755)
        try? FileManager.default.removeItem(at: folder)
    }

    static func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    /// An earlier build's snapshot of the iPhone's store: real amounts, but saved before the lock's gate existed.
    static let earlierBuildsSnapshot = Data(##"{"monthKey":"2025-10","monthLabel":"October","daysInMonth":31,"dayExpenseRunning":[12.5],"expense":12.5,"newestTransactionDate":"2025-10-01","categories":[{"name":"Groceries","icon":"ShoppingCart","color":"#34E27A","total":12.5}],"phone":true,"income":20,"result":7.5}"##.utf8)

    /// Lock settings in a Keychain that fails as told, counting what was written.
    final class Storage: LockStorage {
        var state: LockState?
        var readFails = false
        var saveFails = false
        /// The save goes through, but the Keychain reports a failure all the same.
        var saveFailsAfterWriting = false
        var deleteFails = false
        private(set) var saves = 0
        private(set) var deletes = 0
        var writes: Int { saves + deletes }

        init(_ state: LockState? = nil) { self.state = state }

        func read() throws -> LockState? {
            if readFails { throw KeychainError(status: errSecInteractionNotAllowed) }
            return state
        }

        func save(_ state: LockState) throws {
            if saveFails { throw KeychainError(status: errSecIO) }
            saves += 1
            self.state = state
            if saveFailsAfterWriting { throw KeychainError(status: errSecIO) }
        }

        func delete() throws {
            if deleteFails { throw KeychainError(status: errSecIO) }
            deletes += 1
            state = nil
        }
    }

    /// Face ID that waits for the test's answer (`answer`), counting how often it was asked.
    final class HeldAuthenticator: LockAuthenticator {
        private(set) var asked = 0
        private var waiting: CheckedContinuation<LockAuthResult, Never>?
        var isWaiting: Bool { waiting != nil }
        var biometry: Biometry { .faceID }

        func canEvaluate(_ policy: LockPolicy) -> Bool { true }

        func authenticate(_ policy: LockPolicy, reason: String) async -> LockAuthResult {
            asked += 1
            return await withCheckedContinuation { waiting = $0 }
        }

        func answer(_ result: LockAuthResult) {
            let waiting = waiting
            self.waiting = nil
            waiting?.resume(returning: result)
        }

        /// Lets the main actor run until the prompt is up (a bounded number of turns, never a clock).
        func prompted() async throws {
            for _ in 0..<100 where !isWaiting { await Task.yield() }
            try #require(isWaiting, "Face ID was asked")
        }
    }

    /// Face ID that answers at once, counting how often it was asked.
    final class CountingAuthenticator: LockAuthenticator {
        var answer: LockAuthResult
        private(set) var asked = 0
        var biometry: Biometry { .faceID }
        init(answer: LockAuthResult) { self.answer = answer }
        func canEvaluate(_ policy: LockPolicy) -> Bool { true }
        func authenticate(_ policy: LockPolicy, reason: String) async -> LockAuthResult {
            asked += 1
            return answer
        }
    }

    /// Lets the main actor run until a code check is under way (a bounded number of turns, never a clock).
    static func checking(_ lock: AppLock) async throws {
        for _ in 0..<100 where !lock.isChecking { await Task.yield() }
        try #require(lock.isChecking, "a code is being checked")
    }
}
