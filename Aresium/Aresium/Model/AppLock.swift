import CommonCrypto
import Foundation
import LocalAuthentication
import Observation
import Security
import os

// MARK: - the code

/// The own code as it is kept: a salted PBKDF2-SHA256 hash, never the code itself.
nonisolated struct LockCodeHash: Codable, Equatable, Sendable {
    let salt: Data
    let hash: Data
    let rounds: Int

    static let defaultRounds = 310_000
    static let saltLength = 16
    static let hashLength = 32

    /// A new hash of `code` with a new random salt.
    static func make(_ code: String, rounds: Int = defaultRounds) -> LockCodeHash {
        var salt = Data(count: saltLength)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, saltLength, $0.baseAddress!) }
        precondition(status == errSecSuccess, "no random bytes for the lock's salt")
        return LockCodeHash(salt: salt, hash: derive(code, salt: salt, rounds: rounds), rounds: rounds)
    }

    /// Whether `code` is the one this hash was made from (compared in constant time).
    func matches(_ code: String) -> Bool {
        let candidate = Self.derive(code, salt: salt, rounds: rounds)
        guard candidate.count == hash.count else { return false }
        return zip(candidate, hash).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    /// PBKDF2 with HMAC-SHA256 (CommonCrypto).
    static func derive(_ code: String, salt: Data, rounds: Int) -> Data {
        var derived = Data(count: hashLength)
        let password = Array(code.utf8).map { CChar(bitPattern: $0) }
        let status = derived.withUnsafeMutableBytes { output in
            salt.withUnsafeBytes { saltBytes in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, password.count,
                                     saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                     CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(rounds),
                                     output.bindMemory(to: UInt8.self).baseAddress, hashLength)
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 failed")
        return derived
    }
}

nonisolated enum LockCode {
    static let length = 6

    /// Six digits, 0 to 9.
    static func isValid(_ code: String) -> Bool {
        code.count == length && code.allSatisfy { ("0"..."9").contains($0) }
    }
}

/// The digits typed into a code pad, six at most.
struct CodeEntry: Equatable {
    private(set) var digits = ""

    var isComplete: Bool { digits.count == LockCode.length }

    mutating func type(_ digit: Character) {
        guard digits.count < LockCode.length, ("0"..."9").contains(digit) else { return }
        digits.append(digit)
    }

    mutating func delete() { if !digits.isEmpty { digits.removeLast() } }
    mutating func clear() { digits = "" }
}

// MARK: - wrong codes

/// Wrong codes in a row and when the last one was typed. Kept with the settings in the Keychain, so a restart does not
/// reset them; a right code (or Face ID) does.
nonisolated struct WrongCodes: Codable, Equatable, Sendable {
    var count = 0
    var last: Date?

    /// The wait after `count` wrong codes in a row: none for the first four; after 5 one minute, then 5, 15 and from
    /// the 8th on 60 minutes (like the iPhone's own).
    static func wait(after count: Int) -> TimeInterval {
        switch count {
        case ..<5: 0
        case 5: 60
        case 6: 5 * 60
        case 7: 15 * 60
        default: 60 * 60
        }
    }

    /// How long until the next code may be typed (0: now).
    func remaining(now: Date) -> TimeInterval {
        guard let last else { return 0 }
        return max(0, last.addingTimeInterval(Self.wait(after: count)).timeIntervalSince(now))
    }

    /// The clock was set back before the last wrong code: the wait counts from now (it never grows longer than its
    /// own length, and setting the clock back never shortens it).
    func clockChecked(now: Date) -> WrongCodes {
        guard let last, now < last else { return self }
        return WrongCodes(count: count, last: now)
    }

    func adding(at now: Date) -> WrongCodes { WrongCodes(count: count + 1, last: now) }
}

// MARK: - when it locks

nonisolated enum LockTiming {
    /// Away longer than this locks again.
    static let awayLimit: TimeInterval = 10

    /// Coming back from the background (`leftAt`: when the app went there): more than 10 seconds away locks again; a
    /// clock that went backwards counts as long away. Being inactive without going to the background never sets
    /// `leftAt`, so it never locks.
    static func locksAgain(leftAt: Date?, now: Date) -> Bool {
        guard let leftAt else { return false }
        let away = now.timeIntervalSince(leftAt)
        return away > awayLimit || away < 0
    }
}

// MARK: - storage

/// Everything the lock keeps: whether Face ID is on, the own code's hash, the wrong codes in a row.
nonisolated struct LockState: Codable, Equatable, Sendable {
    var faceID = false
    var code: LockCodeHash?
    var wrong = WrongCodes()

    var isOn: Bool { faceID || code != nil }
}

protocol LockStorage {
    func read() throws -> LockState?
    func save(_ state: LockState) throws
    func delete() throws
}

/// Aresium's own Keychain item (its app id's group, never the shared one), readable after the iPhone's first unlock,
/// on this device only (not in backups that move to another iPhone).
struct LockKeychain: LockStorage {
    let service: String
    let account = "lock"
    /// `$(AppIdentifierPrefix)de.ares-empire.aresium`: the app's own group. Also used by earlier builds.
    let accessGroup: String

    init(service: String = "de.ares-empire.aresium.lock") {
        self.service = service
        let prefix = Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String ?? ""
        accessGroup = prefix + "de.ares-empire.aresium"
    }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: account, kSecAttrAccessGroup as String: accessGroup]
    }

    func read() throws -> LockState? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw KeychainError(status: status) }
        return try JSONDecoder().decode(LockState.self, from: data)
    }

    func save(_ state: LockState) throws {
        let attributes = [kSecValueData as String: try JSONEncoder().encode(state),
                          kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly] as [String: Any]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let status = SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil)
            guard status == errSecSuccess else { throw KeychainError(status: status) }
        } else if status != errSecSuccess { throw KeychainError(status: status) }
    }

    func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
    }
}

