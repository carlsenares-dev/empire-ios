import Foundation

/// A bank file's original bytes. The engine detects its encoding.
nonisolated struct ImportFile: Sendable, Equatable {
    let name: String
    let data: Data
}

/// What a file is read with, besides the person's answers: taken from the store in one step before its first reading, and
/// kept. So the file is saved the way it was shown, whatever is saved or chosen meanwhile.
nonisolated struct ReadBasis: Equatable, Sendable {
    var layouts = SavedLayouts()
    /// What the store added up in; nil: nothing had decided it. The file is saved only while that is still so.
    var home: HomeCurrency?
    /// The same, or what the region proposes.
    var counted: HomeCurrency = HomeProposal.current
}

/// The layouts the person confirmed, as they were saved at one moment.
nonisolated struct SavedLayouts: Equatable, Sendable {
    var list: [CsvLayout] = []
    /// `PhoneLedger.tableMarks`: a table with another mark by now got another layout, or lost its own, in between.
    var marks: [String: UUID] = [:]
    /// The mark of a table that has none of its own (`PhoneLedger.ledgerMark`).
    var ledger: UUID?
}

/// A selection becomes a new attempt. The queue keeps the same identity, and what the person answered, through Retry and
/// every question.
nonisolated struct ImportAttempt: Identifiable, Sendable {
    let id = UUID()
    let file: ImportFile
    var choice = ImportChoice()
    /// What its question was read with; nil: it is read with what the store has then.
    var basis: ReadBasis?
    /// The saved layouts the person's answer was given under: an answer belongs to its reading, so every later one has
    /// them too. Nil before an answer had to be read again.
    var layouts: SavedLayouts?
    /// The store adds up in something else since the person answered: the answers are proposals until they confirm again.
    var changed = false
    let saved = SavedAttempt()

    /// The store adds up in something else than it was read with: it is read with what the store has now. Once the person
    /// answered, only the home currency is new, and the answers are proposals; else nothing of the first reading stays.
    mutating func startOver() {
        if choice.rows != nil || choice.layout != nil {
            layouts = basis?.layouts ?? layouts
            changed = true
        } else {
            choice.account = nil
        }
        basis = nil
    }
}

/// What the import's result said about currencies when the file was saved. The store doesn't record it, so an attempt
/// that was interrupted after that has it for its next try.
@MainActor
final class SavedAttempt {
    var counts: AddedPayments?
    var homeQuestion: FirstHome?

    nonisolated init() {}
}

nonisolated enum ImportFileSource: Sendable {
    /// Picked in the file picker: the person's own file, read where it is and never touched.
    case picker
    case shared
}

enum ImportFileError: LocalizedError {
    case noBankFiles
    case tooLarge(String)

    var errorDescription: String? {
        switch self {
        case .noBankFiles: String(localized: "Pick your bank’s export: a .csv, CAMT .xml or MT940 file.")
        case let .tooLarge(name): String(localized: "\(name) is too large (max 25 MB)")
        }
    }
}

enum ImportFileReader {
    nonisolated static let maximumBytes = 25 * 1024 * 1024
    /// Bank exports include MT940 (`.sta`, `.mt940`, `.txt`), ZIP and Excel, which the engine reads (`.xls` it refuses with
    /// its own words).
    nonisolated static let extensions: Set<String> = ["csv", "xml", "sta", "mt940", "txt", "zip", "xlsx", "xls"]

    nonisolated static func read(_ urls: [URL], source: ImportFileSource = .picker,
                                 container: URL = URL(fileURLWithPath: NSHomeDirectory())) throws -> [ImportFile] {
        defer {
            if source == .shared { removeSharedCopies(urls, container: container) }
        }
        let files = try urls.filter {
            $0.isFileURL && extensions.contains($0.pathExtension.lowercased())
        }.map { url in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            // Read at most one byte beyond the limit, even if the file grows after it was picked.
            var data = Data()
            while let chunk = try handle.read(upToCount: min(64 * 1024, maximumBytes + 1 - data.count)), !chunk.isEmpty {
                data.append(chunk)
                guard data.count <= maximumBytes else { throw ImportFileError.tooLarge(url.lastPathComponent) }
            }
            return ImportFile(name: url.lastPathComponent, data: data)
        }
        guard !files.isEmpty else {
            throw ImportFileError.noBankFiles
        }
        return files
    }
    nonisolated static func inboxes(container: URL, bundleID: String? = Bundle.main.bundleIdentifier) -> [URL] {
        [container.appendingPathComponent("tmp/\(bundleID ?? "de.ares-empire.aresium")-Inbox", isDirectory: true),
         container.appendingPathComponent("Documents/Inbox", isDirectory: true)]
    }

    nonisolated static func removeSharedCopies(_ urls: [URL],
                                               container: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        urls.forEach { removeSharedCopy($0, container: container) }
    }

    /// Removes a copy made for Aresium: a file in an Inbox, or a dropped file's own folder in `FileDrop.folder`.
    /// Anything else (a picked original, a file outside the app's container, a link pointing out of it) stays.
    nonisolated static func removeSharedCopy(_ url: URL, container: URL) {
        guard url.isFileURL else { return }
        let resolve = { (url: URL) in url.resolvingSymlinksInPath().standardizedFileURL.path }
        let path = resolve(url)
        guard path.hasPrefix(resolve(container) + "/") else { return }
        if inboxes(container: container).contains(where: { path.hasPrefix(resolve($0) + "/") }) {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let dropped = resolve(FileDrop.folder(container: container))
        guard path.hasPrefix(dropped + "/") else { return }
        // The copy's own folder (`FileDrop.copy`): the first component under the drops' folder.
        guard let folder = path.dropFirst(dropped.count + 1).split(separator: "/").first, !folder.isEmpty else {
            return
        }
        try? FileManager.default.removeItem(at: FileDrop.folder(container: container)
            .appendingPathComponent(String(folder)))
    }

    /// At launch: copies left from an earlier launch go (shared files never read, drops held behind the lock when the
    /// app ended), except the files this launch was opened with.
    nonisolated static func clearInbox(container: URL = URL(fileURLWithPath: NSHomeDirectory()), excluding: [URL] = []) {
        let protected = Set(excluding.map { $0.resolvingSymlinksInPath().standardizedFileURL })
        for folder in inboxes(container: container) + [FileDrop.folder(container: container)] {
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))
                ?? []
            files.filter { !protected.contains($0.resolvingSymlinksInPath().standardizedFileURL) }
                .forEach { removeSharedCopy($0, container: container) }
        }
    }

}
