import WidgetKit
import Foundation

@MainActor
struct WidgetSnapshotPublisher {
    let store: WidgetSnapshotStore
    var reloadTimelines: () -> Void

    init(store: WidgetSnapshotStore = WidgetSnapshotStore(),
         reloadTimelines: @escaping () -> Void = { WidgetCenter.shared.reloadAllTimelines() }) {
        self.store = store
        self.reloadTimelines = reloadTimelines
    }

    static func temporary() -> Self {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("widget-" + UUID().uuidString)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return Self(store: WidgetSnapshotStore(directory: directory), reloadTimelines: {})
    }

    /// Saves the dashboard's numbers for the widgets while the lock is off; while it is on, removes any snapshot file,
    /// also one that can't be read.
    func publish(_ dashboard: Dashboard) throws {
        if store.isLocked {
            if store.hasSnapshotFile { try clear() }
            return
        }
        if let snapshot = WidgetSnapshot(dashboard: dashboard) { try store.save(snapshot) }
        else { try store.delete() }
        reloadTimelines()
    }

    /// Aresium's lock turned on or off: on, the numbers go and the widgets show only that Aresium is locked (also when
    /// the flag already counted as on, as a damaged one does); off, the next `publish` brings them back. Reloads the
    /// widgets only when the flag changed.
    func setLocked(_ locked: Bool) throws {
        let changed = store.isLocked != locked
        if changed { try store.saveLocked(locked) }
        if locked { try store.delete() }
        if changed { reloadTimelines() }
    }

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
