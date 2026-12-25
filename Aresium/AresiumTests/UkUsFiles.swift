import Foundation
import Testing
@testable import Aresium

/// The made-up UK and US files in `Fixtures/uk-us` (its README says what they are), each read as in its own country.
@MainActor
enum UkUsFiles {
    typealias T = HomeTest

    nonisolated static let banks = [
        "barclays-uk.csv", "barclays-uk.whole.csv", "lloyds.csv", "lloyds.2.csv", "monzo.csv", "monzo.2.csv",
        "uk-month-names.csv", "bofa.csv", "bofa.2.csv", "chase.csv", "chase.2.csv", "chase-card.csv",
    ]
    nonisolated static let paypal = ["paypal-gb.csv", "paypal-gb.2.csv", "paypal-us.csv"]
    nonisolated static let shortPaypal = ["paypal-gb-15.csv", "paypal-gb-short.csv", "paypal-us-short.csv"]

    static let folder = EuroPathStore.folder.appending(path: "uk-us", directoryHint: .isDirectory)

    static func region(of name: String) -> String {
        ["bofa", "chase", "paypal-us", "two-tables"].contains { name.hasPrefix($0) } ? "US" : "GB"
    }

    static func file(_ name: String) throws -> ImportFile {
        ImportFile(name: name, data: try Data(contentsOf: folder.appending(path: name)))
    }

    static func text(_ name: String) throws -> String {
        try #require(String(data: file(name).data, encoding: .utf8))
    }

    /// The file with other text in some places; each has to be there.
    static func changed(_ name: String, _ changes: [(String, String)]) throws -> ImportFile {
        var text = try text(name)
        for (old, new) in changes {
            try #require(text.contains(old), "\(name) has no \(old)")
            text = text.replacingOccurrences(of: old, with: new)
        }
        return ImportFile(name: name, data: Data(text.utf8))
    }

    /// PayPal's file with only the payments of 8 September and 8 October: no day above 12 says which way round they are.
    static func paypalReadingBothWays() throws -> ImportFile {
        let lines = try text("paypal-gb.csv").split(separator: "\n")
        let rows = lines.dropFirst().filter { $0.hasPrefix("\"08/09/2026\"") || $0.hasPrefix("\"08/10/2026\"") }
        try #require(rows.count == 12)
        return ImportFile(name: "paypal-activity-en.csv", data: Data(([lines[0]] + rows).joined(separator: "\n").utf8))
    }

    /// Its cells, as an Excel file has them.
    static func cells(_ name: String) throws -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], cell = "", isQuoted = false
        for character in try text(name).replacingOccurrences(of: "\u{FEFF}", with: "").replacingOccurrences(of: "\r\n", with: "\n") {
            switch character {
            case "\"": isQuoted.toggle()
            case "," where !isQuoted: (row, cell) = (row + [cell], "")
            case "\n" where !isQuoted: (rows, row, cell) = (rows + [row + [cell]], [], "")
            default: cell.append(character)
            }
        }
        return cell.isEmpty && row.isEmpty ? rows : rows + [row + [cell]]
    }

    /// Read in its country, an unknown bank's table with the engine's first reading.
    static func read(_ file: ImportFile, with engine: AresiumEngine, dateOrder: DateOrder? = nil) async throws -> BankFile {
        try await T.open(region(of: file.name)) {
            let options = ReadBasis().options(dateOrder: dateOrder)
            let first = try await engine.readings(file.data, layouts: [], options: options).first
            return try await engine.readBankFile(file.data, layouts: first.map { [$0.layout] } ?? [], options: options)
        }
    }

    /// The refusal of a file.
    static func refusal(of file: ImportFile, by engine: AresiumEngine) async throws -> EngineError {
        try #require(await #expect(throws: EngineError.self, "\(file.name)") { try await read(file, with: engine) })
    }
}
