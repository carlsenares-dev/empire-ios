import Foundation

/// Atomic files in the App Group; widgets read them without ever contacting the server.
nonisolated struct WidgetSnapshotStore {
    private let directory: URL?

    init(directory: URL? = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.identifier)) {
        self.directory = directory
    }

    private func file(_ name: String) throws -> URL {
        guard let directory else { throw CocoaError(.fileNoSuchFile) }
        return directory.appendingPathComponent(name)
    }

    enum ReadResult {
        case missing, failed, snapshot(WidgetSnapshot)
        var snapshot: WidgetSnapshot? {
            if case .snapshot(let snapshot) = self { return snapshot }
            return nil
        }
        func nextRefresh(after now: Date, calendar: Calendar = .current) -> Date {
            if case .failed = self { return now.addingTimeInterval(30 * 60) }
            return min(now.addingTimeInterval(60 * 60), calendar.dateInterval(of: .month, for: now)!.end)
        }
    }

    func read() -> ReadResult {
        do {
            let data = try Data(contentsOf: file("widget-snapshot.json"))
            return .snapshot(try JSONDecoder().decode(WidgetSnapshot.self, from: data))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return .missing
        } catch { return .failed }
    }

    func load() -> WidgetSnapshot? { read().snapshot }

    /// Widgets show only snapshots of the iPhone's store. Remove older snapshots of other data.
    func readShown() -> ReadResult {
        let result = read()
        guard case .snapshot(let snapshot) = result, !snapshot.phone else { return result }
        try? delete()
        return .missing
    }

    func save(_ snapshot: WidgetSnapshot) throws {
        try JSONEncoder().encode(snapshot).write(to: file("widget-snapshot.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// What the widgets may show now; their timelines and the category picker read only this. Nothing while the flag
    /// says locked. Otherwise only a snapshot saved through the lock's open gate (`WidgetSnapshot.gated`): one an
    /// earlier build saved counts as none ("Open Aresium"), as it may be left from before a lock was turned on.
    func shown() -> Shown {
        if isLocked { return Shown(result: .missing, locked: true) }
        let result = readShown()
        // Looked at again after the read: a lock turned on while the file was being read has removed it (and then
        // set the flag), so what was read is not shown.
        if isLocked { return Shown(result: .missing, locked: true) }
        if result.snapshot != nil, !hasSnapshotFile { return Shown(result: .missing, locked: false) }
        if let snapshot = result.snapshot, !snapshot.gated { return Shown(result: .missing, locked: false) }
        return Shown(result: result, locked: false)
    }

    struct Shown {
        let result: ReadResult
        /// Aresium's lock is on: no numbers, only that it is locked.
        let locked: Bool
        var snapshot: WidgetSnapshot? { result.snapshot }
    }

    /// The categories the widget's picker offers (`SpendCategoryQuery`): those of what the widgets may show.
    func shownCategories() -> [String] {
        shown().snapshot?.categories.map(\.name) ?? []
    }

    /// Removes the snapshot and checks it is gone (`FilePresence`); one that was not there counts as removed.
    func delete() throws {
        try FilePresence.remove(file("widget-snapshot.json"))
    }

    /// Whether a snapshot file is there, whether or not it can be read; one that can't be looked up counts as there.
    var hasSnapshotFile: Bool {
        guard let url = try? file("widget-snapshot.json") else { return false }
        return (try? FilePresence.exists(url)) ?? true
    }

    /// Whether the app is in red mode; the widgets then show red, otherwise the home screen's light or dark
    /// (`AresiumWidgetLook`). Off when nothing is saved.
    var redMode: Bool {
        guard let url = try? file("widget-red-mode.json"), let data = try? Data(contentsOf: url),
              let red = try? JSONDecoder().decode(Bool.self, from: data) else { return false }
        return red
    }

    func saveRedMode(_ red: Bool) throws {
        try JSONEncoder().encode(red).write(to: file("widget-red-mode.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Whether the widgets say "Locked": the app sets it while its lock is on or its settings can't be read
    /// (`WidgetSnapshotPublisher.hideAmounts`). Off when nothing is saved (an app that never had a lock); a flag that is
    /// there but can't be read or decoded counts as on. A label only: the app keeps no amounts here while it is locked,
    /// whatever this says.
    var isLocked: Bool {
        guard let url = try? file("widget-locked.json") else { return false }
        do {
            return try JSONDecoder().decode(Bool.self, from: Data(contentsOf: url))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return false
        } catch {
            return true
        }
    }

    func saveLocked(_ locked: Bool) throws {
        try JSONEncoder().encode(locked).write(to: file("widget-locked.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
