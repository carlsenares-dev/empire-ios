import Foundation
import SwiftData
import Testing
@testable import Aresium

private extension PhoneLedger {
    func hasUnsavedChangesForTest() -> Bool { modelContext.hasChanges }
}

/// What a file would do to the store, found without changing it, and that the save does just that. Everything is made up.
@MainActor
@Suite(.serialized)
struct ImportPlanTests {
    private typealias T = HomeTest

    /// What a row of a plan says, without its ids.
    nonisolated enum Kind: Equatable, Sendable {
        case new, marked
        case known(ImportPlan.Match, Set<ImportPlan.Difference>)
        case repeated(Int), leftOut

        init(_ outcome: ImportPlan.Outcome) {
            self = switch outcome {
            case let .new(addition): addition.checkAgainst.isEmpty ? .new : .marked
            case let .known(_, match, differences): .known(match, differences)
            case let .repeated(row): .repeated(row)
            case .leftOut: .leftOut
            }
        }
    }

    /// Files stored first, each an import of its own, then one more and what its rows are.
    nonisolated struct Overlap: Sendable, CustomTestStringConvertible {
        let testDescription: String
        var stored: [[BankTxn]] = [[ImportPlanTests.row("one")]]
        let file: [BankTxn]
        var format = "csv"
        let expected: [Kind]
        var kept = 0, sameDay = 0, changed = 0
    }

    nonisolated private static func row(_ id: String, _ currency: String = "GBP", _ amount: String = "-20.00", day: String = "2025-10-10",
                                        name: String = "Fictional Shop", balance: String? = nil, raw: JSONValue? = nil,
                                        checked: Bool? = nil) -> BankTxn {
        BankTxn(externalId: id, bookingDate: day, amount: amount, balance: balance, currency: currency,
                description: "Fictional purchase", counterparty: name, raw: raw, balanceChecked: checked)
    }

    /// One payment with two keys.
    nonisolated private static let twoKeys = [[row("original", balance: "800.00")], [row("alias", balance: "800.00")]]

    nonisolated static let overlaps: [Overlap] = [
        Overlap(testDescription: "new", file: [row("two", "GBP", "-7.00"), row("three", day: "2025-10-12")], expected: [.new, .new]),
        Overlap(testDescription: "known by its key", file: [row("one", "GBP", "-20.0")], expected: [.known(.key, [])]),
        Overlap(testDescription: "known by what it says", file: [row("two")], expected: [.known(.evidence, [])]),
        Overlap(testDescription: "known by what it says, rounded", stored: [[row("one", "GBP", "-12.345")]],
                file: [row("two", "GBP", "-12.35")], expected: [.known(.evidence, [.amount])]),
        Overlap(testDescription: "marked", file: [row("two", name: "Moon Books")], expected: [.marked]),
        Overlap(testDescription: "a twin in another currency", file: [row("two", "USD")], expected: [.new], sameDay: 1),
        Overlap(testDescription: "another currency", file: [row("one", "USD")], expected: [.known(.key, [.currency])], kept: 1),
        Overlap(testDescription: "another amount", file: [row("one", "GBP", "-21.00")], expected: [.known(.key, [.amount])], changed: 1),
        Overlap(testDescription: "another day", file: [row("one", day: "2025-10-12")], expected: [.known(.key, [.day])], changed: 1),
        Overlap(testDescription: "twice in the file",
                file: [row("one"), row("one"), row("two", "GBP", "-7.00"), row("two", "GBP", "-7.00")],
                expected: [.known(.key, []), .repeated(0), .new, .repeated(2)]),
        Overlap(testDescription: "by its second key", stored: twoKeys, file: [row("alias", balance: "800.00")],
                expected: [.known(.key, [])]),
        Overlap(testDescription: "both keys of one payment", stored: twoKeys,
                file: [row("alias", balance: "800.00"), row("original", balance: "800.00")], expected: [.new, .known(.key, [])]),
        Overlap(testDescription: "a statement's balance",
                file: [row("one", balance: "800.00", raw: .object(["Amt": .string("20"), "BookgDt": .string("2025-10-10")]), checked: true)],
                format: "camt", expected: [.known(.key, [])]),
        Overlap(testDescription: "all at once", stored: [[row("one"), row("kept", "GBP", "-3.00"), row("shop", "GBP", "-4.00")]],
                file: [row("kept", "USD", "-3.50", day: "2025-10-11"), row("new", "GBP", "-9.00"), row("other", "GBP", "-4.00", name: "Moon Books"),
                       row("two"), row("two"), row("twin", "USD", "-3.00")],
                expected: [.known(.key, [.day, .amount, .currency]), .new, .marked, .known(.evidence, []), .repeated(3), .new],
                kept: 1, sameDay: 1, changed: 1)
    ]

