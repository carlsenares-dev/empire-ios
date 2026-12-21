import Foundation
import Testing
@testable import Aresium

/// `FilePresence`: a file that is not there is told apart from one that can't be looked up.
@MainActor
struct FilePresenceTests {
    private typealias T = LockTest

    @Test func filePresenceTellsAbsentFromUnknown() throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let file = folder.appending(path: "here")
        try Data().write(to: file)
        #expect(try FilePresence.exists(file))
        #expect(try FilePresence.exists(folder))
        #expect(try !FilePresence.exists(folder.appending(path: "not-here")))
        #expect(try !FilePresence.exists(folder.appending(path: "not-here/below")), "a missing folder on the way")
        #expect(throws: (any Error).self, "a file where a folder should be") {
            try FilePresence.exists(file.appending(path: "below"))
        }
        let closed = folder.appending(path: "closed", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: closed, withIntermediateDirectories: true)
        try T.chmod(closed, 0o000)
        #expect(throws: (any Error).self, "a folder that can't be looked into") {
            try FilePresence.exists(closed.appending(path: "inside"))
        }
        try FilePresence.remove(folder.appending(path: "not-here"))           // not there: removed
        try FilePresence.remove(file)
        #expect(try !FilePresence.exists(file))
        try Data().write(to: file)
        try T.chmod(folder, 0o555)
        #expect(throws: (any Error).self, "it can't be removed") { try FilePresence.remove(file) }
        #expect(try FilePresence.exists(file))
    }
}
