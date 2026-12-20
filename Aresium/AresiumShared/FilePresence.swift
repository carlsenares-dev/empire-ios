import Foundation

/// Whether something is at a path, told apart from "can't tell". Only `ENOENT` (no such file or folder) counts as
/// absent; any other lookup error throws. The lock decides from this what to open or remove (a lock left by an earlier
/// install, a wipe that is done, widget amounts that are gone), so a lookup that fails must never read as "not there".
nonisolated enum FilePresence {
    /// `lstat`: true when a file, folder or link is at `url`; false only for `ENOENT`; throws for any other error (no
    /// permission to look, a file where a folder should be, an I/O error).
    static func exists(_ url: URL) throws -> Bool {
        var info = stat()
        let code = url.withUnsafeFileSystemRepresentation { path -> Int32 in
            guard let path else { return EINVAL }
            return lstat(path, &info) == 0 ? 0 : errno
        }
        if code == 0 { return true }
        if code == ENOENT { return false }
        throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO, userInfo: [NSFilePathErrorKey: url.path])
    }

    /// Removes what is at `url` (a folder with everything in it), then checks it is gone. Something that was not there
    /// counts as removed; throws when it is still there or that can't be told.
    static func remove(_ url: URL) throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            if try exists(url) { throw error }
            return
        }
        if try exists(url) { throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path]) }
    }
}