/// The lock in memory only: tests and the DEBUG samples.
final class MemoryLockStorage: LockStorage {
    var state: LockState?
    init(_ state: LockState? = nil) { self.state = state }
    func read() throws -> LockState? { state }
    func save(_ state: LockState) throws { self.state = state }
    func delete() throws { state = nil }
}

/// A file in the app's own container while a lock is set. The Keychain keeps its items when the app is deleted, the
/// container does not: a lock item without this file, in a container that had no Aresium storage folder when the app
/// started, is left from an earlier install and is removed, so a new install never opens with an old code
/// (`AppLock.load`).
nonisolated struct LockInstallMarker: Sendable {
    let url: URL

    /// The file's name in Aresium's storage folder (`PhoneStorage.root`); deleting the data keeps it.
    static let fileName = "lock-in-use"

    static var standard: LockInstallMarker {
        LockInstallMarker(url: URL.applicationSupportDirectory.appending(path: "Aresium/\(fileName)"))
    }

    /// Aresium's storage folder, which holds the marker (`Application Support/Aresium/`).
    var root: URL { url.deletingLastPathComponent() }

    /// Whether the file is there; throws when that can't be told (`FilePresence`).
    func isPresent() throws -> Bool { try FilePresence.exists(url) }

    /// Creates the file (on) or removes it (off), and checks it; throws when it could not be.
    func set(_ on: Bool) throws {
        if on {
            guard try !isPresent() else { return }
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            guard FileManager.default.createFile(atPath: url.path, contents: Data()), try isPresent() else {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
            }
        } else {
            try FilePresence.remove(url)
        }
    }
}

// MARK: - Face ID

/// Which unlock iOS is asked for.
nonisolated enum LockPolicy: Equatable, Sendable {
    /// Face ID (Touch ID) only: an own code is set, so the iPhone's code must not open Aresium.
    case biometrics
    /// Face ID, with the iPhone's code as the fallback (no own code).
    case biometricsOrIPhoneCode
}

enum LockAuthResult: Equatable {
    case success
    /// The person cancelled, chose the code instead, or iOS took the prompt away.
    case cancelled
    case failed
    /// Not possible on this iPhone now (`noIPhoneCode`: the iPhone has no code at all).
    case unavailable(noIPhoneCode: Bool)
}

nonisolated enum Biometry: Equatable, Sendable {
    case faceID, touchID, opticID, none
}

/// iOS's Face ID / Touch ID and code prompts, behind a protocol so tests and samples stand in for them.
protocol LockAuthenticator {
    var biometry: Biometry { get }
    func canEvaluate(_ policy: LockPolicy) -> Bool
    func authenticate(_ policy: LockPolicy, reason: String) async -> LockAuthResult
    func availability() async -> LockAvailability
}

nonisolated struct LockAvailability: Equatable, Sendable {
    var biometry: Biometry = .none
    /// The iPhone has a code, so Face ID can be turned on. It stays true while iOS has Face ID off for Aresium, since the
    /// code is the fallback (`isOffInIOS` tells that).
    var canUseFaceID = false
    /// The iPhone has Face ID, but iOS doesn't let Aresium use it: switched off in iOS's settings, or not allowed when iOS
    /// asked. Only for what is shown; what opens the lock never depends on it.
    var isOffInIOS = false
}

