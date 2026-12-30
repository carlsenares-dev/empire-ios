import Foundation
import SwiftData

// PayPal's file beside what is stored. Admission checks PayPal's own payments. The result also checks the bank
// payments that still count after sorting.

extension PhoneLedger {
    /// The headings of every import that isn't PayPal's own, as they are stored: `ReadFile.shortHeadings` says of each
    /// whether it is PayPal's short file.
    func storedHeadings() throws -> Set<[String]> {
        Set(try otherImports().flatMap(\.tables.headings))
    }

    /// Refuses PayPal's file where the store has the same payments another way. Gives the imports of the same days of which
    /// nobody can tell whether they hold PayPal's payments.
    func checkPaypal(_ read: ReadFile) throws -> [StoredConflict.Import] {
        guard read.file.source == "paypal", let days = Self.span(read.file.transactions.map(\.day)) else { return [] }
        if read.isInPoundsOrDollars { try checkTransactionIDs(read) }

        var short: [LedgerImport] = [], untold: [LedgerImport] = []
        for (record, tables, members) in try otherImports() {
            let kinds = tables.headings.map { read.shortHeadings[$0] }
            guard !kinds.contains(nil) else { throw LedgerError.readingOutdated }
            let isShort = kinds.contains(true)
            guard isShort || !tables.isCertain else { continue }
            // Its dates may have been read the other way round. Then its days are scattered over the year, so each counts alone.
            let stored = members.map { String($0.bookingDate.prefix(10)) }
            guard Self.span(stored)?.overlaps(days) == true || Self.swapped(stored)?.contains(where: days.contains) == true
            else { continue }
            if isShort { short.append(record) } else { untold.append(record) }
        }
        if !short.isEmpty { throw ImportRefusal.shortFileStored(try conflict(with: Set(short.map(\.id)))) }
        return try untold.isEmpty ? [] : conflict(with: Set(untold.map(\.id))).imports
    }

    /// Every import of a bank's file with its tables and its payments, whichever brought them first and whether or not it is
    /// left out.
    private func otherImports() throws -> [(record: LedgerImport, tables: ImportTables, members: [StoredPayment])] {
        let payments = try bankPayments()
        return try importTables(of: importRecords().filter { payments[$0.account] != nil }, payments: payments).map { record, tables in
            (record, tables, (payments[record.account] ?? []).filter { $0.importIDs.contains(record.id) })
        }
    }

    /// Refuses transaction IDs that are stored with another day or amount.
    private func checkTransactionIDs(_ read: ReadFile) throws {
        var stored: [String: StoredPayment] = [:]
        for payment in try storedPayments(of: read.account.id) {
            for key in payment.keyImports.keys { stored[key] = payment }
            stored[payment.key] = payment
        }
        let others = read.file.transactions.compactMap { row -> StoredPayment? in
            let key = LedgerPayment.key(account: read.account.id, source: read.file.source, externalId: row.externalId)
            guard let payment = stored[key] else { return nil }
            let isSame = payment.bookingDate.prefix(10) == row.day && BankTxn.sameAmount(payment.amount, row.amount)
            return isSame ? nil : payment
        }
        guard !others.isEmpty else { return }
        throw ImportRefusal.storedOtherwise(Set(others.map(\.id)).count, try conflict(with: Set(others.flatMap(\.importIDs))))
    }

    /// These imports, the oldest first, and what deleting all of them takes along.
    func conflict(with ids: Set<UUID>) throws -> StoredConflict {
        let payments = try fetch(FetchDescriptor<StoredPayment>())
        let imports = try importRecords().filter { ids.contains($0.id) }.reversed().map { record in
            let days = payments.filter { $0.importIDs.contains(record.id) }.map { String($0.bookingDate.prefix(10)) }
            return StoredConflict.Import(id: record.id, name: record.fileName, importedAt: record.importedAt,
                                         firstDay: days.min() ?? "", lastDay: days.max() ?? "",
                                         swappedDays: Self.swapped(days).flatMap(Self.span))
        }
        // One that several of them supply goes only when all are deleted.
        let gone = Set(payments.filter { !$0.importIDs.isEmpty && ids.isSuperset(of: $0.importIDs) }.map(\.id))
        let effects = try removalEffects(id: imports.first?.id ?? UUID(), token: batchObserver().token, deleted: gone, sort: ImportSortPlan())
        return StoredConflict(imports: imports, loss: .init(payments: gone.count, categories: effects.categories, names: effects.names,
                                                            receipts: effects.joinedReceipts, paybacks: effects.paybacks,
                                                            fixedCosts: effects.fixedCostMarks))
    }

