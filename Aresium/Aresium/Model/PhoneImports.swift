import Foundation
import SwiftData

nonisolated struct LedgerImport: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let account: String
    let fileName: String?
    let importedAt: Date
    let earlier: Bool
    let newCount: Int
    let alreadyCount: Int
    let markedCount: Int
    var isLeftOut = false
    var balanceBreakFirstDay: String?
    var balanceBreakLastDay: String?
    var skippedBookedCount: Int?
    /// Schema 13: the days in which the balances of other currencies than the euro cannot be trusted; nil: none. The two
    /// days above are the euro's.
    var balanceBreaks: [CurrencyBreak]?
    /// Schema 13: the tables it was read from, also when all its payments were already there. A ZIP can have several; nil:
    /// it has none (CAMT, MT940), or they are not known.
    var tables: [FileTable]?
    /// Schema 13: what its result said beside the counts above (`AddedPayments`), to say it again when the same attempt
    /// is replayed; nil: not kept.
    var keptOtherCurrency: Int?
    var sameDayOtherCurrency: Int?
    var changedAmount: Int?
    /// Schema 13: how many of its new payments are on days the account had already imported; nil: not counted.
    var newOnImportedDays: Int?

    /// Those of the last four that are kept.
    var resultCounts: [Int] { [keptOtherCurrency, sameDayOtherCurrency, changedAmount, newOnImportedDays].compactMap(\.self) }
}

/// The days in which a statement's balances in one currency cannot be trusted.
nonisolated struct CurrencyBreak: Codable, Equatable, Sendable {
    /// ISO 4217.
    let currency: String
    let firstDay: String
    let lastDay: String
}

nonisolated struct ImportListEntry: Equatable, Identifiable, Sendable {
    let record: LedgerImport
    let accountName: String
    let firstDay: String?
    let lastDay: String?
    let openMarks: Int
    var memberCount = 0
    var transitionCount = 0
    var token: LedgerRevision? = nil
    var id: UUID { record.id }
}

nonisolated struct ImportMark: Equatable, Identifiable, Sendable {
    struct Candidate: Equatable, Identifiable, Sendable {
        let payment: LedgerPayment
        let record: LedgerImport?
        let differences: Set<ImportBookingEvidence.Field>
        let conflicts: [ImportBookingEvidence.Field]
        var id: String { payment.id }
    }
    let payment: LedgerPayment
    let record: LedgerImport?
    let candidates: [Candidate]
    var id: String { payment.id }
}

nonisolated enum FollowUpKind: String, Sendable { case sort, sortAndMatch }

nonisolated struct ImportFollowUp: Sendable {
    let id: UUID
    let importID: UUID?
    let kind: FollowUpKind
    let paymentIDs: [String]
}

nonisolated struct ImportEdit: Equatable {
    let id = UUID()
    let removed: Set<String>
}

nonisolated struct ImportPaybackRemoval: Equatable, Sendable {
    let payer: String
    let expense: String
}

nonisolated struct ImportMergePlan: Sendable {
    let copyID: String
    let candidateID: String
    let effects: ImportDeletionPlan
    let reactivation: ImportMergeReactivation?
}

nonisolated struct ImportMergeReactivation: Sendable {
    let payment: LedgerPayment
    let joinedReceipt: LedgerReceipt?
    let paybacks: [ImportPaybackRemoval]
    let paidFromReceipts: [LedgerReceipt]
    let fixedCostMarks: [FixedCostMark]
}

nonisolated struct ImportSortPlan: Sendable {
    var ids: [String] = []
    var results: [SortResult] = []
    var changedCategories: [String: String?] = [:]
    var paybacks: [ImportPaybackRemoval] = []
}

nonisolated struct ImportDeletionPlan: Identifiable, Sendable {
    let id: UUID
    let token: LedgerRevision
    let deleted: Set<String>
    var shared: Int
    let categories: Int
    let names: Int
    let joinedReceipts: Int
    /// The deleted payments some receipt's "None of these" turned down, each counted once.
    let declinedPayments: Int
    let paidFromReferences: Int
    let paybacks: Int
    let fixedCostMarks: Int
    let resorted: Int
    let resortedPaybacks: [ImportPaybackRemoval]
    var retainedCounted: Set<String> = []
    var retainedLeftOut: Set<String> = []
    var newlyLeftOut: Set<String> = []
    var newlyLeftOutRows: [LedgerPayment] = []
    var provisionalReceipts = 0
    var losesTypedBalance = false
    /// The other imports that hold the payments that stay, newest first. Empty while every payment of the deleted import
    /// is in the home currency.
    var retainedIn: [LedgerImport] = []
    var sort = ImportSortPlan()
}

