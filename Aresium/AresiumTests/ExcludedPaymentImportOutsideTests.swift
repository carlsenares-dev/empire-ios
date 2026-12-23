import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.ownHomeCurrency)
struct ExcludedPaymentImportOutsideTests {
    @Test func retryAfterSortingKeepsTheOldExclusionWhenTheRuleHasEnded() async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let phone = try await PhoneTest.backend(chosen: ["hobbies"])
            try await phone.ledger.remember(["klarna": CategoryCatalog.savings])
            _ = try await phone.saveReceipt(ReceiptDraft(date: "2025-10-04", shop: "Aspen Wickery",
                total: 11, currency: "EUR", method: .card, category: nil, categorySource: .none, rows: [], from: "text"))
            let attempt = ImportAttempt(file: PhoneTest.vrBank([
                ("02.10.2025", "Klarna", "Clay stamps", -1250),
                ("03.10.2025", "Klarna", "Glaze brush", -1875),
                ("04.10.2025", "Aspen Wickery", "Candles", -1100),
            ]))
            var interrupted = false
            phone.beforeReceiptJoin = { _, _ in
                let rows = try await phone.ledger.payments().filter { $0.counterparty == "Klarna" }
                try #require(rows.count == 2 && rows.allSatisfy {
                    $0.category == CategoryCatalog.savings && $0.categorySource == .learned
                }, "Both exclusions must already be saved when the import is interrupted")
                interrupted = true
                throw CancellationError()
            }
            do {
                _ = try await phone.importFiles(attempts: [attempt])
            } catch is CancellationError {
                // Receipt matching can be interrupted after the bank categories have been saved.
            }
            phone.beforeReceiptJoin = nil
            try #require(interrupted)
            let rows = try await phone.ledger.payments()
            let kept = try #require(rows.first { $0.amountValue == -12.50 })
            let selected = try #require(rows.first { $0.amountValue == -18.75 })
            _ = try await phone.switchCategory(id: selected.id, to: "Hobbies")
            #expect(try await phone.ledger.learned().isEmpty)

            let replay = try #require(try await phone.importFiles(attempts: [attempt]).first)
            #expect(replay.replayedAttempt)
            #expect(try await phone.payment(kept.id) == kept)
            #expect(try await phone.payment(selected.id)?.categorySource == .single)
            #expect(try await phone.receipts().first?.paymentID == rows.first { $0.amountValue == -11 }?.id)
            #expect(try await phone.ledger.payments().count == 3)
            #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 29.75)
        }
    }

    @Test func mergingAndDeletingACopyKeepAnExactExclusionAndTheOtherSpellingCounted() async throws {
        let phone = try await PhoneTest.backend(chosen: ["hobbies"])
        let account = LedgerAccount(id: "fictional-river-bank", name: "Fictional River Bank")
        let excluded = "Vellum Amber Atelier"
        let counted = "Vellum Copper Atelier"
        let rule = ["vellum amber atelier": CategoryCatalog.savings]
        try await phone.ledger.remember(rule)
        let original = BankFile(format: "csv", transactions: [
            BankTxn(externalId: "drawing-order", bookingDate: "2025-10-01", amount: "-20.00", currency: "EUR",
                    description: "River card payment", counterparty: excluded),
            BankTxn(externalId: "frame-order", bookingDate: "2025-10-02", amount: "-38.25", currency: "EUR",
                    description: "Framing supplies", counterparty: counted),
        ])
        let first = try await phone.ledger.add(original, account: account, fileName: "atelier.csv")
        _ = try await phone.sort(fresh: Set(first.newIDs))
        let rows = try await phone.ledger.payments()
        let kept = try #require(rows.first { $0.amountValue == -20 })
        let other = try #require(rows.first { $0.amountValue == -38.25 })
        try #require(kept.category == CategoryCatalog.savings && kept.categorySource == .learned)
        try #require(other.category == nil)
        #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 38.25)

        let copy = BankFile(format: "csv", transactions: [
            BankTxn(externalId: "drawing-order-copy", bookingDate: "2025-10-01", amount: "-20.00", currency: "EUR",
                    description: "Novel order"),
        ])
        let attempt = UUID()
        let second = try await phone.ledger.add(copy, account: account, fileName: "atelier-copy.csv", attemptID: attempt)
        try #require(second.marked == 1)
        let copyID = try #require(second.newIDs.first)
        let mark = try #require(try await phone.ledger.importMarks().first { $0.id == copyID })
        try #require(mark.candidates.contains { $0.id == kept.id })
        try await phone.answerImportMark(copyID, keeping: kept.id)
        #expect(try await phone.payment(copyID) == nil)
        #expect(try await phone.payment(kept.id)?.categorySource == .learned)
        #expect(try await phone.payment(other.id) == other)
        #expect(try await phone.ledger.learned() == rule)
        #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 38.25)

        try await phone.deleteImport(attempt, plan: phone.deletionPlan(attempt))
        #expect(try await phone.payment(kept.id)?.category == CategoryCatalog.savings)
        #expect(try await phone.payment(other.id) == other)
        #expect(try await phone.ledger.learned() == rule)
        #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 38.25)
    }
}