extension LockAvailability {
    /// From iOS's answers: the kind the iPhone has, and why Face ID alone can't be asked now (`biometryError`; nil: it
    /// can). Only `.biometryNotAvailable` on an iPhone that has Face ID is iOS's "off": no face set up yet
    /// (`.biometryNotEnrolled`) and too many failed tries (`.biometryLockout`) are different.
    nonisolated init(biometry: Biometry, biometryError: LAError.Code?, canUseFaceID: Bool) {
        self.init(biometry: biometry, canUseFaceID: canUseFaceID,
                  isOffInIOS: biometry != .none && biometryError == .biometryNotAvailable)
    }
}

extension LockAuthenticator {
    func availability() async -> LockAvailability {
        LockAvailability(biometry: biometry, canUseFaceID: canEvaluate(.biometricsOrIPhoneCode))
    }
}

struct DeviceAuthenticator: LockAuthenticator {
    nonisolated var biometry: Biometry { biometryAnswer().biometry }

    /// The kind the iPhone has and why it can't be asked now (nil: it can), from one context: iOS fills in the kind when
    /// it is asked for the policy, whatever it answers.
    nonisolated private func biometryAnswer() -> (biometry: Biometry, error: LAError.Code?) {
        let context = LAContext()
        var error: NSError?
        let allowed = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        let biometry: Biometry = switch context.biometryType {
        case .faceID: .faceID
        case .touchID: .touchID
        case .opticID: .opticID
        default: .none
        }
        return (biometry, allowed ? nil : (error as? LAError)?.code)
    }

    nonisolated func canEvaluate(_ policy: LockPolicy) -> Bool {
        LAContext().canEvaluatePolicy(Self.policy(policy), error: nil)
    }

    @concurrent
    nonisolated func availability() async -> LockAvailability {
        PickerTiming.measure("settings.lockAvailability") {
            let answer = biometryAnswer()
            return LockAvailability(biometry: answer.biometry, biometryError: answer.error,
                                    canUseFaceID: canEvaluate(.biometricsOrIPhoneCode))
        }
    }

    func authenticate(_ policy: LockPolicy, reason: String) async -> LockAuthResult {
        let context = LAContext()
        // With an own code the keypad is the fallback, right under the prompt: no "Enter Password" button.
        if policy == .biometrics { context.localizedFallbackTitle = "" }
        SystemPrompt.begin()
        defer { SystemPrompt.end() }
        do {
            return try await context.evaluatePolicy(Self.policy(policy), localizedReason: reason) ? .success : .failed
        } catch let error as LAError {
            switch error.code {
            case .passcodeNotSet: return .unavailable(noIPhoneCode: true)
            case .biometryNotAvailable, .biometryNotEnrolled, .biometryLockout: return .unavailable(noIPhoneCode: false)
            case .authenticationFailed: return .failed
            default: return .cancelled
            }
        } catch {
            return .cancelled
        }
    }

    nonisolated private static func policy(_ policy: LockPolicy) -> LAPolicy {
        policy == .biometrics ? .deviceOwnerAuthenticationWithBiometrics : .deviceOwnerAuthentication
    }
}

// MARK: - the lock

/// The lock's state for the whole app (one per launch, `AresiumApp`; a language restart keeps it). The lock window
/// (`LockWindow`) shows `LockScreen` while `isLocked`; Settings changes it through the methods below.
///
/// One thing decides what opens: `knowledge`, read from the Keychain. Anything it can't be sure of is `.unknown`, which
/// opens nothing (no Face ID, no code; only Retry or "Forgot the code?"). The widgets get amounts only while it is
/// `.off` (`WidgetGate`). Every answer to a Face ID or code prompt belongs to an epoch (`authEpoch`); going to the
/// background, "Forgot the code?", reading the settings again and every saved change of the lock start a new one, and an
/// answer from an earlier one opens, counts and saves nothing.
@MainActor @Observable
final class AppLock {
    enum CodeResult: Equatable {
        case right, wrong
        /// Too many wrong codes: nothing was checked.
        case waiting
        /// The lock changed while the code was checked (the app went to the background, "Forgot the code?" started, the
        /// settings were read again), or it takes no code now: nothing was counted or opened.
        case stale
    }

    /// What is known about the lock.
    enum Knowledge: Equatable {
        /// The Keychain holds no lock: its read found none, or its delete succeeded.
        case off
        /// A lock read from the Keychain, with its install marker: locked until Face ID or the code opens it.
        case on
        /// Anything else (a read, decode or marker lookup that failed, a delete that failed): locked, and only Retry or
        /// "Forgot the code?" can change it.
        case unknown
    }