    private func file(_ rows: [BankTxn], _ format: String = "csv") -> BankFile { BankFile(format: format, transactions: rows) }

    /// The plan of this file; the store is the same before and after.
    private func plan(_ file: BankFile, as attempt: UUID, in phone: PhoneBackend) async throws -> ImportPlan {
        let before = try await phone.export().encoded(), token = await phone.ledger.batchObserver().token
        let plan = try await phone.ledger.plan(file, account: T.account, attemptID: attempt)
        #expect(await !phone.ledger.hasUnsavedChangesForTest(), "a plan changed a payment")
        #expect(try await phone.export().encoded() == before, "a plan changed the store")
        #expect(await phone.ledger.batchObserver().token == token, "a plan saved something")
        #expect(try await phone.ledger.plan(file, account: T.account, attemptID: attempt) == plan, "asked twice")
        return plan
    }

    private func payments(_ phone: PhoneBackend) async throws -> [String: LedgerPayment] {
        Dictionary(uniqueKeysWithValues: try await phone.ledger.allStoredPayments().map { ($0.id, $0) })
    }

    /// Saves the file and compares what the store holds then with what the plan says.
    private func save(_ file: BankFile, as attempt: UUID, by plan: ImportPlan, in phone: PhoneBackend) async throws -> AddedPayments {
        let before = try await payments(phone)
        let added = try await phone.ledger.add(file, account: T.account, fileName: "fictional.csv", attemptID: attempt)
        let after = try await payments(phone)
        #expect(added.added == plan.newCount && added.already == plan.alreadyCount && added.marked == plan.markedCount)
        #expect(added.keptOtherCurrency == plan.keptOtherCurrency && added.changedAmount == plan.changedAmount
            && added.sameDayOtherCurrency == plan.sameDayOtherCurrency)
        #expect(after.count == before.count + plan.newCount && plan.rows.count == file.transactions.count)
        for (index, (row, txn)) in zip(plan.rows, file.transactions).enumerated() {
            switch row.outcome {
            case let .new(addition):
                let payment = try #require(after.values.first { $0.key == row.key }, "row \(index)")
                #expect(before[payment.id] == nil && payment.amount == txn.amount && payment.currency == txn.currency)
                #expect(payment.checkAgainst == addition.checkAgainst && payment.keyImports == [row.key: addition.imports])
                #expect(payment.balanceEvidence ?? [] == addition.balanceEvidence && payment.bankBalance == addition.bankBalance)
            case let .known(id, _, _):
                #expect(before[id] != nil && after[id]?.keyImports?[row.key]?.last == attempt, "row \(index)")
            case let .repeated(first):
                #expect(first < index && plan.rows[first].key == row.key, "row \(index)")
            case .leftOut: Issue.record("row \(index) stays out")
            }
        }
        for (id, was) in before {
            var expected = was
            if let held = plan.changes[id] {
                expected.keyImports = held.keyImports
                expected.importIDs = LedgerPayment.importIDs(in: held.keyImports, primaryKey: was.key)
                expected.balanceEvidence = held.balanceEvidence.flatMap { $0.isEmpty ? nil : $0 }
            }
            #expect(after[id] == expected, "a stored payment is not what the plan says")
        }
        return added
    }

    @Test(arguments: overlaps) func theSaveDoesWhatThePlanSays(_ overlap: Overlap) async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend()
            for rows in overlap.stored {
                _ = try await phone.ledger.add(file(rows), account: T.account, fileName: "stored.csv")
            }
            let attempt = UUID(), next = file(overlap.file, overlap.format)
            let plan = try await plan(next, as: attempt, in: phone)
            #expect(plan.rows.map { Kind($0.outcome) } == overlap.expected)
            #expect(plan.keptOtherCurrency == overlap.kept && plan.sameDayOtherCurrency == overlap.sameDay
                && plan.changedAmount == overlap.changed)
            _ = try await save(next, as: attempt, by: plan, in: phone)
            // Then everything is there, however it was found.
            let again = try await self.plan(next, as: UUID(), in: phone)
            #expect(again.newCount == 0 && again.markedCount == 0)
        }
    }

    @Test func payPalIsKnownByItsKeyOnly() async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend(), attempt = UUID()
            _ = try await phone.ledger.add(file([Self.row("one")], "paypal"), account: T.account, fileName: "stored.csv")
            let next = file([Self.row("one", "GBP", "-21.00"), Self.row("two"), Self.row("two")], "paypal")
            let plan = try await plan(next, as: attempt, in: phone)
            #expect(plan.rows.map { Kind($0.outcome) } == [.known(.key, [.amount]), .new, .repeated(1)])
            _ = try await save(next, as: attempt, by: plan, in: phone)
        }
    }

    /// The second key goes to its own payment, with its import and the balance only that import supplied.
    @Test func aSeparatedPaymentTakesItsImportAlong() async throws {
        let phone = try await PhoneCountingTests.backend(), first = UUID(), copy = UUID(), attempt = UUID()
        for (id, rows) in zip([first, copy], Self.twoKeys) {
            _ = try await phone.ledger.add(file(rows), account: T.account, fileName: "stored.csv", attemptID: id)
        }
        let stored = try #require(try await payments(phone).values.first)
        let plan = try await plan(file([Self.row("alias"), Self.row("original")]), as: attempt, in: phone)
        guard case let .new(addition) = plan.rows[0].outcome else { throw EngineError.invalidAnswer("not new") }
        #expect(addition.imports == [copy, attempt] && addition.balanceEvidence == [.init(cents: 80000, suppliers: [copy])])
        let held = try #require(plan.changes[stored.id])
        #expect(held.keyImports == [plan.rows[1].key: [first, attempt]])
        #expect(held.balanceEvidence == [.init(cents: 80000, suppliers: [first])])
    }

    @Test func inEurosAnotherAmountCountsToo() async throws {
        try await T.open("DE") {
            let phone = try await PhoneCountingTests.backend(), attempt = UUID()
            _ = try await phone.ledger.add(file([Self.row("one", "EUR")]), account: T.account, fileName: "stored.csv")
            let next = file([Self.row("one", "EUR", "-21.00")])
            let plan = try await plan(next, as: attempt, in: phone)
            #expect(plan.rows.map { Kind($0.outcome) } == [.known(.key, [.amount])] && plan.changedAmount == 1)
            #expect(try await save(next, as: attempt, by: plan, in: phone).changedAmount == 1)
        }
    }

    @Test func aNewStoreStaysUndecided() async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend(), attempt = UUID()
            let next = file([Self.row("one"), Self.row("two", "USD")])
            let plan = try await plan(next, as: attempt, in: phone)
            #expect(plan.newCount == 2 && plan.changes.isEmpty)
            #expect(try await phone.ledger.summary().isEmpty)
            #expect(try await phone.ledger.settingsForTest().isEmpty)
            #expect(try await save(next, as: attempt, by: plan, in: phone).firstHome == T.pounds)
        }
    }

    @Test func aRefusedFileIsRefusedInThePlanToo() async throws {
        let phone = try await PhoneCountingTests.backend(), attempt = UUID()
        for rows in Self.twoKeys { _ = try await phone.ledger.add(file(rows), account: T.account, fileName: "stored.csv") }
        let before = try await phone.export().encoded()
        let next = file([Self.row("original"), Self.row("alias", "USD")])
        await #expect(throws: LedgerError.importDisagrees) { _ = try await phone.ledger.plan(next, account: T.account, attemptID: attempt) }
        await #expect(throws: LedgerError.importDisagrees) {
            _ = try await phone.ledger.add(next, account: T.account, fileName: "fictional.csv", attemptID: attempt)
        }
        #expect(await !phone.ledger.hasUnsavedChangesForTest())
        #expect(try await phone.export().encoded() == before)
    }

    @Test func afterASaveThatFailedThePlanIsTheSame() async throws {
        let phone = try await PhoneCountingTests.backend(), attempt = UUID()
        for rows in Self.twoKeys { _ = try await phone.ledger.add(file(rows), account: T.account, fileName: "stored.csv") }
        let next = file([Self.row("alias"), Self.row("original"), Self.row("new", "GBP", "-7.00")])
        let plan = try await plan(next, as: attempt, in: phone)
        await phone.ledger.failNextSaveForTesting()
        await #expect(throws: CocoaError.self) {
            _ = try await phone.ledger.add(next, account: T.account, fileName: "fictional.csv", attemptID: attempt)
        }
        #expect(try await self.plan(next, as: attempt, in: phone) == plan)
        _ = try await save(next, as: attempt, by: plan, in: phone)
    }
}
