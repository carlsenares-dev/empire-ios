import Foundation
import Testing
@testable import Aresium

@MainActor
struct SummedRowSpeechTests {
    @Test func aSummedRowReadsTheCleanName() {
        let rows = (1...2).map { day -> TransactionRow in
            var transaction = Transaction(id: "k\(day)", date: String(format: "2025-10-%02d", day), day: day, month: "2025-10", amount: -10,
                                      categoryName: "Groceries", tags: [], place: "KORNBLICK SAGT DANKE 0412", city: "",
                                      categoriesIn: ["Groceries"], incomeBuckets: [])
            transaction.nameKey = "merchant:kornblick"
            return TransactionRow(transaction: transaction, tagged: false)
        }
        let spoken = SumWording.spoken(SummedPayments(key: "merchant:kornblick", rows: rows), language: .english)
        #expect(spoken.hasPrefix("Kornblick, "), "\(spoken)")
        #expect(!spoken.contains("SAGT DANKE"))
    }
}
