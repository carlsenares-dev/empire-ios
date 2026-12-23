import Foundation
import Testing
@testable import Aresium

/// Another engine sorts a store once at its first open. For the made-up store of an earlier build, which has categories
/// by hand, by receipt and by rule, own transfers, payback links, receipts and a fixed-cost mark, that changes nothing.
@MainActor
struct EngineUpgradeTests {
    @Test func theFirstSortByTheBundledEngineKeepsEverythingStored() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/ledger-v10.store")
        try FileManager.default.copyItem(at: fixture, to: storage.storeURL)

        let ledger = try await Task.detached { try storage.open() }.value
        let before = try await ledger.export()
        // The store holds what this is about; an emptier one would pass without showing anything.
        #expect(Set(before.payments.map(\.categorySource)).count > 2)
        #expect(before.payments.contains { !($0.paysBack ?? []).isEmpty })
        #expect(before.payments.contains { $0.category == CategoryCatalog.ownTransfers })
        #expect(before.receipts.contains { $0.paymentID != nil } && !before.fixedCostMarks.isEmpty)

        let defaults = PhoneTest.defaults()
        defaults.set("an earlier engine", forKey: PhoneBackend.learnedVersionKey)
        let phone = PhoneBackend(ledger: ledger, engine: try PhoneTest.engine(), defaults: defaults)
        phone.today = { "2025-10-30" }
        try await phone.load()
        let version = try PhoneBackend.bundledEngineVersion()
        #expect(defaults.string(forKey: PhoneBackend.learnedVersionKey) == version, "the sort ran")

        let after = try await phone.export()
        #expect(before.payments.count == after.payments.count)
        let sorted = Dictionary(uniqueKeysWithValues: after.payments.map { ($0.id, $0) })
        for payment in before.payments {
            #expect(sorted[payment.id] == payment, "\(payment.bookingDate) \(payment.counterparty ?? payment.text)")
        }
        #expect(after.receipts == before.receipts)
        #expect(after.fixedCostMarks == before.fixedCostMarks)
        #expect(after.categories == before.categories)
        #expect(after.nameRules == before.nameRules && after.shopNames == before.shopNames)
    }
}
