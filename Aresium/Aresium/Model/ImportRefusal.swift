import Foundation

/// Why nothing of a file is imported, though it could be read. It is data; `ImportWording.refused` says it in words.
nonisolated enum ImportRefusal: Error, Equatable, Sendable {
    /// It and an earlier import give a payment different currencies.
    case currenciesDisagree
    /// In pounds or dollars a file is imported whole or not at all: bookings that can't be read,
    case unreadBookings(Int)
    /// PayPal's rows without a transaction ID,
    case withoutTransactionID(Int)
    /// PayPal's payments that aren't completed, by their status,
    case notCompleted([PaypalRowReport.Status])
    /// and transaction IDs that stand for payments of different days or amounts in it.
    case transactionIDTwice(Int)
    /// So many of PayPal's payments are stored with another day or amount.
    case storedOtherwise(Int, StoredConflict)
    /// Imports made from PayPal's short file hold payments of the same days, which can't be told from these.
    case shortFileStored(StoredConflict)

    /// The refusal in an error of the ledger; nil: it is none.
    init?(_ error: any Error) {
        switch error {
        case let refusal as ImportRefusal: self = refusal
        case LedgerError.importDisagrees: self = .currenciesDisagree
        default: return nil
        }
    }

    /// Whether it is about what only stores in pounds or dollars refuse.
    var isAboutHome: Bool {
        switch self {
        case .unreadBookings, .withoutTransactionID, .notCompleted, .transactionIDTwice, .storedOtherwise: true
        case .currenciesDisagree, .shortFileStored: false
        }
    }
}

/// The imports that stand in a file's way, and what deleting all of them together takes along.
nonisolated struct StoredConflict: Equatable, Sendable {
    struct Import: Equatable, Sendable {
        let id: UUID
        /// The file's; nil: not known.
        let name: String?
        let importedAt: Date
        let firstDay: String
        let lastDay: String
        /// Its days if day and month were swapped when it was read; nil: they weren't.
        var swappedDays: ClosedRange<String>?
    }

    /// What was set by hand on the payments that go, or joined to them. None of it comes back with a new import.
    struct Loss: Equatable, Sendable {
        var payments = 0
        var categories = 0
        var names = 0
        var receipts = 0
        var paybacks = 0
        var fixedCosts = 0

        var isNothing: Bool { categories + names + receipts + paybacks + fixedCosts == 0 }
    }

    let imports: [Import]
    let loss: Loss

    /// The days to download again.
    var firstDay: String { imports.map(\.firstDay).min() ?? "" }
    var lastDay: String { imports.map(\.lastDay).max() ?? "" }
    /// And those to download in case day and month were swapped; nil: they weren't, or the days are the same.
    var swappedDays: ClosedRange<String>? {
        let days = imports.compactMap(\.swappedDays)
        guard let first = days.map(\.lowerBound).min(), let last = days.map(\.upperBound).max(), (first, last) != (firstDay, lastDay)
        else { return nil }
        return first...last
    }
}

nonisolated extension ReadFile {
    /// Stores in these take a file whole or not at all.
    var isInPoundsOrDollars: Bool { ["GBP", "USD"].contains(home.code) }

    /// The kinds of payment PayPal's file names and the engine doesn't know, where the person says Yes to them first.
    var unknownTypes: [PaypalRowReport.UnknownType] { isInPoundsOrDollars ? file.paypalRows?.unknownTypes ?? [] : [] }

    /// Whether another answer in its window could lead around the refusal.
    func mayStillHelp(with refusal: ImportRefusal) -> Bool {
        guard refusal.isAboutHome else { return refusal == .currenciesDisagree && (openCurrency != nil || choice.layout != nil) }
        guard basis.home == nil else { return false }
        if case .ask = firstHome { return true }
        return openCurrency != nil
    }

    /// Refuses, for a store in pounds or dollars, what the file alone shows.
    func checkWhole() throws {
        guard isInPoundsOrDollars else { return }
        if let unread = file.skippedBookedCount, unread > 0 { throw ImportRefusal.unreadBookings(unread) }
        guard file.source == "paypal" else { return }
        if let rows = file.paypalRows {
            if rows.withoutId > 0 { throw ImportRefusal.withoutTransactionID(rows.withoutId) }
            if !rows.notCompleted.isEmpty { throw ImportRefusal.notCompleted(rows.notCompleted) }
        }
        let twice = Dictionary(grouping: file.transactions, by: \.externalId).values.count { rows in
            rows.contains { $0.day != rows[0].day || !BankTxn.sameAmount($0.amount, rows[0].amount) }
        }
        if twice > 0 { throw ImportRefusal.transactionIDTwice(twice) }
    }
}

nonisolated extension BankTxn {
    /// However many decimals either is written with.
    static func sameAmount(_ one: String, _ other: String) -> Bool {
        let locale = Locale(identifier: "en_US_POSIX")
        return Decimal(string: one, locale: locale) == Decimal(string: other, locale: locale)
    }
}