    private static func span(_ days: [String]) -> ClosedRange<String>? {
        guard let first = days.min(), let last = days.max() else { return nil }
        return first...last
    }

    /// An import's days as the other date order reads them. Nil when one of them can't be read so: then none was.
    private static func swapped(_ days: [String]) -> [String]? {
        var swapped: [String] = []
        for day in days {
            let parts = day.split(separator: "-")
            guard parts.count == 3, let number = Int(parts[2]), number <= 12 else { return nil }
            swapped.append([parts[0], parts[2], parts[1]].joined(separator: "-"))
        }
        return swapped
    }
}

nonisolated extension ImportTables {
    /// All headings that are known of it.
    var headings: [[String]] { tables.map(\.header).filter { !$0.isEmpty } + rowHeadings.sorted { $0.joined() < $1.joined() } }
}

extension PhoneLedger {
    /// The bank payments among `payments` to PayPal or from it, whatever days its files have and whether they are there: the
    /// one with a purchase can come later, and a shop rule made from its bank payment would hide it.
    func paypalLines(among payments: [LedgerPayment], engine: AresiumEngine) async -> Set<String> {
        let bank = payments.filter { $0.source == "bank" }
        guard let first = bank.map(\.bookingDate).min(), let last = bank.map(\.bookingDate).max() else { return [] }
        // The engine names the debits on days that PayPal's file covers: ask as if one covered them all, and as if money from
        // PayPal went there, for it tells PayPal by the same text.
        let everyDay = EngineImportSpan(accountId: "paypal", source: "paypal", firstDay: first, lastDay: last, isIncluded: true)
        let asked = bank.map { payment in
            var line = payment.sorting()
            line.amount = -abs(line.amount)
            return line
        }
        do {
            let lines = try await engine.paypalTopUps(asked, phoneCoverage: EnginePhoneCoverage(today: last, importSpans: [everyDay]))
            return Set(bank.indices.compactMap { lines[$0] ? bank[$0].id : nil })
        } catch {
            // Without an answer each selected bank payment changes alone. A shop rule could hide real purchases.
            return Set(bank.map(\.id))
        }
    }

    /// Whether PayPal's own file was ever imported. Most stores have none, and nothing about PayPal is counted there.
    func hasPaypalPayments() throws -> Bool {
        var paypal = FetchDescriptor<StoredPayment>(predicate: #Predicate { $0.source == "paypal" })
        paypal.fetchLimit = 1
        return try !fetch(paypal).isEmpty
    }

    /// The bank payments each kind of notice would name as the ledger is now.
    func paypalPayments(engine: AresiumEngine, catalog: CategoryCatalog, today: String,
                        preferences: DashboardPreferences) async throws -> [PaypalNotice] {
        guard try hasPaypalPayments() else { return [] }
        let counted = try countedPayments()
        let dashboard = try await dashboard(engine: engine, catalog: catalog, language: .current, today: today,
                                            preferences: preferences)
        guard counted.token == dashboard.ledgerRevision else { throw BatchChangeError.changed }
        let pairs = pairs(dashboard.pairs ?? [], in: counted.rows, transfers: catalog.transferIDs)
        let decided = Set(counted.rows.lazy.filter(\.categorySource.isByHand).map(\.id))
        return (pairs.ids.isEmpty ? [] : [pairs]) + PaypalNotice.alone(in: dashboard, decided: decided)
    }

    private func pairs(_ pairs: [PaypalPair], in payments: [LedgerPayment], transfers: Set<String>) -> PaypalNotice {
        let purchases = Dictionary(pairs.compactMap { pair in pair.purchase.map { (pair.bank, $0) } }, uniquingKeysWith: { first, _ in first })
        guard !purchases.isEmpty else { return PaypalNotice(kind: .pairs, ids: []) }
        let rows = Dictionary(payments.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var sorted: [String: Bool] = [:]
        for (bank, purchase) in purchases {
            guard let bank = rows[bank], PaypalHandover.isChosen(bank, transfers: transfers) else { continue }
            sorted[bank.id] = rows[purchase].map { $0.category == bank.category || !PaypalHandover.isOpen($0) } ?? false
        }
        return PaypalNotice(pairs: purchases, sorted: sorted)
    }
}
