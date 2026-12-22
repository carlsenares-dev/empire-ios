import Foundation
import Testing
@testable import Aresium

// Files that leave their currency open, and the person's answer for them. Everything here is made up.

extension PhoneBackend {
    /// Imports files whose open payments the person has confirmed to be in this currency.
    @discardableResult
    func importConfirmed(_ files: [ImportFile], in currency: String = "EUR") async throws -> [PhoneImportResult] {
        try await importFiles(attempts: files.map { ImportAttempt(file: $0, choice: ImportChoice(rows: currency)) })
    }
}

extension ImportStore {
    /// The next file whose columns have to be confirmed.
    var layoutRequest: LayoutRequest? {
        layoutQueue.lazy.compactMap { if case let .layout(request) = $0 { request } else { nil } }.first
    }

    /// The next file that asks for a currency.
    var currencyRequest: CurrencyRequest? {
        layoutQueue.lazy.compactMap { if case let .currency(request) = $0 { request } else { nil } }.first
    }

    /// Confirms a currency for the next file that asks for one, and imports it.
    func confirmCurrency(_ code: String = "EUR") async throws {
        let request = try #require(currencyRequest)
        confirmed(.currency(request), choice: ImportChoice(rows: code))
        await importAndWait()
    }
}
