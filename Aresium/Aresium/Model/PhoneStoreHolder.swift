import Foundation
import Observation
import os

/// Opens and holds the iPhone's store. Deleting the local data opens an empty store in its place.
@MainActor @Observable
final class PhoneStoreHolder {
    enum State: Equatable {
        case opening
        case failed(String)
        case open
    }

    private(set) var state: State = .opening
    private(set) var phone: PhoneBackend?
    let dashboard: DashboardStore
    @ObservationIgnored private let imports: ImportStore?
    @ObservationIgnored private let outbox: BankOutbox?
    @ObservationIgnored weak var launchLock: AppLock?
    @ObservationIgnored var onStoreDeletionStarted: (() -> Void)?
    @ObservationIgnored var onStoreDeleted: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var storage: PhoneStorage
    @ObservationIgnored private let makeEngine: () async throws -> AresiumEngine
    @ObservationIgnored private let openStore: (PhoneStorage) async throws -> PhoneLedger
    @ObservationIgnored private let deleteStore: (PhoneStorage) throws -> Void
    @ObservationIgnored private var engine: AresiumEngine?
    @ObservationIgnored private var opening: Task<PhoneBackend, Error>?
    @ObservationIgnored private var openingBackend: PhoneBackend?
    @ObservationIgnored private var deletion: Task<Void, Error>?
    /// "Forgot the code?" runs, or it deleted the data and waits for the lock to go: the store stays closed (no Try
    /// again, also not at a return to the app) until the lock is gone.
    @ObservationIgnored private var recovering = false
    @ObservationIgnored private var awaitingReset = false
    /// Results from before deletion must never change the new store's state, even on failure.
    @ObservationIgnored let storeGeneration = StoreWorkGeneration()
    @ObservationIgnored private var fixed = false
    #if DEBUG
    @ObservationIgnored var configureOpeningBackend: ((PhoneBackend) -> Void)?
    #endif
    private static let log = Logger(subsystem: "de.ares-empire.aresium", category: "storage")

    init(dashboard: DashboardStore, imports: ImportStore? = nil, outbox: BankOutbox? = nil,
         defaults: UserDefaults = .standard, storage: PhoneStorage = .standard,
         openStore: @escaping (PhoneStorage) async throws -> PhoneLedger = { storage in
             try await Task.detached { try storage.open() }.value
         },
         deleteStore: @escaping (PhoneStorage) throws -> Void = { try $0.delete() },
         makeEngine: @escaping () async throws -> AresiumEngine = { try await AresiumEngine.bundledForPhone() }) {
        self.dashboard = dashboard
        self.imports = imports
        self.outbox = outbox
        self.defaults = defaults
        self.storage = storage
        self.openStore = openStore
        self.deleteStore = deleteStore
        self.makeEngine = makeEngine
    }

    func start() async {
        guard !fixed, state == .opening, deletion == nil, !recovering, !awaitingReset else { return }
        await open()
    }

    var canRetry: Bool {
        guard case .failed = state else { return false }
        return !fixed
    }

    func retry() async {
        guard canRetry, deletion == nil, !recovering, !awaitingReset else { return }
        state = .opening
        await open()
    }

    private func open() async {
        let generation = storeGeneration.current
        let task: Task<PhoneBackend, Error>
        if let opening {
            task = opening
        } else {
            let storage = storage
            task = Task {
                let engine: AresiumEngine
                if let existing = self.engine { engine = existing }
                else { engine = try await self.makeEngine() }
                try Task.checkCancellation()
                self.engine = engine
                let ledger = try await openStore(storage)
                guard !Task.isCancelled else {
                    await ledger.end()
                    throw CancellationError()
                }
                let backend = PhoneBackend(ledger: ledger, engine: engine, defaults: defaults)
                openingBackend = backend
                #if DEBUG
                configureOpeningBackend?(backend)
                #endif
                try await backend.load()
                return backend
            }
            opening = task
        }
        let result = await task.result
        var home: HomeCurrency?
        if case .success(let phone) = result { home = try? await phone.ledger.homeCurrency() }
        guard generation == storeGeneration.current, state == .opening else { return }
        opening = nil
        openingBackend = nil
        switch result {
        case .success(let phone):
            self.phone = phone
            launchLock?.storeOpened(payments: phone.summary.payments)
            dashboard.use(phone, home: home)
            state = .open
            await dashboard.reload()
        case .failure(let error):
            reportFailure(error)
        }
    }

