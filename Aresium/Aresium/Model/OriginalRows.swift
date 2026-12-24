import Foundation

/// The original rows of a table's payments as text to compare: however their headings are spelled and ordered, and without
/// the cells that are empty. A CAMT entry has none: it says its day and amount in one way only.
nonisolated struct OriginalRows {
    /// Each heading's key, worked out once.
    private var keys: [String: String] = [:]
    private let decoder = JSONDecoder()

    mutating func text(of raw: JSONValue?) -> String? {
        guard case let .object(values)? = raw else { return nil }
        var fields: [String: String] = [:]
        for (heading, value) in values {
            guard case let .string(text) = value else { return nil }
            fields[heading] = text
        }
        return text(of: fields)
    }

    /// As the store keeps it.
    mutating func text(of raw: Data) -> String? { fields(of: raw).flatMap { text(of: $0) } }

    /// The cells by their headings; nil for a row that isn't all text.
    func fields(of raw: Data) -> [String: String]? { try? decoder.decode([String: String].self, from: raw) }

    private mutating func text(of fields: [String: String]) -> String? {
        var cells: [String] = []
        for (heading, value) in fields where !value.isEmpty {
            let key = keys[heading] ?? PhoneLedger.headingKey(heading)
            keys[heading] = key
            cells.append(key + "\u{1F}" + value)
        }
        return cells.isEmpty ? nil : cells.sorted().joined(separator: "\u{1E}")
    }
}