    private(set) var knowledge: Knowledge = .unknown
    private(set) var lockOffNoticePending = false
    @ObservationIgnored private var checkingLaunchLock = true
    @ObservationIgnored private var openedEmpty = false

    private var noticeFile: LockInstallMarker? {
        marker.map { LockInstallMarker(url: $0.root.appending(path: "lock-off-notice")) }
    }

    /// The opening count includes payments from files left out of the dashboard. The store can open before Retry.
    func storeOpened(payments: Int) {
        openedEmpty = payments == 0
        if openedEmpty { endLockOffNotice() }
    }

    func endLockOffNotice() {
        lockOffNoticePending = false
        do { try noticeFile?.set(false) }
        catch { Self.log.error("the lock notice could not be cleared") }
    }

    /// Notice storage never decides whether the app locks. Keep the original marker if recording the notice fails.
    private func foundNoLock() {
        guard checkingLaunchLock, !openedEmpty, let marker, let noticeFile else {
            setMarker(false)
            return
        }
        do {
            if try marker.isPresent() {
                try noticeFile.set(true)
                setMarker(false)
            }
            lockOffNoticePending = try noticeFile.isPresent()
        } catch {
            Self.log.error("the lock notice could not be recorded")
        }
    }

    private(set) var isLocked = false
    private(set) var faceID = false
    private(set) var hasCode = false
    private(set) var wrong = WrongCodes()
    /// A code is being checked (PBKDF2 takes about a tenth of a second).
    private(set) var isChecking = false
    /// iOS's Face ID or code prompt is up.
    private(set) var isAuthenticating = false
    /// "Forgot the code?" is deleting Aresium's data: no Face ID or code counts until it ends.
    private(set) var isRecovering = false
    private(set) var availability = LockAvailability()
    var isOn: Bool { faceID || hasCode }
    /// The widgets and messages show no numbers: a lock is on, or it can't be told that none is.
    var hidesAmounts: Bool { knowledge != .off }
    /// The settings can't be read (before the iPhone's first unlock), or the lock not removed after "Forgot the code?".
    var unreadable: Bool { knowledge == .unknown }

    /// Told when `isLocked` changes (the lock window shows or hides).
    @ObservationIgnored var lockedChanged: ((Bool) -> Void)?
    @ObservationIgnored var messagePrivacyChanged: ((Bool) -> Void)?
    /// Told once when a reset whose Keychain delete failed is finished by Retry (`PhoneStoreHolder` opens the store).
    @ObservationIgnored var resetFinished: (() -> Void)?
    @ObservationIgnored let authenticator: any LockAuthenticator
    @ObservationIgnored private let storage: any LockStorage
    @ObservationIgnored private let marker: LockInstallMarker?
    @ObservationIgnored private let widget: WidgetSnapshotPublisher?
    @ObservationIgnored private let rounds: Int
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var code: LockCodeHash?
    /// Starts anew whenever an earlier Face ID or code answer must no longer count (see the type's note).
    @ObservationIgnored private(set) var authEpoch = 0
    /// Whether Aresium's storage folder was there when this launch began, before the store or the outbox could make it
    /// (nil: it could not be told, or there is no marker). Every read in this launch decides from it.
    @ObservationIgnored private let rootAtLaunch: Bool?
    /// The settings were read once in this launch: from then on the wrong codes in memory are the ones that count.
    @ObservationIgnored private var readOnce = false
    /// The widgets got what `hidesAmounts` says; tried again at the next foreground while not.
    @ObservationIgnored private var widgetSynced = true
    /// "Forgot the code?" deleted the data but not yet the Keychain item: Retry deletes it.
    @ObservationIgnored private var resetPending = false
    /// When the app went to the background (nil while it is in front).
    @ObservationIgnored private var leftAt: Date?
    /// Face ID was offered once for this lock already (it is not asked again by itself).
    @ObservationIgnored private var offeredBiometrics = false
    @ObservationIgnored private var availabilityTask: Task<Void, Never>?
    private static let log = Logger(subsystem: "de.ares-empire.aresium", category: "lock")

