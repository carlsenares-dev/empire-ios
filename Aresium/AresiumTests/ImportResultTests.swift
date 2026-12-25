import Foundation
import Testing
@testable import Aresium

/// What an import's result says beside its counts. Every file is made up and read by the real engine.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportResultTests {
    private typealias Q = ImportQuestionTests

    /// The ids are made in the format the columns were first confirmed with: "-2.10" and "-2,100" of one day and shop share
    /// one. The second payment is kept out, and the result says that it came with another amount.
    @Test(arguments: ["EUR", "GBP"]) func aKnownPaymentWithAnotherAmountIsCounted(home: String) async throws {
        let phone = try await PhoneTest.backend()
        _ = try await phone.setHomeCurrency(try #require(HomeCurrency(home)))
        var layout = Q.labelled
        (layout.numberFormat, layout.idNumberFormat, layout.commaGrouping) = ("en", "de", "currency")
        try await phone.saveLayout(layout)
        func give(_ amount: String) async throws -> PhoneImportResult {
            let file = Q.table(["01.10.2025;Fiktiv Laden;Eins;\(amount);\(home)"], header: layout.header.joined(separator: ";"))
            return try #require(try await phone.importFiles(attempts: [phone.confirming(ImportAttempt(file: file))]).first)
        }
        let first = try await give("-2.10"), second = try await give("-2,100")
        #expect(first.added == 1 && first.changedAmount == 0)
        #expect(second.added == 0 && second.already == 1 && second.changedAmount == 1)
        #expect(ImportWording.differences([second], language: .english) == ["1 already there with another day or amount"])
        #expect(try await phone.ledger.payments().map(\.amountValue) == [-2.1])
    }

    /// Not one booking could be read: no payment is stored, and the result says how many there were, also a second time.
    @Test func aStatementWithoutAReadableBookingNamesItsCount() async throws {
        let phone = try await PhoneTest.backend()
        _ = try await phone.setHomeCurrency(.euro)
        let statement = Q.camt([("A", "EUR")])
        let text = try #require(String(data: statement.data, encoding: .utf8)).replacingOccurrences(of: ">5.00<", with: ">x<")
        let attempt = ImportAttempt(file: ImportFile(name: statement.name, data: Data(text.utf8)))
        for _ in 1...2 {
            let result = try #require(try await phone.importFiles(attempts: [attempt]).first)
            #expect(!result.failed && !result.asks && result.added == 0 && result.skippedBookedCount == 1)
            #expect(ImportWording.unread([result], language: .english) == "1 booking couldn’t be read.")
        }
        #expect(try await phone.ledger.payments().isEmpty)
    }
}
