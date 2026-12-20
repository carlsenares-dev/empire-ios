import WidgetKit
import Foundation

/// Whether the widgets may get amounts. Closed from the start, so nothing is published before the lock has read its
/// settings; only the lock opens it, once the Keychain holds no lock (`AppLock.knowledge == .off`). The App Group's
/// one (`live`) is shared by the lock and the dashboard, so the lock's decision reaches every publish in memory, never
/// through a file. The tour and tests have their own.
@MainActor
final class WidgetGate {
    static let live = WidgetGate()

    private(set) var allowsAmounts: Bool
    private var whenOpened: [() -> Void] = []

    /// - Parameter allowsAmounts: open from the start (the tour's and tests' own gates only).
    init(allowsAmounts: Bool = false) {
        self.allowsAmounts = allowsAmounts
    }

    /// Runs `action` each time the gate opens (the dashboard publishes what it shows again).
    func onOpen(_ action: @escaping () -> Void) {
        whenOpened.append(action)
    }

    fileprivate func open() {
        guard !allowsAmounts else { return }
        allowsAmounts = true
        whenOpened.forEach { $0() }
    }

    fileprivate func close() {
        allowsAmounts = false
    }
}

@MainActor
struct WidgetSnapshotPublisher {
    let store: WidgetSnapshotStore
    let gate: WidgetGate
    var reloadTimelines: () -> Void

    /// - Parameter gate: a closed gate of its own unless given (the App Group's is `live`).
    init(store: WidgetSnapshotStore = WidgetSnapshotStore(), gate: WidgetGate = WidgetGate(),
         reloadTimelines: @escaping () -> Void = { WidgetCenter.shared.reloadAllTimelines() }) {
        self.store = store
        self.gate = gate
        self.reloadTimelines = reloadTimelines
    }

    /// The App Group's files through the shared gate: the lock's and the live dashboard's.
    static var live: Self { Self(gate: .live) }

    /// A folder and an open gate of its own (samples and tests).
    static func temporary() -> Self {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("widget-" + UUID().uuidString)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return Self(store: WidgetSnapshotStore(directory: directory), gate: WidgetGate(allowsAmounts: true),
                    reloadTimelines: {})
    }

    /// Saves the dashboard's numbers for the widgets, only through an open gate; closed, it hides them again
    /// (`hideAmounts`), whatever the flag file says.
    func publish(_ dashboard: Dashboard) throws {
        guard gate.allowsAmounts else { return try hideAmounts() }
        if let snapshot = WidgetSnapshot(dashboard: dashboard) { try store.save(snapshot) }
        else { try store.delete() }
        reloadTimelines()
    }

    /// The lock is on, or its settings can't be read: the gate closes, the snapshot goes (checked gone, also one that
    /// can't be read), then the flag says "Locked". Removing comes first, as it works on a full disk; the flag is
    /// written even when removing failed, so the widgets show "Locked" over a snapshot that stayed. Throws when the
    /// snapshot can't be removed or the flag not written; the gate stays closed either way. Reloads the widgets when
    /// something changed.
    func hideAmounts() throws {
        gate.close()
        let had = store.hasSnapshotFile
        var failure: (any Error)?
        do { try store.delete() } catch { failure = error }
        let flagChanged = !store.isLocked
        if flagChanged {
            do { try store.saveLocked(true) } catch { failure = failure ?? error }
        }
        if had || flagChanged { reloadTimelines() }
        if let failure { throw failure }
    }

    /// No lock: the flag goes back to "not locked" (written only when a flag file says otherwise, so an app that never
    /// had a lock writes nothing), then the gate opens. Throws when the flag can't be written; the gate stays closed.
    func allowAmounts() throws {
        if store.isLocked {
            try store.saveLocked(false)
            reloadTimelines()
        }
        gate.open()
    }

    /// Removes the snapshot (checked gone) whatever the gate.
    func clear() throws {
        try store.delete()
        reloadTimelines()
    }

    /// Saves red mode for the widgets; reloads them only when it changed.
    func setRedMode(_ red: Bool) throws {
        guard store.redMode != red else { return }
        try store.saveRedMode(red)
        reloadTimelines()
    }
}
