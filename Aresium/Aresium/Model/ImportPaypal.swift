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
    /// The bank debits among `payments` that go to PayPal, whatever days its files have: the one with a purchase can come
    /// later, and a shop rule made from its debit would hide it.
    func debitsToPaypal(among payments: [LedgerPayment], engine: AresiumEngine) async -> Set<String> {
        let bank = payments.filter { $0.source == "bank" }
        guard let first = bank.map(\.bookingDate).min(), let last = bank.map(\.bookingDate).max() else { return [] }
        // The engine names the debits on days that PayPal's file covers: ask as if one covered them all.
        let everyDay = EngineImportSpan(accountId: "paypal", source: "paypal", firstDay: first, lastDay: last, isIncluded: true)
        do {
            let debits = try await engine.paypalTopUps(bank.map { $0.sorting() },
                                                       phoneCoverage: EnginePhoneCoverage(today: last, importSpans: [everyDay]))
            return Set(bank.indices.compactMap { debits[$0] ? bank[$0].id : nil })
        } catch {
            // Without an answer each selected bank payment changes alone. A shop rule could hide real purchases.
            return Set(bank.map(\.id))
        }
    }

    /// The bank debits to PayPal each kind of notice would name as the ledger is now.
    func paypalPayments(engine: AresiumEngine, catalog: CategoryCatalog, today: String,
                        preferences: DashboardPreferences) async throws -> [PaypalNotice.Kind: Set<String>] {
        var paypal = FetchDescriptor<StoredPayment>(predicate: #Predicate { $0.source == "paypal" })
        paypal.fetchLimit = 1
        guard try !fetch(paypal).isEmpty else { return [:] }

        let stored = try allStoredPayments()
        let admission = PaymentAdmission(try importRecords())
        let counted = countedPayments(in: stored, admission: admission)
        let byHand = counted.rows.filter { $0.categorySource == .manual || $0.categorySource == .single }
        var sorted = try sortedByHand(byHand, stored: stored, transfers: catalog.transferIDs)
        let dashboard = try await dashboard(engine: engine, catalog: catalog, language: .current, today: today,
                                            preferences: preferences)
        guard counted.token == dashboard.ledgerRevision else { throw BatchChangeError.changed }
        // Empty sets would say that nothing was affected, and the next answer would name old payments as new ones.
        guard !dashboard.paypalMatchesMissing else { throw BatchChangeError.unavailable }
        for movement in dashboard.cash?.movements ?? [] where movement.kind == .receipt {
            sorted.subtract(movement.paidFrom ?? [])
        }
        // Whoever put a payment into Own transfers by hand has decided that it doesn't count.
        let decided = Set(byHand.map(\.id))
        var named: [PaypalNotice.Kind: Set<String>] = [:]
        for row in dashboard.transactions {
            if sorted.contains(row.id), row.paypalMatched == true, PaypalNotice.Kind.sortedByHand.applies(to: row) {
                named[.sortedByHand, default: []].insert(row.id)
            } else if !decided.contains(row.id), PaypalNotice.Kind.leftOut.applies(to: row) {
                named[.leftOut, default: []].insert(row.id)
            }
        }
        return named
    }

    /// The bank's debits that the person gave a category which counts, without those linked to a receipt or a repayment.
    private func sortedByHand(_ byHand: [LedgerPayment], stored: [LedgerPayment], transfers: Set<String>) throws -> Set<String> {
        var candidates = Set<String>()
        for row in byHand where row.source == "bank" {
            if let category = row.category, !transfers.contains(category) { candidates.insert(row.id) }
        }
        guard !candidates.isEmpty else { return [] }

        // Even a repayment in a file left out of the totals still holds its link.
        for row in stored {
            for link in row.paysBack ?? [] {
                candidates.remove(row.id)
                candidates.remove(link.payment)
            }
        }
        return candidates.subtracting(try takenPayments(besides: nil))
    }
}