    /// - Parameters:
    ///   - marker: the install marker (nil: tests and samples, which have no earlier install).
    ///   - widget: the widgets' publisher, whose gate the lock opens and closes (nil: tests and samples).
    ///   - rounds: PBKDF2 rounds for a new code.
    init(storage: any LockStorage, marker: LockInstallMarker?, authenticator: any LockAuthenticator,
         widget: WidgetSnapshotPublisher?, rounds: Int = LockCodeHash.defaultRounds, now: @escaping () -> Date = Date.init) {
        self.storage = storage
        self.marker = marker
        self.authenticator = authenticator
        self.widget = widget
        self.rounds = rounds
        self.now = now
        rootAtLaunch = marker.flatMap { try? FilePresence.exists($0.root) }
        load()
        isLocked = hidesAmounts                     // locks at launch
        Task { [weak self] in await self?.refreshAvailability() }
    }

    var biometry: Biometry { availability.biometry }

    /// Face ID can unlock now (with an own code: Face ID alone; without: Face ID or the iPhone's code).
    var policy: LockPolicy { hasCode ? .biometrics : .biometricsOrIPhoneCode }

    /// Whether the Face ID row can be turned on: the iPhone has a code (Face ID needs one, and it is the fallback).
    var canUseFaceID: Bool { availability.canUseFaceID }

    /// iOS doesn't let Aresium use Face ID, and the switch here has no effect or can't be turned on for it: Settings says
    /// so and leads to iOS's settings.
    var isFaceIDOffInIOS: Bool {
        LockWording.isOffInIOS(faceID: faceID, hasCode: hasCode, availability: availability)
    }

    /// The lock screen's button for iOS's prompt (nil: none).
    var unlockButton: LockUnlockButton? { .shown(faceID: faceID, hasCode: hasCode, availability: availability) }

    /// Views read only this snapshot. Refresh on opening Settings and foreground, including a change in iOS Settings.
    /// Coalesce overlapping requests; a render never creates an LAContext or talks to the authentication service.
    func refreshAvailability() async {
        if let availabilityTask { await availabilityTask.value; return }
        let task = Task {
            let value = await authenticator.availability()
            if availability != value { availability = value }
            availabilityTask = nil
        }
        availabilityTask = task
        await task.value
    }

    /// How long until the next code may be typed (0: now).
    func remainingWait() -> TimeInterval { wrong.remaining(now: now()) }

    // MARK: reading and saving

    /// Reads the lock from the Keychain into `knowledge`, starts a new epoch and tells the widgets.
    private func load() {
        authEpoch += 1
        knowledge = read()
        if knowledge != .unknown { checkingLaunchLock = false }
        if knowledge == .on { endLockOffNotice() }
        syncWidget()
    }

