import Foundation

/// How a region writes dates and numbers, for a bank's file that leaves either open. Only for regions that write both
/// another way than the engine takes an unclear file.
nonisolated struct ReaderHints: Encodable, Equatable, Sendable {
    var dateOrder: DateOrder?
    /// "." or ",".
    var decimalMark: String?

    /// nil: the engine reads an unclear file as it does without hints.
    static func of(region: Locale.Region?) -> ReaderHints? {
        switch region?.identifier {
        case "GB": ReaderHints(dateOrder: .dmy, decimalMark: ".")
        case "US": ReaderHints(dateOrder: .mdy, decimalMark: ".")
        default: nil
        }
    }

    static var current: ReaderHints? { of(region: HomeProposal.currentRegion) }
}