extension PhoneLedger {
    /// Stores the file's new payments. The first ones decide the store's home currency: `home`, the file's or the
    /// proposed one. `basis`: what the file was read with; throws `homeChanged` when the store adds up in something else
    /// by now. `layout`: one the person confirmed for this file, saved with the payments or not at all. `currency`: chosen
    /// for the open payments of a file read with a saved layout. See `keepLayout`.
    func add(_ file: BankFile, account: LedgerAccount, fileName: String, attemptID: UUID = UUID(),
             home: HomeCurrency = HomeProposal.current, expecting basis: ReadBasis? = nil, saving layout: CsvLayout? = nil,
             proposing currency: String? = nil, at date: Date = .now) throws -> AddedPayments {
        if let (_, counts) = try recordedImport(attemptID) { return counts }
        if let basis, try homeCurrency() != basis.home { throw LedgerError.homeChanged(try countedHome()) }
        let accountID = account.id
        var added = AddedPayments(accountName: account.name, skippedBookedCount: file.skippedBookedCount ?? 0)
        let problems = file.statementProblems ?? []
        guard !file.transactions.isEmpty || !problems.isEmpty else { return added }
        let stored = try fetch(FetchDescriptor<StoredPayment>(predicate: #Predicate { $0.account == accountID }))
        let euroBreak = problems.isEmpty ? nil
            : Self.breakDays(of: problems, bookingDays: file.transactions.map(\.day), at: date)
        let otherBreaks = try currencyBreaks(in: file, stored: stored, at: date)
        let rows = file.transactions.map { txn in
            (key: LedgerPayment.key(account: accountID, source: file.source, externalId: txn.externalId), txn: txn)
        }
        let canonical = Dictionary(uniqueKeysWithValues: stored.map { ($0.key, $0) })
        var aliases: [String: (payment: StoredPayment, imports: [UUID])] = [:]
        for payment in stored {
            for (key, imports) in payment.keyImports where key != payment.key {
                aliases[key] = (payment, imports)
            }
        }
        let byKey = Dictionary(grouping: rows, by: \.key)
        var seen = Set<String>()
        let firstRows = rows.indices.filter { seen.insert(rows[$0].key).inserted }
        added.already = rows.count - firstRows.count

        // Every canonical row reserves its payment before an alternate key can take it.
        var matched: [Int: StoredPayment] = [:]
        var taken = Set<String>()
        for index in firstRows {
            guard let payment = canonical[rows[index].key] else { continue }
            matched[index] = payment
            taken.insert(payment.id)
        }
        let bank = file.source == "bank"
        var collisions: [Int: (payment: StoredPayment, imports: [UUID])] = [:]
        var checks: [Int: [String]] = [:]
        for index in firstRows where matched[index] == nil {
            guard let alias = aliases[rows[index].key] else { continue }
            if taken.insert(alias.payment.id).inserted {
                matched[index] = alias.payment
            } else {
                collisions[index] = alias
            }
        }
        // A payment is only separated when every row for one of its keys is in its currency. Otherwise the row in the
        // other currency would keep the payment, or become a second one, and the booking could count twice.
        let separated = Set(collisions.values.map(\.payment.id))
        for row in rows {
            guard let payment = canonical[row.key] ?? aliases[row.key]?.payment, separated.contains(payment.id),
                  !Self.sameCurrency(row.txn.currency, payment.currency) else { continue }
            throw LedgerError.importDisagrees
        }
        // A payment found by its key keeps its own currency and amount, whatever this file says.
        let keyMatches = matched.map { (row: rows[$0.key].txn, payment: $0.value) }
        added.keptOtherCurrency = keyMatches.count { !Self.sameCurrency($0.row.currency, $0.payment.currency) }
        if try countedHome() != .euro {
            added.changedAmount = keyMatches.count { Self.decimal($0.row.amount) != Self.decimal($0.payment.amount) }
        }
        var groups: [BankBookingGroup: [Int]] = [:]
        if bank {
            for index in firstRows where matched[index] == nil {
                let txn = rows[index].txn
                if let group = BankBookingGroup(day: txn.day, amount: txn.amount, currency: txn.currency,
                                                rounding: .ownDecimals) {
                    groups[group, default: []].append(index)
                }
            }
        }
        let candidates = Dictionary(grouping: stored.filter { bank && $0.source == "bank" && !taken.contains($0.id) }) {
            BankBookingGroup(day: $0.bookingDate, amount: $0.amount, currency: $0.currency, rounding: .ownDecimals)
        }
        for (group, indices) in groups {
            guard let available = candidates[group] else { continue }
            let details = available.map { ImportBookingEvidence(Self.value($0)) }
            let evidence = indices.map { index in
                let txn = rows[index].txn
                let balance = ImportBookingEvidence.bankGivenBalance(txn.balance, raw: txn.raw, format: file.format)
                return ImportBookingEvidence(text: txn.description, name: txn.counterparty, iban: txn.counterpartyIban,
                                             bankBalance: balance, raw: txn.raw)
            }
            let memberships = available.map { Set($0.importIDs) }
            let inherited = indices.map { Set(collisions[$0]?.imports ?? []) }
            // A repaired row and a candidate already seen separately in an earlier file cannot represent one payment.
            func canPair(_ row: Int, _ candidate: Int) -> Bool {
                inherited[row].isDisjoint(with: memberships[candidate])
            }
            let pairs = ImportGroupMatch.pairs(rows: evidence, candidates: details, canPair: canPair)
            for (row, candidate) in pairs { matched[indices[row]] = available[candidate] }
            let used = Set(pairs.values)
            let remaining = available.indices.filter { !used.contains($0) }.sorted { left, right in
                let a = available[left], b = available[right]
                if a.sequence == b.sequence { return a.id < b.id }
                return a.sequence < b.sequence
            }
            if !remaining.isEmpty {
                for (row, index) in indices.enumerated() where matched[index] == nil {
                    checks[index] = remaining.filter { canPair(row, $0) }.map { available[$0].id }
                }
            }
        }
        added.sameDayOtherCurrency = Self.countInOtherCurrency(firstRows.filter { matched[$0] == nil }.map { rows[$0].txn },
                                                               stored: stored)

        var replaced: CsvLayout?
        try withImportSave {
            // Before any payment is added: a store without amounts takes the file's home currency.
            var stamp: HomeCurrency?
            if firstRows.contains(where: { matched[$0] == nil }) {
                let isFirst = try homeCurrency() == nil
                let settled = try settleHome(home)
                if isFirst { added.firstHome = settled }
                stamp = settled
            }
            replaced = try keepLayout(confirmed: layout, of: file, proposing: currency, readWith: basis, at: date)
            if let storedAccount = try fetch(FetchDescriptor<StoredAccount>(predicate: #Predicate { $0.id == accountID })).first {
                if storedAccount.iban == nil { storedAccount.iban = account.iban }
                if storedAccount.bank == nil { storedAccount.bank = account.bank }
                added.accountName = storedAccount.name
            } else {
                modelContext.insert(StoredAccount(id: accountID, name: account.name, iban: account.iban,
                                                  bank: account.bank, currency: account.currency))
            }
            var sequence = try lastSequence()
            var movedEvidence: [Int: [ImportBalanceEvidence]] = [:]
            for (index, collision) in collisions {
                let suppliers = Set(collision.imports)
                if !collision.payment.hasMalformedBalanceEvidence {
                    movedEvidence[index] = collision.payment.balanceEvidence.filter { Set($0.suppliers).isSubset(of: suppliers) }
                    collision.payment.balanceEvidence.removeAll { Set($0.suppliers).isSubset(of: suppliers) }
                }
                collision.payment.keyImports.removeValue(forKey: rows[index].key)
            }
            // Once every key has moved: a balance that several keys' imports supplied together stays where it is.
            if !collisions.isEmpty {
                let counting = Set(try fetch(FetchDescriptor<StoredImport>(predicate: #Predicate { !$0.isLeftOut })).map(\.id))
                for collision in collisions.values { Self.keepOwnSuppliers(of: collision.payment, counting: counting) }
            }
            for index in firstRows {
                let (key, txn) = rows[index]
                let imports = (collisions[index]?.imports ?? []) + [attemptID]
                let bankBalance = bank ? ImportBookingEvidence.bankGivenBalance(txn.balance, raw: txn.raw, format: file.format) : nil
                let existing = matched[index]
                let bookedAmount = existing?.amount ?? txn.amount
                let bookedCurrency = existing?.currency ?? txn.currency
                let booked = BankBookingGroup(day: existing?.bookingDate ?? txn.day, amount: bookedAmount,
                                              currency: bookedCurrency, rounding: .hundredths)
                let observed = bank ? byKey[key, default: []].compactMap { row -> ImportBalanceEvidence? in
                    if row.txn.balanceChecked == true, ImportBookingEvidence.hasStatementShape(row.txn.raw),
                       let balance = row.txn.balance, let cents = ImportBalanceEvidence.exactCents(balance) {
                        let locale = Locale(identifier: "en_US_POSIX")
                        guard let booked, BankBookingGroup(day: row.txn.day, amount: row.txn.amount,
                                                           currency: row.txn.currency, rounding: .hundredths) == booked,
                              Decimal(string: row.txn.amount, locale: locale) == Decimal(string: bookedAmount, locale: locale)
                        else { return nil }
                        return ImportBalanceEvidence(cents: cents, suppliers: [attemptID], calculated: true)
                    }
                    guard Self.sameCurrency(row.txn.currency, bookedCurrency) else { return nil }
                    let amount = ImportBookingEvidence.bankGivenBalance(row.txn.balance, raw: row.txn.raw, format: file.format)
                    return ImportBalanceEvidence.legacy(amount, suppliers: [attemptID])
                } : []
                var seenEvidence = Set<ImportBalanceEvidence>()
                let evidence = ((movedEvidence[index] ?? []) + observed).filter { seenEvidence.insert($0).inserted }
                if let payment = existing {
                    if !payment.hasMalformedBalanceEvidence { payment.balanceEvidence += evidence }
                    payment.keyImports[key, default: []].append(contentsOf: imports)
                    added.already += 1
                    continue
                }
                sequence += 1
                let check = checks[index] ?? []
                let payment = LedgerPayment(id: UUID().uuidString, account: accountID, source: file.source,
                                            externalId: txn.externalId, bookingDate: txn.day,
                                            valueDate: txn.valueDate.map { String($0.prefix(10)) }, amount: txn.amount,
                                            currency: txn.currency, text: txn.description, counterparty: txn.counterparty,
                                            counterpartyIban: txn.counterpartyIban, balance: txn.balance, raw: txn.raw,
                                            category: nil, categorySource: .none, extraCategories: [], sequence: sequence,
                                            checkAgainst: check, keyImports: [key: imports],
                                            bankBalance: bankBalance, balanceEvidence: evidence,
                                            homeAtImport: stamp?.code)
                modelContext.insert(StoredPayment(payment))
                added.newIDs.append(payment.id)
                if !check.isEmpty { added.marked += 1 }
            }
            added.added = added.newIDs.count
            let record = LedgerImport(id: attemptID, account: accountID, fileName: fileName, importedAt: date,
                                      earlier: false, newCount: added.added, alreadyCount: added.already, markedCount: added.marked,
                                      balanceBreakFirstDay: euroBreak?.first, balanceBreakLastDay: euroBreak?.last,
                                      skippedBookedCount: file.skippedBookedCount, balanceBreaks: otherBreaks,
                                      tables: file.sourceTables, keptOtherCurrency: added.keptOtherCurrency,
                                      sameDayOtherCurrency: added.sameDayOtherCurrency, changedAmount: added.changedAmount)
            modelContext.insert(StoredImport(record))
            if !rows.isEmpty {
                modelContext.insert(StoredFollowUp(importID: attemptID, paymentIDs: added.newIDs, at: date))
            }
        }
        if let replaced { markTable(of: replaced) }
        return added
    }

    /// What the bank's next files are read with is only a reading nobody disagreed about. When another file's answer
    /// changed what is saved for the table since this one was read (`basis`; nil: just now), and that isn't the same reading
    /// as this one's answer (`confirmed`), neither stays: the next file asks. A currency only proposes: the last one is
    /// kept. Returns the layout of a table that is read another way from now on, to be marked once that is saved.
    private func keepLayout(confirmed: CsvLayout?, of file: BankFile, proposing currency: String?, readWith basis: ReadBasis?,
                            at date: Date) throws -> CsvLayout? {
        guard let layout = confirmed ?? file.layout else { return nil }
        let saved = try savedLayout(like: layout), table = Self.tableKey(layout)
        let mark = tableMarks[table] ?? ledgerMark
        let isUnchanged = basis.map { ($0.layouts.marks[table] ?? $0.layouts.ledger) == mark } ?? true
        if let confirmed {
            let isOther = if isUnchanged || CsvLayout.readAlike(saved, confirmed) { try storeLayout(confirmed, at: date) }
                else { try removeLayout(like: confirmed) }
            return isOther ? confirmed : nil
        }
        if let currency, isUnchanged, var saved, saved.currency != currency {
            saved.currency = currency
            _ = try storeLayout(saved, at: date)
        }
        return nil
    }

    private static func sameCurrency(_ one: String, _ other: String) -> Bool {
        CountedCurrency.code(one) == CountedCurrency.code(other)
    }

    /// Cuts the suppliers of a payment's balances to the imports it still has, while every supplier counts. With one of them
    /// left out the balance was withheld, and naming only the others would bring it back: it goes. So does a balance
    /// without a supplier left.
    private static func keepOwnSuppliers(of payment: StoredPayment, counting: Set<UUID>) {
        guard !payment.hasMalformedBalanceEvidence else { return }
        let imports = Set(payment.importIDs), before = payment.balanceEvidence
        var seen = Set<ImportBalanceEvidence>()
        let kept = before.compactMap { evidence -> ImportBalanceEvidence? in
            let suppliers = evidence.suppliers.filter(imports.contains)
            guard suppliers.count == evidence.suppliers.count || counting.isSuperset(of: evidence.suppliers) else { return nil }
            let cut = ImportBalanceEvidence(cents: evidence.cents, suppliers: suppliers, calculated: evidence.calculated)
            return !suppliers.isEmpty && seen.insert(cut).inserted ? cut : nil
        }
        if kept != before { payment.balanceEvidence = kept }
    }

    private static func decimal(_ amount: String) -> Decimal? {
        Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// How many of these bookings the account already had on that day, with that amount, in another currency.
    private static func countInOtherCurrency(_ bookings: [BankTxn], stored: [StoredPayment]) -> Int {
        struct Booking: Hashable {
            let day: String
            let amount: Decimal?
        }
        let days = Set(bookings.map(\.day))
        var currencies: [Booking: Set<String>] = [:]
        for payment in stored {
            let day = String(payment.bookingDate.prefix(10))
            guard days.contains(day) else { continue }
            currencies[Booking(day: day, amount: decimal(payment.amount)), default: []]
                .insert(CountedCurrency.code(payment.currency))
        }
        return bookings.count { row in
            let known = currencies[Booking(day: row.day, amount: decimal(row.amount))] ?? []
            return known.contains { $0 != CountedCurrency.code(row.currency) }
        }
    }

    /// From the problems' first day to their last, with the bookings between; a missing start or end leaves that side open.
    private static func breakDays(of problems: [StatementProblem], bookingDays: [String],
                                  at date: Date) -> (first: String, last: String) {
        let starts = problems.compactMap(\.firstDay).filter(LedgerExport.isDay)
        let ends = problems.compactMap(\.lastDay).filter(LedgerExport.isDay)
        var days = starts + ends + bookingDays.filter(LedgerExport.isDay)
        let first = (starts.count == problems.count ? days.min() : nil) ?? LedgerExport.openBreakStart
        if ends.count != problems.count {
            let calendar = ReceiptDay.calendar
            let nextDay = calendar.date(byAdding: .day, value: 1, to: date) ?? date
            days.append(LedgerExport.day(nextDay, calendar: calendar))
        }
        // The open-start sentinel must also form an ordered pair with any supplied end.
        return (first, days.reduce(first) { max($0, $1) })
    }

    /// One window for each currency but the euro whose balances a problem breaks. A problem that names none counts for
    /// all the file's currencies; without a readable row, for the account's and the store's own.
    private func currencyBreaks(in file: BankFile, stored: [StoredPayment], at date: Date) throws -> [CurrencyBreak]? {
        let problems = file.statementProblems ?? []
        guard !problems.isEmpty else { return nil }
        let code = CountedCurrency.code
        var unnamed = Set(file.transactions.map { code($0.currency) })
        if file.transactions.isEmpty {
            unnamed = Set(stored.map { code($0.currency) })
            if let home = try homeCurrency() { unnamed.insert(home.code) }
        }
        let broken = problems.map { problem in
            let named = Set((problem.currencies ?? []).map(code))
            return (problem: problem, codes: named.isEmpty ? unnamed : named)
        }
        let codes = broken.reduce(into: Set<String>()) { $0.formUnion($1.codes) }
            .filter { $0 != HomeCurrency.euro.code && LedgerExport.isCurrencyCode($0) }
        let breaks = codes.sorted().map { currency in
            let days = Self.breakDays(of: broken.filter { $0.codes.contains(currency) }.map(\.problem),
                                      bookingDays: file.transactions.filter { code($0.currency) == currency }.map(\.day),
                                      at: date)
            return CurrencyBreak(currency: currency, firstDay: days.first, lastDay: days.last)
        }
        return breaks.isEmpty ? nil : breaks
    }

    func recordedImport(_ attemptID: UUID) throws -> (LedgerImport, AddedPayments)? {
        if try fetch(FetchDescriptor<StoredDeletedImport>(predicate: #Predicate { $0.id == attemptID })).first != nil {
            throw LedgerError.importDeleted
        }
        guard let record = try fetch(FetchDescriptor<StoredImport>(predicate: #Predicate { $0.id == attemptID })).first
        else { return nil }
        let due = try fetch(FetchDescriptor<StoredFollowUp>(predicate: #Predicate { $0.importID == attemptID }))
        let newIDs = due.first?.paymentIDs ?? []
        let name = try account(record.account)?.name ?? record.account
        return (record.value, AddedPayments(newIDs: newIDs, already: record.alreadyCount, accountName: name,
                                           added: record.newCount, marked: record.markedCount,
                                           skippedBookedCount: record.skippedBookedCount ?? 0,
                                           keptOtherCurrency: record.keptOtherCurrency ?? 0,
                                           sameDayOtherCurrency: record.sameDayOtherCurrency ?? 0,
                                           changedAmount: record.changedAmount ?? 0))
    }

    func sortedImportPaymentIDs() throws -> Set<String> {
        Set(try fetch(FetchDescriptor<StoredPayment>(predicate: #Predicate { $0.category != nil })).map(\.id))
    }

    func importRecords() throws -> [LedgerImport] {
        try fetch(FetchDescriptor<StoredImport>(sortBy: [SortDescriptor(\.importedAt, order: .reverse)]))
            .map(\.value)
    }

    @discardableResult
    func setImportLeftOut(_ id: UUID, to leftOut: Bool, token: LedgerRevision? = nil) throws -> Bool {
        if let token, token != batchObserver().token { throw BatchChangeError.changed }
        guard let record = try fetch(FetchDescriptor<StoredImport>(predicate: #Predicate { $0.id == id })).first
        else { throw LedgerError.importDeleted }
        guard record.isLeftOut != leftOut else { return false }
        try withImportSave(affectsAdmission: true) { record.isLeftOut = leftOut }
        return true
    }

    func importHistory() throws -> (entries: [ImportListEntry], malformedCount: Int, malformedBalanceCount: Int) {
        (try importList(), try countedPayments().malformedIDs.count, try malformedBalanceCount())
    }

    func importList() throws -> [ImportListEntry] {
        let records = try importRecords()
        let admission = PaymentAdmission(records)
        let token = batchObserver().token
        let names = Dictionary(uniqueKeysWithValues: try accounts().map { ($0.id, $0.name) })
        var bookings: [UUID: [(LedgerPayment, Set<UUID>)]] = [:]
        for payment in try allStoredPayments() {
            guard let membership = admission.membership(payment) else { continue }
            for id in membership { bookings[id, default: []].append((payment, membership)) }
        }
        return (records.filter { !$0.earlier } + records.filter(\.earlier)).map { record in
            let rows = bookings[record.id] ?? []
            let days = rows.map { $0.0.bookingDate }
            let transitions = rows.count { _, membership in
                admission.includes(membership) != admission.includes(membership, updating: record.id,
                                                                       leftOut: !record.isLeftOut)
            }
            return ImportListEntry(record: record, accountName: names[record.account] ?? record.account,
                firstDay: days.min(), lastDay: days.max(), openMarks: rows.count { !($0.0.checkAgainst ?? []).isEmpty },
                memberCount: rows.count, transitionCount: transitions, token: token)
        }
    }

    func importMarks(in importID: UUID? = nil) throws -> [ImportMark] {
        let records = Dictionary(uniqueKeysWithValues: try importRecords().map { ($0.id, $0) })
        let stored = try fetch(FetchDescriptor<StoredPayment>(sortBy: [SortDescriptor(\.sequence)]))
        let byID = Dictionary(uniqueKeysWithValues: stored.map { ($0.id, $0) })
        return stored.compactMap { payment in
            guard !payment.checkAgainst.isEmpty, importID.map(payment.importIDs.contains) ?? true else { return nil }
            let booking = Self.value(payment)
            let evidence = ImportBookingEvidence(booking)
            let candidates = payment.checkAgainst.compactMap { id -> ImportMark.Candidate? in
                guard let candidate = byID[id] else { return nil }
                let other = Self.value(candidate)
                let otherEvidence = ImportBookingEvidence(other)
                var differences = evidence.differences(from: otherEvidence)
                if booking.bookingDate != other.bookingDate { differences.insert(.day) }
                if booking.amountValue != other.amountValue || booking.countedCurrency != other.countedCurrency {
                    differences.insert(.amount)
                }
                let record = candidate.importIDs.first.flatMap { records[$0] }
                return ImportMark.Candidate(payment: other, record: record, differences: differences,
                                            conflicts: Self.importMergeConflicts(booking, other, evidence: evidence, otherEvidence: otherEvidence))
            }
            guard !candidates.isEmpty else { return nil }
            return ImportMark(payment: booking, record: payment.importIDs.first.flatMap { records[$0] }, candidates: candidates)
        }
    }

    func pendingImportWork() throws -> [ImportFollowUp] {
        try fetch(FetchDescriptor<StoredFollowUp>(sortBy: [SortDescriptor(\.createdAt)])).compactMap { work in
            guard let kind = FollowUpKind(rawValue: work.kind) else { return nil }
            return ImportFollowUp(id: work.id, importID: work.importID, kind: kind, paymentIDs: work.paymentIDs)
        }
    }

    func finishImportWork(_ ids: Set<UUID>) throws {
        try withImportSave {
            for work in try fetch(FetchDescriptor<StoredFollowUp>()) where ids.contains(work.id) {
                modelContext.delete(work)
            }
        }
    }

    private static func importMergeConflicts(_ payment: LedgerPayment, _ other: LedgerPayment,
                                             evidence: ImportBookingEvidence, otherEvidence: ImportBookingEvidence)
        -> [ImportBookingEvidence.Field] {
        let group = BankBookingGroup(day: payment.bookingDate, amount: payment.amount, currency: payment.currency,
                                     rounding: .ownDecimals)
        let otherGroup = BankBookingGroup(day: other.bookingDate, amount: other.amount, currency: other.currency,
                                          rounding: .ownDecimals)
        var conflicts = evidence.conflicts(with: otherEvidence)
        if group?.day != otherGroup?.day { conflicts.append(.day) }
        if group?.cents != otherGroup?.cents || group?.thousandths != otherGroup?.thousandths
            || group?.currency != otherGroup?.currency { conflicts.append(.amount) }
        return conflicts
    }

    /// Clears a mark or merges into one of its live candidates. A merge never copies personal edits or references.
    func answerImportMark(_ id: String, keeping candidateID: String?, plan: ImportMergePlan? = nil) throws -> Set<String> {
        if let plan {
            guard plan.copyID == id, plan.candidateID == candidateID, plan.effects.token == batchObserver().token
            else { throw BatchChangeError.changed }
        }
        guard let copy = try storedPayment(id), !copy.checkAgainst.isEmpty else { throw LedgerError.notFound }
        guard let candidateID else {
            try withImportSave { copy.checkAgainst = [] }
            return []
        }
        guard copy.checkAgainst.contains(candidateID), candidateID != id,
              let candidate = try storedPayment(candidateID) else { throw LedgerError.notFound }
        let booking = Self.value(copy), other = Self.value(candidate)
        let conflicts = Self.importMergeConflicts(booking, other,
            evidence: ImportBookingEvidence(booking), otherEvidence: ImportBookingEvidence(other))
        guard conflicts.isEmpty else { throw LedgerError.importMatchConflict(conflicts) }
        let memberships = Set(copy.importIDs)
        guard memberships.isDisjoint(with: candidate.importIDs) else { throw LedgerError.importsSharePayment }
        guard let plan else { throw BatchChangeError.changed }
        try withImportSave(affectsAdmission: true) {
            if !candidate.hasMalformedBalanceEvidence { candidate.balanceEvidence += copy.balanceEvidence }
            candidate.keyImports.merge(copy.keyImports) { existing, incoming in existing + incoming }
            for payment in try fetch(FetchDescriptor<StoredPayment>()) where payment.id != id && !payment.checkAgainst.isEmpty {
                let sameImport = !memberships.isDisjoint(with: payment.importIDs)
                var seen = Set<String>()
                payment.checkAgainst = payment.checkAgainst.compactMap { old in
                    let target = old == id ? candidateID : old
                    guard target != payment.id, !(sameImport && target == candidateID), seen.insert(target).inserted
                    else { return nil }
                    return target
                }
            }
            try removeImportedPayments([id])
            try applySort(ids: plan.effects.sort.ids, results: plan.effects.sort.results, fresh: [],
                          token: plan.effects.token, saving: false)
        }
        return [id]
    }

    func mergePlan(_ id: String, keeping candidate: String, engine: AresiumEngine,
                   catalog: CategoryCatalog, today: String = LedgerExport.day(.now)) async throws -> ImportMergePlan {
        guard let mark = try importMarks().first(where: { $0.id == id }),
              let target = mark.candidates.first(where: { $0.id == candidate }) else { throw LedgerError.notFound }
        guard target.conflicts.isEmpty else { throw LedgerError.importMatchConflict(target.conflicts) }
        guard let copy = try storedPayment(id), let kept = try storedPayment(candidate),
              Set(copy.importIDs).isDisjoint(with: kept.importIDs) else { throw LedgerError.importsSharePayment }
        let token = batchObserver().token
        let sort = try await deletionSortChanges(excluding: [id], mergingInto: candidate,
                                                  engine: engine, catalog: catalog, today: today)
        guard token == batchObserver().token else { throw BatchChangeError.changed }
        let effects = try removalEffects(id: mark.record?.id ?? UUID(), token: token, deleted: [id], sort: sort)
        let admission = PaymentAdmission(try importRecords())
        let counted = try countedPayments().ids
        var retained = target.payment
        let wasCounted = counted.contains(candidate)
        retained.keyImports?.merge(mark.payment.keyImports ?? [:]) { $0 + $1 }
        var reactivation: ImportMergeReactivation?
        if !wasCounted, let membership = admission.membership(retained), admission.includes(membership) {
            if let category = sort.changedCategories[candidate] { retained.category = category }
            let removedLinks = sort.paybacks
            let relatedPaybacks = try allStoredPayments().flatMap { payer in
                (payer.paysBack ?? []).compactMap { link -> ImportPaybackRemoval? in
                    let other = payer.id == candidate ? link.payment : link.payment == candidate ? payer.id : nil
                    guard let other, other != id, counted.contains(other) else { return nil }
                    let pair = ImportPaybackRemoval(payer: payer.id, expense: link.payment)
                    return removedLinks.contains(pair) ? nil : pair
                }
            }
            reactivation = ImportMergeReactivation(payment: retained,
                joinedReceipt: try receipt(joinedTo: candidate), paybacks: relatedPaybacks,
                paidFromReceipts: try receipts().filter { $0.paidFrom == candidate },
                fixedCostMarks: try fixedCostMarks().filter { $0.anchor == candidate })
        }
        return ImportMergePlan(copyID: id, candidateID: candidate, effects: effects, reactivation: reactivation)
    }

    func deletionPlan(_ id: UUID, engine: AresiumEngine, catalog: CategoryCatalog,
                      today: String = LedgerExport.day(.now)) async throws -> ImportDeletionPlan {
        guard let record = try fetch(FetchDescriptor<StoredImport>(predicate: #Predicate { $0.id == id })).first
        else { throw LedgerError.importDeleted }
        let accountID = record.account
        let records = try importRecords()
        let admission = PaymentAdmission(records)
        let counted = try countedPayments().ids
        let token = batchObserver().token
        let stored = try fetch(FetchDescriptor<StoredPayment>())
        let members = stored.filter { $0.importIDs.contains(id) }
        let deletedPayments = members.filter { $0.importIDs.count == 1 }
        let deleted = Set(deletedPayments.map(\.id))
        let sort = try await deletionSortChanges(excluding: deleted, removingImport: id, engine: engine, catalog: catalog, today: today)
        guard token == batchObserver().token else { throw BatchChangeError.changed }
        let retained = members.filter { !deleted.contains($0.id) }
        let retainedCounted = Set(retained.compactMap { payment -> String? in
            guard let membership = admission.membership(Self.value(payment)),
                  admission.includes(membership, updating: id, leftOut: true) else { return nil }
            return payment.id
        })
        let retainedLeftOut = Set(retained.map(\.id)).subtracting(retainedCounted)
        let losesAccount = stored.filter { $0.account == accountID }.allSatisfy { deleted.contains($0.id) }
            && admission.records.values.filter { $0.account == accountID && $0.id != id }.allSatisfy(\.earlier)
        var plan = try removalEffects(id: id, token: token, deleted: deleted, sort: sort)
        plan.shared = retained.count
        plan.retainedCounted = retainedCounted
        plan.retainedLeftOut = retainedLeftOut
        plan.newlyLeftOut = retainedLeftOut.intersection(counted)
        plan.newlyLeftOutRows = retained.filter { plan.newlyLeftOut.contains($0.id) }.map(Self.value)
            .sorted { ($0.bookingDate, $0.id) < ($1.bookingDate, $1.id) }
        let home = try countedHome()
        if members.contains(where: { !home.counts($0.currency) }) {
            let holders = Set(retained.flatMap(\.importIDs)).subtracting([id])
            plan.retainedIn = records.filter { holders.contains($0.id) }
        }
        plan.losesTypedBalance = losesAccount ? try account(accountID)?.typedBalance != nil : false
        return plan
    }

    private func removalEffects(id: UUID, token: LedgerRevision, deleted: Set<String>,
                                sort: ImportSortPlan) throws -> ImportDeletionPlan {
        let stored = try allStoredPayments()
        let removed = stored.filter { deleted.contains($0.id) }
        let receipts = try receipts(), home = try countedHome()
        let paybacks = stored.reduce(0) { count, payment in
            count + (payment.paysBack ?? []).count { deleted.contains(payment.id) || deleted.contains($0.payment) }
        }
        return ImportDeletionPlan(id: id, token: token, deleted: deleted, shared: 0,
            categories: removed.count { $0.categorySource == .manual || $0.categorySource == .single || !$0.extraCategories.isEmpty },
            names: removed.count { $0.ownName != nil },
            joinedReceipts: receipts.count { $0.paymentID.map(deleted.contains) ?? false },
            declinedPayments: Set(receipts.flatMap { $0.declined.filter(deleted.contains) }).count,
            paidFromReferences: receipts.count { $0.paidFrom.map(deleted.contains) ?? false },
            paybacks: paybacks, fixedCostMarks: try fixedCostMarks().count { deleted.contains($0.anchor) },
            resorted: sort.changedCategories.count, resortedPaybacks: sort.paybacks,
            provisionalReceipts: receipts.count { $0.isIn(home) && ($0.paymentID.map(deleted.contains) ?? false) }, sort: sort)
    }

    func deleteImport(_ id: UUID, plan: ImportDeletionPlan) throws -> Set<String> {
        guard plan.id == id, plan.token == batchObserver().token else { throw BatchChangeError.changed }
        guard let record = try fetch(FetchDescriptor<StoredImport>(predicate: #Predicate { $0.id == id })).first
        else { throw LedgerError.importDeleted }
        let accountID = record.account
        let payments = try fetch(FetchDescriptor<StoredPayment>(predicate: #Predicate { $0.account == accountID }))
        let members = payments.filter { $0.importIDs.contains(id) }
        let deleted = Set(members.filter { $0.importIDs.count == 1 }.map(\.id))
        guard plan.deleted == deleted else { throw BatchChangeError.changed }
        try withImportSave(affectsAdmission: true) {
            for payment in members where !deleted.contains(payment.id) {
                let remainingKeys = payment.keyImports.compactMapValues { imports in
                    let remaining = imports.filter { $0 != id }
                    return remaining.isEmpty ? nil : remaining
                }
                if !payment.hasMalformedBalanceEvidence { payment.balanceEvidence.removeAll { $0.suppliers.contains(id) } }
                payment.keyImports = remainingKeys
                // Choose a supported primary key without changing the saved payment ID or original row.
                if remainingKeys[payment.key] == nil, let primary = remainingKeys.keys.min() { payment.key = primary }
            }
            let ordered = payments.sorted {
                ($0.bookingDate, $0.sequence, $0.id) < ($1.bookingDate, $1.sequence, $1.id)
            }
            var run: [String: (first: String, last: String)] = [:]
            func saveRun() {
                for (currency, days) in run {
                    modelContext.insert(StoredDeletionGap(DeletionGap(account: accountID, currency: currency,
                                                                     firstDay: days.first, lastDay: days.last)))
                }
                run.removeAll()
            }
            for payment in ordered {
                if deleted.contains(payment.id) {
                    let currency = CountedCurrency.code(payment.currency)
                    run[currency] = (run[currency]?.first ?? payment.bookingDate, payment.bookingDate)
                } else {
                    saveRun()
                }
            }
            saveRun()
            if let first = record.balanceBreakFirstDay, let last = record.balanceBreakLastDay {
                // The two days of a record are the euro's.
                modelContext.insert(StoredDeletionGap(DeletionGap(account: accountID, currency: HomeCurrency.euro.code,
                                                                 firstDay: first, lastDay: last)))
            }
            for window in record.decodedBalanceBreaks ?? [] {
                modelContext.insert(StoredDeletionGap(DeletionGap(account: accountID, currency: window.currency,
                                                                 firstDay: window.firstDay, lastDay: window.lastDay)))
            }
            try removeImportedPayments(deleted)
            modelContext.delete(record)
            if try fetch(FetchDescriptor<StoredDeletedImport>(predicate: #Predicate { $0.id == id })).isEmpty {
                modelContext.insert(StoredDeletedImport(id: id))
            }
            for work in try fetch(FetchDescriptor<StoredFollowUp>(predicate: #Predicate { $0.importID == id })) {
                modelContext.delete(work)
            }
            if payments.allSatisfy({ deleted.contains($0.id) }) {
                let remaining = try fetch(FetchDescriptor<StoredImport>(predicate: #Predicate { $0.account == accountID }))
                if remaining.allSatisfy(\.earlier) {
                    for earlier in remaining { modelContext.delete(earlier) }
                    for account in try fetch(FetchDescriptor<StoredAccount>(predicate: #Predicate { $0.id == accountID })) {
                        modelContext.delete(account)
                    }
                }
            }
            try applySort(ids: plan.sort.ids, results: plan.sort.results, fresh: [], token: plan.token, saving: false)
        }
        return deleted
    }

    private func removeImportedPayments(_ ids: Set<String>) throws {
        guard !ids.isEmpty else { return }
        for receipt in try fetch(FetchDescriptor<StoredReceipt>()) {
            if let id = receipt.paymentID, ids.contains(id) { receipt.paymentID = nil }
            if let id = receipt.paidFrom, ids.contains(id) { receipt.paidFrom = nil }
            if receipt.declined.contains(where: ids.contains) { receipt.declined.removeAll(where: ids.contains) }
        }
        for payment in try fetch(FetchDescriptor<StoredPayment>()) {
            if ids.contains(payment.id) {
                modelContext.delete(payment)
            } else {
                if payment.checkAgainst.contains(where: ids.contains) {
                    payment.checkAgainst.removeAll(where: ids.contains)
                }
                if let links = payment.paysBack, links.contains(where: { ids.contains($0.payment) }) {
                    let surviving = links.filter { !ids.contains($0.payment) }
                    payment.paysBack = surviving.isEmpty ? nil : surviving
                }
            }
        }
        for mark in try fetch(FetchDescriptor<StoredFixedCostExclusion>()) where ids.contains(mark.anchor) {
            modelContext.delete(mark)
        }
        for work in try fetch(FetchDescriptor<StoredFollowUp>()) where work.paymentIDs.contains(where: ids.contains) {
            work.paymentIDs.removeAll(where: ids.contains)
        }
    }

    private func withImportSave(affectsAdmission: Bool = false, _ change: () throws -> Void) throws {
        do {
            try change()
            if modelContext.hasChanges {
                try saveChanges()
                if affectsAdmission { importAdmissionRevision &+= 1 }
            }
        } catch {
            modelContext.rollback()
            throw error
        }
    }
}