    private func reportFailure(_ error: Error) {
        Self.log.error("the phone's store did not open: \(String(describing: error), privacy: .public)")
        state = .failed(error.localizedDescription)
    }

    /// Settings' "Delete Aresium data on this iPhone": deletes the data, checked gone, then opens an empty store.
    func deleteLocalData() async throws {
        try await deleteLocalData(reopen: true)
    }

    /// Deletes the data: the store's files (`PhoneStorage.delete`, checked gone), the messages, the sums and the
    /// widgets' snapshot (checked gone); throws when any of it is not, and the holder shows the failure. `reopen`:
    /// an empty store opens afterwards.
    private func deleteLocalData(reopen: Bool) async throws {
        if let deletion { return try await deletion.value }
        storeGeneration.advance()
        let oldOpening = opening
        let old = phone ?? openingBackend
        opening = nil
        openingBackend = nil
        phone = nil
        old?.end()
        // Invalidate before any await. The scheduler is drained after the ledger has ended.
        let messages = dashboard.messages
        messages?.beginDeletion()
        outbox?.beginDeletion()
        dashboard.use(nil)
        imports?.storeDeletionStarted()
        onStoreDeletionStarted?()
        state = .opening
        oldOpening?.cancel()

        let task = Task {
            if let old { await old.ledger.end() }
            // An open on a detached task may still be touching the files.
            _ = await oldOpening?.result
            await messages?.idle()
            // First, as anything after it can fail: an answer about these accounts says nothing about the next ones.
            CardPurchaseAnswer.write(nil, to: defaults)
            do { try deleteStore(storage) }
            catch {
                messages?.resumeAfterDeletion()
                outbox?.resumeAfterDeletion(deleted: false)
                reportFailure(error)
                throw error
            }
            launchLock?.endLockOffNotice()
            await messages?.deleteAll()
            dashboard.sums.deleteAll()
            imports?.storeDeleted()
            onStoreDeleted?()
            messages?.resumeAfterDeletion()
            outbox?.resumeAfterDeletion(deleted: true)
            // The widgets' numbers go too, checked gone: "Forgot the code?" removes the lock only after they did.
            do { try dashboard.widgetPublisher.clear() }
            catch {
                reportFailure(error)
                throw error
            }
            Self.log.notice("the phone's store was deleted")
            if reopen { await open() }
        }
        deletion = task
        defer { deletion = nil }
        try await task.value
    }

    /// "Forgot the code?": while it runs no Face ID or code answer counts (`AppLock.beginRecovery`) and the store stays
    /// closed. The data is deleted and checked gone, the widgets' snapshot included; only then the lock goes, and then
    /// an empty store opens. A failed deletion keeps the lock (and throws). A lock whose Keychain item can't be
    /// removed stays on the screen for unreadable settings, and its Retry removes it; the store opens then.
    func deleteLocalDataAndReset(_ lock: AppLock) async throws {
        lock.beginRecovery()
        recovering = true
        defer {
            recovering = false
            lock.endRecovery()
        }
        try await deleteLocalData(reopen: false)
        guard lock.reset() else {
            awaitingReset = true
            lock.resetFinished = { [weak self] in
                guard let self else { return }
                awaitingReset = false
                Task { await self.open() }
            }
            return
        }
        await open()
    }

    #if DEBUG
    func debugShow(_ state: State) { self.state = state }

    /// Samples keep their own data and never open the live store.
    func holdForSample() { fixed = true }
    #endif

    func showFixed(_ phone: PhoneBackend, storage: PhoneStorage) async {
        fixed = true
        let home = try? await phone.ledger.homeCurrency()
        self.storage = storage
        self.phone = phone
        dashboard.use(phone, home: home)
        state = .open
        await dashboard.reload()
    }
}