    /// What the Keychain holds now, put into the fields. No item: `.off`. An item with its marker: `.on`. An item
    /// without its marker is left from an earlier install and removed when Aresium's storage folder was not there at
    /// launch (a new install); when it was, the item is kept as `.on` and the marker written again (version 1.2 wrote
    /// the marker only after saving the item, and best-effort). Any error, a storage folder that could not be looked up
    /// included, is `.unknown`.
    private func read() -> Knowledge {
        let wrongInMemory = wrong
        do {
            guard let state = try storage.read(), state.isOn else {
                apply(LockState())
                foundNoLock()
                return .off
            }
            if let marker, try !marker.isPresent() {
                switch rootAtLaunch {
                case false?:
                    try storage.delete()
                    apply(LockState())
                    Self.log.notice("a lock left by an earlier install was removed")
                    return .off
                case true?:
                    Self.log.notice("a lock without its install marker is kept: Aresium's storage folder is there")
                    setMarker(true)
                case nil:
                    throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: marker.root.path])
                }
            }
            apply(state)
            if readOnce { wrong = wrongInMemory }        // a wrong code counted here whose save failed still counts
            readOnce = true
            return .on
        } catch {
            Self.log.error("the lock's settings could not be read: \(String(describing: error), privacy: .public)")
            return .unknown
        }
    }

    /// Reads the settings again after a save failed, instead of putting back what was there: the widgets and the lock
    /// follow what the Keychain holds now. Settings that can't be read lock the app.
    private func reload() {
        load()
        if knowledge == .unknown { setLocked(true) }
    }

    /// The install marker as the lock is; a failure is only logged (a marker without a lock opens nothing).
    private func setMarker(_ on: Bool) {
        do { try marker?.set(on) }
        catch { Self.log.error("the lock's install marker was not changed: \(String(describing: error), privacy: .public)") }
    }

    private func apply(_ state: LockState) {
        faceID = state.faceID
        code = state.code
        hasCode = state.code != nil
        wrong = state.wrong
    }

    private var state: LockState { LockState(faceID: faceID, code: code, wrong: wrong) }

    /// Saves the lock as it is in memory.
    /// - Turning it on: the install marker first, then the widgets lose their amounts (checked), then the Keychain
    ///   item. Either failing saves nothing and throws: a lock is never kept without its marker or beside amounts.
    /// - Changing a saved lock (Face ID, the code, wrong codes): the Keychain item; then the marker and the widgets,
    ///   best-effort, so a widget error never stops a wrong code being counted.
    /// - Turning it off: the Keychain item goes, then the marker, and the widgets' gate opens.
    /// Nothing is saved over settings that can't be read.
    private func save() throws {
        switch (knowledge, isOn) {
        case (.unknown, _):
            throw LockError.changed
        case (.off, true):
            try marker?.set(true)
            try widget?.hideAmounts()
            try storage.save(state)
            knowledge = .on
            endLockOffNotice()
            readOnce = true
            widgetSynced = true
            messagePrivacyChanged?(true)
        case (.on, true):
            try storage.save(state)
            setMarker(true)
            syncWidget()
        case (_, false):
            try storage.delete()
            knowledge = .off
            endLockOffNotice()
            setMarker(false)
            syncWidget()
        }
    }

    /// Tells the messages and the widgets what `hidesAmounts` says: hidden, the widgets' gate closes and their
    /// snapshot goes; otherwise the gate opens (and the dashboard publishes again). A failure is tried again at the next
    /// foreground; the gate is closed meanwhile.
    private func syncWidget() {
        messagePrivacyChanged?(hidesAmounts)
        guard let widget else { return }
        do {
            if hidesAmounts { try widget.hideAmounts() } else { try widget.allowAmounts() }
            widgetSynced = true
        } catch {
            widgetSynced = false
            Self.log.error("the widgets were not told about the lock: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: locking

    private func setLocked(_ locked: Bool) {
        guard locked != isLocked else { return }
        isLocked = locked
        if locked { offeredBiometrics = false }
        lockedChanged?(locked)
    }

    /// The scene went to the background: an answer to a Face ID or code prompt from before no longer counts.
    func enteredBackground() {
        leftAt = now()
        authEpoch += 1
    }

    /// The scene comes back from the background, before it is shown: more than 10 seconds away locks again.
    func willEnterForeground() {
        retryReadingSettings()
        if !widgetSynced { syncWidget() }
        if hidesAmounts && LockTiming.locksAgain(leftAt: leftAt, now: now()) { setLocked(true) }
        leftAt = nil
    }

    /// The scene is active (shown and taking touches): while locked with Face ID on, Face ID is offered once by itself.
    /// Becoming active (a Face ID or code prompt going away included) never starts a new epoch.
    func becameActive() {
        Task { [weak self] in await self?.refreshAvailability() }
        retryReadingSettings()
        if !widgetSynced { syncWidget() }
        guard isLocked, faceID, knowledge == .on, !isRecovering, !offeredBiometrics, !isAuthenticating else { return }
        offeredBiometrics = true
        Task { await unlockWithBiometrics() }
    }

    /// Retry, while the settings can't be read: finishes a reset whose Keychain delete failed, or reads them again;
    /// with no lock after all, the app opens. Also tried at every return to the app.
    func retryReadingSettings() {
        guard knowledge == .unknown, !isRecovering else { return }
        if resetPending { finishReset(); return }
        load()
        if knowledge == .off { setLocked(false) }
    }

    // MARK: unlocking

    /// Face ID (or, without an own code, the iPhone's code).
    func unlockWithBiometrics() async {
        guard isLocked, faceID, knowledge == .on, !isRecovering, !isAuthenticating else { return }
        let epoch = authEpoch
        isAuthenticating = true
        let result = await authenticator.authenticate(policy, reason: String(localized: "Unlock Aresium"))
        isAuthenticating = false
        switch result {
        case .success:
            unlock(epoch: epoch)
        case .unavailable(noIPhoneCode: true) where !hasCode:
            Self.log.notice("the lock opens: this iPhone has no code any more")
            unlock(epoch: epoch)
        default:
            break
        }
    }

    /// A code typed on the lock screen: the right one opens Aresium.
    @discardableResult
    func enterCode(_ typed: String) async -> CodeResult {
        let epoch = authEpoch
        let result = await check(typed)
        if result == .right, !unlock(epoch: epoch) { return .stale }
        return result
    }

    /// Opens the app for an answer from `epoch`, only while that epoch lasts and the lock is known to be on.
    @discardableResult
    private func unlock(epoch: Int) -> Bool {
        guard epoch == authEpoch, knowledge == .on, !isRecovering else { return false }
        if wrong.count > 0 {
            wrong = WrongCodes()
            try? save()
        }
        setLocked(false)
        return true
    }

    /// Checks a code against the own code, counting wrong ones (the lock screen, and changing or removing the code in
    /// Settings, so neither can be used to try codes faster). An answer that comes back in a new epoch, or to a lock
    /// that changed meanwhile, counts and saves nothing (`.stale`).
    func check(_ typed: String) async -> CodeResult {
        guard knowledge == .on, !isRecovering else { return .stale }
        guard let code, !isChecking else { return .wrong }
        let epoch = authEpoch
        let checked = wrong.clockChecked(now: now())
        if checked != wrong {
            wrong = checked
            try? save()
        }
        guard remainingWait() == 0 else { return .waiting }
        isChecking = true
        let right = await Task.detached { LockCode.isValid(typed) && code.matches(typed) }.value
        isChecking = false
        guard epoch == authEpoch, knowledge == .on, !isRecovering, self.code == code else { return .stale }
        if right {
            if wrong.count > 0 { wrong = WrongCodes(); try? save() }
            return .right
        }
        wrong = wrong.adding(at: now())
        do { try save() } catch { Self.log.error("the wrong code was not saved: \(String(describing: error), privacy: .public)") }
        return .wrong
    }

    // MARK: Settings

    /// Turns Face ID on or off. Turning it on asks Face ID once (so it is known to work); turning it off while it is the
    /// whole lock asks it too (the lock is not taken away by someone else holding the open app). Returns whether it
    /// changed.
    @discardableResult
    func setFaceID(_ on: Bool) async -> Bool {
        guard on != faceID, knowledge != .unknown, !isRecovering, !isAuthenticating else { return false }
        if on || !hasCode {
            let epoch = authEpoch, expected = knowledge
            isAuthenticating = true
            let result = await authenticator.authenticate(policy, reason: on ? String(localized: "Turn on the lock")
                                                                             : String(localized: "Turn off the lock"))
            isAuthenticating = false
            guard result == .success, epoch == authEpoch, knowledge == expected, !isRecovering, on != faceID else {
                return false
            }
        }
        faceID = on
        do { try save() } catch {
            Self.log.error("the Face ID setting was not saved: \(String(describing: error), privacy: .public)")
            reload()
            return false
        }
        authEpoch += 1
        return true
    }

    /// Sets (or replaces) the own code. `proof`: the epoch in which the current code was checked, when there was one
    /// (`LockCodeChange`); a new epoch since then refuses it (`LockError.changed`), as does one that starts while the
    /// new code is hashed.
    func setCode(_ new: String, proof: Int? = nil) async throws {
        guard LockCode.isValid(new) else { throw LockError.invalidCode }
        let epoch = proof ?? authEpoch, expected = knowledge
        guard epoch == authEpoch, knowledge != .unknown, !isRecovering else { throw LockError.changed }
        let rounds = rounds
        let hash = await Task.detached { LockCodeHash.make(new, rounds: rounds) }.value
        guard epoch == authEpoch, knowledge == expected, !isRecovering else { throw LockError.changed }
        let counted = wrong
        code = hash
        hasCode = true
        wrong = WrongCodes()
        do { try save() } catch {
            wrong = counted                         // the wrong codes in memory still count (`read`)
            reload()
            throw error
        }
        authEpoch += 1
    }

    /// Removes the own code (the caller has checked it, in the epoch `proof`). With Face ID still on, Face ID with the
    /// iPhone's code locks.
    func removeCode(proof: Int? = nil) throws {
        guard proof.map({ $0 == authEpoch }) ?? true, knowledge == .on, !isRecovering else { throw LockError.changed }
        let counted = wrong
        code = nil
        hasCode = false
        wrong = WrongCodes()
        do { try save() } catch {
            wrong = counted                         // the wrong codes in memory still count (`read`)
            reload()
            throw error
        }
        authEpoch += 1
    }

    // MARK: "Forgot the code?"

    /// "Forgot the code?" started (`PhoneStoreHolder.deleteLocalDataAndReset`): no Face ID or code answer counts from
    /// here on, one to an earlier prompt included.
    func beginRecovery() {
        isRecovering = true
        authEpoch += 1
    }

    /// "Forgot the code?" ended, whether or not it went through.
    func endRecovery() {
        isRecovering = false
    }

    /// After Aresium's data on this iPhone was deleted and checked gone: the Keychain item goes, then the marker, and
    /// the app opens. When the item can't be removed, it stays locked on the screen for settings that can't be read,
    /// and Retry deletes it again (the marker stays meanwhile, so a new launch asks for the code). Returns whether the
    /// lock is gone.
    @discardableResult
    func reset() -> Bool {
        resetPending = true
        authEpoch += 1
        return finishReset()
    }

    @discardableResult
    private func finishReset() -> Bool {
        do { try storage.delete() } catch {
            Self.log.error("the lock was not deleted: \(String(describing: error), privacy: .public)")
            knowledge = .unknown
            syncWidget()
            setLocked(true)
            return false
        }
        resetPending = false
        checkingLaunchLock = false
        endLockOffNotice()
        apply(LockState())
        knowledge = .off
        authEpoch += 1
        setMarker(false)
        syncWidget()
        setLocked(false)
        let finished = resetFinished
        resetFinished = nil
        finished?()
        return true
    }
}

nonisolated enum LockError: LocalizedError, Equatable {
    case invalidCode
    /// The lock changed while this was being done (the app went to the background, "Forgot the code?" started, the
    /// settings were read again), or its settings can't be read: nothing was saved.
    case changed

    var errorDescription: String? {
        switch self {
        case .invalidCode: String(localized: "The code needs 6 digits.")
        case .changed: String(localized: "The lock changed meanwhile. Start again.")
        }
    }
}

#if DEBUG
// MARK: - samples

/// iOS's prompts in the samples and tests: never shown; Face ID answers as told.
struct SampleAuthenticator: LockAuthenticator {
    var biometry: Biometry = .faceID
    var available = true
    /// iOS has Face ID off for Aresium (`-sampleFaceIDOff`).
    var offInIOS = false
    var answer: LockAuthResult = .cancelled

    func canEvaluate(_ policy: LockPolicy) -> Bool { available }
    func availability() async -> LockAvailability {
        LockAvailability(biometry: biometry, biometryError: offInIOS ? .biometryNotAvailable : nil, canUseFaceID: available)
    }
    func authenticate(_ policy: LockPolicy, reason: String) async -> LockAuthResult { answer }
}

/// Lock settings that can't be read (`-sampleLock unreadable`): the screen with Retry and "Forgot the code?".
final class UnreadableLockStorage: LockStorage {
    func read() throws -> LockState? { throw KeychainError(status: errSecInteractionNotAllowed) }
    func save(_ state: LockState) throws { throw KeychainError(status: errSecInteractionNotAllowed) }
    func delete() throws {}
}

extension AppLock {
    /// The lock for this launch: Aresium's Keychain item, the install marker, iOS's Face ID and the App Group's widget
    /// flag; in tests and samples a lock in memory, off unless `-sampleLock faceID|code|both` (the code is 123456)
    /// asks for one (`-sampleUnlocked`: open at launch, for Settings; `-sampleWrongCodes <n>`: n wrong codes just now;
    /// `-sampleLock unreadable`: settings that can't be read; `-sampleFaceIDOff`: iOS has Face ID off for Aresium).
    static func forLaunch(arguments: [String] = LaunchArguments.current) -> AppLock {
        func value(_ name: String) -> String? {
            guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1]
        }
        let sample = arguments.contains("-sampleData") || arguments.contains("-samplePhone")
            || arguments.contains("-samplePhoneEmpty")
        guard DebugLaunch.isTesting || sample || arguments.contains("-sampleLock") else { return .device() }
        var state = LockState()
        switch value("-sampleLock") {
        case "faceID": state.faceID = true
        case "code": state.code = LockCodeHash.make("123456", rounds: 1_000)
        case "both":
            state.faceID = true
            state.code = LockCodeHash.make("123456", rounds: 1_000)
        default: break
        }
        if let wrong = value("-sampleWrongCodes").flatMap(Int.init) {
            state.wrong = WrongCodes(count: wrong, last: .now)
        }
        let authenticator: any LockAuthenticator = arguments.contains("-settingsTimings")
            ? DeviceAuthenticator() : SampleAuthenticator(offInIOS: arguments.contains("-sampleFaceIDOff"))
        let storage: any LockStorage = value("-sampleLock") == "unreadable" ? UnreadableLockStorage()
            : MemoryLockStorage(state.isOn ? state : nil)
        let lock = AppLock(storage: storage, marker: nil, authenticator: authenticator, widget: nil, rounds: 1_000)
        if arguments.contains("-sampleUnlocked") { lock.setLocked(false) }
        return lock
    }
}
#else
extension AppLock {
    static func forLaunch() -> AppLock { .device() }
}
#endif

extension AppLock {
    /// The real lock: Aresium's Keychain item, the install marker, iOS's Face ID, the widgets' shared gate.
    static func device() -> AppLock {
        AppLock(storage: LockKeychain(), marker: .standard, authenticator: DeviceAuthenticator(), widget: .live)
    }
}
