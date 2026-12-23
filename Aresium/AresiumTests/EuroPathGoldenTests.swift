import Foundation
import Testing
@testable import Aresium

/// What a euro user sees and has, held against `Fixtures/euro-path.golden.json`. The file was recorded once and is no
/// expectation to update: a difference means the change is one a euro user would meet.
@MainActor
@Suite(.serialized)
struct EuroPathGoldenTests {
    /// The keys that may differ, each with why. No key is added here.
    static let skipped: [String: String] = [
        "engine.version": "AresiumEngine.version is the engine's own number: a new engine may raise it",
        "payment.foreign.balanceAfter": "PaymentPage writes the balance in the payment's own currency",
        "receipt.foreign.total": "ReceiptPageWording.amount writes a foreign total with its ISO code"
    ]

    static let golden = EuroPathStore.folder.appending(path: "euro-path.golden.json")

    private nonisolated static func records(_ name: String) -> Bool { ProcessInfo.processInfo.environment[name] == "1" }

    /// `TEST_RUNNER_RECORD_EURO_PATH_INPUTS=1` writes the store and the export the golden reads.
    @Test(.enabled(if: records("RECORD_EURO_PATH_INPUTS"))) func recordInputs() async throws {
        try await EuroPathStore.write()
        Issue.record("recorded")
    }

    /// `TEST_RUNNER_RECORD_EURO_PATH=1` writes the golden file and fails, so a recording never passes as a check.
    @Test(.disabled(if: records("RECORD_EURO_PATH_INPUTS"))) func aEuroUserSeesTheSame() async throws {
        let now = try await EuroPathCollector.collect()
        if Self.records("RECORD_EURO_PATH") {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
            try (encoder.encode(now) + Data("\n".utf8)).write(to: Self.golden)
            Issue.record("recorded")
            return
        }
        let recorded = try JSONDecoder().decode(EuroPathCollector.Sections.self, from: Data(contentsOf: Self.golden))
        let differences = Self.differences(recorded: recorded, now: now)
        #expect(differences.isEmpty, "\(differences.count) keys\n\(differences.prefix(200).joined(separator: "\n"))")
    }

    @Test func aDifferenceNamesItsKey() {
        let recorded = ["once": ["en.a": "1", "en.b": "2", "en.receipt.foreign.total": "3"]]
        #expect(Self.differences(recorded: recorded, now: recorded).isEmpty)
        let now = ["once": ["en.a": "1", "en.b": "3", "en.receipt.foreign.total": "4"], "tour": ["new": "5"]]
        #expect(Self.differences(recorded: recorded, now: now)
                == ["once en.b differs\n  was: 2\n  now: 3", "tour new is new\n  now: 5"])
        #expect(Self.differences(recorded: recorded, now: ["once": ["en.a": "1", "en.b": "2"]])
                == ["once en.receipt.foreign.total is missing\n  was: 3"], "a skipped key still has to be there")
        #expect(Self.skipped.count == 3)
    }

    static func differences(recorded: EuroPathCollector.Sections, now: EuroPathCollector.Sections) -> [String] {
        Set(recorded.keys).union(now.keys).sorted().flatMap { section -> [String] in
            let was = recorded[section] ?? [:], new = now[section] ?? [:]
            return Set(was.keys).union(new.keys).sorted().compactMap { key in
                switch (was[key], new[key]) {
                case let (old?, text?):
                    old == text || section == "once" && isSkipped(key) ? nil
                        : "\(section) \(key) differs\n  was: \(old)\n  now: \(text)"
                case let (old?, nil): "\(section) \(key) is missing\n  was: \(old)"
                case let (nil, text?): "\(section) \(key) is new\n  now: \(text)"
                case (nil, nil): nil
                }
            }
        }
    }

    private static func isSkipped(_ key: String) -> Bool {
        let name = key.hasPrefix("en.") || key.hasPrefix("de.") ? String(key.dropFirst(3)) : key
        return skipped[name] != nil
    }
}
