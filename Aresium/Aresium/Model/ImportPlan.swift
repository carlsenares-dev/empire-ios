import Foundation
import SwiftData

/// What importing a file would do to the store as it is now: an outcome for each of its bookings, and what the stored
/// payments hold afterwards. Making one changes nothing, so it can be shown before anything is saved. `PhoneLedger.add`
/// writes the payments from it and decides nothing itself.
nonisolated struct ImportPlan: Equatable, Sendable {
    /// How a booking was recognised as one the account already has.
    enum Match: Sendable { case key, evidence }
    /// What the file and the stored payment say differently. The payment keeps its own.
    enum Difference: CaseIterable, Sendable { case day, amount, currency }

    /// What a new payment gets besides what its booking says.
    struct Addition: Equatable, Sendable {
        /// The stored payments it may be a second copy of; with any, it is marked.
        var checkAgainst: [String] = []
        /// The imports that supply it: this one, after those that supplied its key to another payment before.
        let imports: [UUID]
        let bankBalance: String?
        let balanceEvidence: [ImportBalanceEvidence]
    }

    enum Outcome: Equatable, Sendable {
        case new(Addition)
        /// The account has it, as the stored payment with this id.
        case known(String, by: Match, differences: Set<Difference>)
        /// The file has the same booking before, in this row.
        case repeated(Int)
        /// Another account has it, and the person left it out.
        case leftOut
    }

    struct Row: Equatable, Sendable {
        /// `LedgerPayment.key`.
        let key: String
        let outcome: Outcome
    }

    /// Where a stored payment's keys and balances come from, once the file is in.
    struct Provenance: Equatable, Sendable {
        var keyImports: [String: [UUID]]
        /// nil: stored in a way that can't be read, and left alone.
        var balanceEvidence: [ImportBalanceEvidence]?

        init(_ payment: StoredPayment) {
            keyImports = payment.keyImports
            balanceEvidence = payment.hasMalformedBalanceEvidence ? nil : payment.balanceEvidence
        }
    }

    /// One for each of the file's bookings, in its order.
    let rows: [Row]
    /// The stored payments that change, by id. Nothing else about them does.
    let changes: [String: Provenance]
    /// New payments for which the account already has one of that day and amount in another currency.
    let sameDayOtherCurrency: Int
    /// How many of the new payments are on days the account had already imported (`PhoneLedger.fit`); nil: not counted.
    var newOnImportedDays: Int?
    var newCount: Int { rows.count { if case .new = $0.outcome { true } else { false } } }
    /// Already in the store, or twice in the file.
    var alreadyCount: Int { rows.count { if case .known = $0.outcome { true } else { $0.isRepeated } } }
    var markedCount: Int { rows.count { if case let .new(addition) = $0.outcome { !addition.checkAgainst.isEmpty } else { false } } }
    /// Payments found by their key whose stored currency is another one than this file's.
    var keptOtherCurrency: Int { keyMatches(with: [.currency]) }
    /// Payments found by their key whose stored day or amount is another one than this file's.
    var changedAmount: Int { keyMatches(with: [.day, .amount]) }

    private func keyMatches(with any: Set<Difference>) -> Int {
        rows.count { if case let .known(_, .key, differences) = $0.outcome { !differences.isDisjoint(with: any) } else { false } }
    }
}

extension PhoneLedger {
    /// What `add` does with this file. `stored`: all payments of the account; they are only read. `out`: rows that stay out, by
    /// their index.
    func plan(_ file: BankFile, attemptID: UUID, among stored: [StoredPayment], in account: String,
              leavingOut out: Set<Int> = []) throws -> ImportPlan {
        let rows = file.transactions.map { txn in
            (key: LedgerPayment.key(account: account, source: file.source, externalId: txn.externalId), txn: txn)
        }
        var rowOfKey: [String: Int] = [:]
        for index in rows.indices where rowOfKey[rows[index].key] == nil { rowOfKey[rows[index].key] = index }
        let firstRows = rows.indices.filter { rowOfKey[rows[$0].key] == $0 && !out.contains($0) }
        let found = try matches(of: rows, first: firstRows, in: file, among: stored, of: account)

        // What each payment holds afterwards, worked out on copies.
        var changes = Changes()
        var movedEvidence: [Int: [ImportBalanceEvidence]] = [:]
        let collisions = found.collisions.sorted { $0.key < $1.key }
        for (index, collision) in collisions {
            let suppliers = Set(collision.imports)
            if let evidence = changes[collision.payment].balanceEvidence {
                movedEvidence[index] = evidence.filter { Set($0.suppliers).isSubset(of: suppliers) }
                changes[collision.payment].balanceEvidence = evidence.filter { !Set($0.suppliers).isSubset(of: suppliers) }
            }
            changes[collision.payment].keyImports.removeValue(forKey: rows[index].key)
        }
        // Once every key has moved: a balance that several keys' imports supplied together stays where it is.
        if !collisions.isEmpty {
            let counting = Set(try fetch(FetchDescriptor<StoredImport>(predicate: #Predicate { !$0.isLeftOut })).map(\.id))
            for (_, collision) in collisions { Self.keepOwnSuppliers(of: &changes[collision.payment], counting: counting) }
        }

        let bank = file.source == "bank"
        let byKey = Dictionary(grouping: rows, by: \.key)
        var planned: [ImportPlan.Row] = []
        for (index, (key, txn)) in rows.enumerated() {
            if let first = rowOfKey[key], first != index {
                planned.append(.init(key: key, outcome: .repeated(first)))
                continue
            }
            guard !out.contains(index) else {
                planned.append(.init(key: key, outcome: .leftOut))
                continue
            }
            let existing = found.matched[index]
            let observed = bank ? Self.balances(in: byKey[key, default: []].map(\.txn), day: existing?.payment.bookingDate ?? txn.day,
                                                amount: existing?.payment.amount ?? txn.amount,
                                                currency: existing?.payment.currency ?? txn.currency,
                                                format: file.format, supplier: attemptID) : []
            var seen = Set<ImportBalanceEvidence>()
            let evidence = ((movedEvidence[index] ?? []) + observed).filter { seen.insert($0).inserted }
            let imports = (found.collisions[index]?.imports ?? []) + [attemptID]
            if let (payment, match) = existing {
                changes[payment].balanceEvidence?.append(contentsOf: evidence)
                changes[payment].keyImports[key, default: []].append(contentsOf: imports)
                planned.append(.init(key: key, outcome: .known(payment.id, by: match, differences: Self.differences(txn, payment))))
            } else {
                let bankBalance = bank ? ImportBookingEvidence.bankGivenBalance(txn.balance, raw: txn.raw, format: file.format) : nil
                planned.append(.init(key: key, outcome: .new(.init(checkAgainst: found.checks[index] ?? [], imports: imports,
                                                                   bankBalance: bankBalance, balanceEvidence: evidence))))
            }
        }
        let new = firstRows.filter { found.matched[$0] == nil }.map { rows[$0].txn }
        return ImportPlan(rows: planned, changes: changes.byID, sameDayOtherCurrency: Self.countInOtherCurrency(new, stored: stored))
    }

    /// The stored payments a plan changes, each as it is stored until something about it is set.
    nonisolated private struct Changes {
        private(set) var byID: [String: ImportPlan.Provenance] = [:]

        subscript(payment: StoredPayment) -> ImportPlan.Provenance {
            get { byID[payment.id] ?? ImportPlan.Provenance(payment) }
            set { byID[payment.id] = newValue }
        }
    }

    /// What the file's rows are in the store, by their index.
    nonisolated private struct Matches {
        var matched: [Int: (payment: StoredPayment, match: ImportPlan.Match)] = [:]
        /// Rows whose key belongs to a payment another row takes, with the imports that supplied the key. The payment gives
        /// the key up.
        var collisions: [Int: (payment: StoredPayment, imports: [UUID])] = [:]
        /// The payments a row may be a second copy of.
        var checks: [Int: [String]] = [:]
    }

    /// `firstRows`: the rows without those whose key an earlier one has, and without those left out.
    private func matches(of rows: [(key: String, txn: BankTxn)], first firstRows: [Int], in file: BankFile,
                         among stored: [StoredPayment], of account: String) throws -> Matches {
        var found = Matches()
        let canonical = Dictionary(uniqueKeysWithValues: stored.map { ($0.key, $0) })
        var aliases: [String: (payment: StoredPayment, imports: [UUID])] = [:]
        for payment in stored {
            for (key, imports) in payment.keyImports where key != payment.key {
                aliases[key] = (payment, imports)
            }
        }

        // Every canonical row reserves its payment before an alternate key can take it.
        var taken = Set<String>()
        for index in firstRows {
            guard let payment = canonical[rows[index].key] else { continue }
            found.matched[index] = (payment, .key)
            taken.insert(payment.id)
        }
        for index in firstRows where found.matched[index] == nil {
            guard let alias = aliases[rows[index].key] else { continue }
            if taken.insert(alias.payment.id).inserted {
                found.matched[index] = (alias.payment, .key)
            } else {
                found.collisions[index] = alias
            }
        }
        // A payment is only separated when every row for one of its keys is in its currency. Otherwise the row in the
        // other currency would keep the payment, or become a second one, and the booking could count twice.
        let separated = Set(found.collisions.values.map(\.payment.id))
        for row in rows {
            guard let payment = canonical[row.key] ?? aliases[row.key]?.payment, separated.contains(payment.id),
                  !Self.sameCurrency(row.txn.currency, payment.currency) else { continue }
            throw LedgerError.importDisagrees
        }

        guard file.source == "bank" else { return found }
        var originals = OriginalRows()
        var otherFormats: Set<UUID>?
        var groups: [BankBookingGroup: [Int]] = [:]
        for index in firstRows where found.matched[index] == nil {
            let txn = rows[index].txn
            if let group = BankBookingGroup(day: txn.day, amount: txn.amount, currency: txn.currency, rounding: .ownDecimals) {
                groups[group, default: []].append(index)
            }
        }
        let candidates = Dictionary(grouping: stored.filter { $0.source == "bank" && !taken.contains($0.id) }) {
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
            let inherited = indices.map { Set(found.collisions[$0]?.imports ?? []) }
            // A repaired row and a candidate already seen separately in an earlier file cannot represent one payment.
            func canPair(_ row: Int, _ candidate: Int) -> Bool {
                inherited[row].isDisjoint(with: memberships[candidate])
            }
            let pairs = ImportGroupMatch.pairs(rows: evidence, candidates: details, canPair: canPair)
            for (row, candidate) in pairs { found.matched[indices[row]] = (available[candidate], .evidence) }
            let used = Set(pairs.values)
            var remaining = available.indices.filter { !used.contains($0) }.sorted { left, right in
                let a = available[left], b = available[right]
                if a.sequence == b.sequence { return a.id < b.id }
                return a.sequence < b.sequence
            }
            // A row the account has word for word is the same booking, also when other columns were read as its name and text.
            let open = indices.indices.filter { pairs[$0] == nil }
            if !open.isEmpty, !remaining.isEmpty {
                var alike: [String: [Int]] = [:]
                for candidate in remaining {
                    if let text = originals.text(of: available[candidate].raw) { alike[text, default: []].append(candidate) }
                }
                for row in open {
                    let txn = rows[indices[row]].txn
                    guard let text = originals.text(of: txn.raw), let place = alike[text]?.firstIndex(where: {
                        canPair(row, $0) && BankTxn.sameAmount(available[$0].amount, txn.amount)
                    }), let candidate = alike[text]?.remove(at: place) else { continue }
                    found.matched[indices[row]] = (available[candidate], .evidence)
                    remaining.removeAll { $0 == candidate }
                }
            }
            // Another format can write a booking in other words, or without a name: what only its files brought is the same one.
            let left = indices.indices.filter { found.matched[indices[$0]] == nil }
            if !left.isEmpty, !remaining.isEmpty {
                let others = try otherFormats ?? importsOfOtherFormats(than: file, in: account, among: stored)
                otherFormats = others
                let theirs = remaining.filter { !memberships[$0].isEmpty && memberships[$0].isSubset(of: others) }
                func isSame(_ row: Int, _ candidate: Int) -> Bool {
                    canPair(row, candidate) && BankTxn.sameAmount(available[candidate].amount, rows[indices[row]].txn.amount)
                }
                let pairs = ImportGroupMatch.asManyPairs(of: left, with: theirs, canPair: isSame) { !evidence[$0].contradicts(details[$1]) }
                for (row, candidate) in pairs { found.matched[indices[row]] = (available[candidate], .evidence) }
                let used = Set(pairs.values)
                remaining.removeAll { used.contains($0) }
            }
            if !remaining.isEmpty {
                for (row, index) in indices.enumerated() where found.matched[index] == nil {
                    found.checks[index] = remaining.filter { canPair(row, $0) }.map { available[$0].id }
                }
            }
        }
        return found
    }

    /// The balances the file's rows for one key lend a payment of this day, amount and currency.
    private static func balances(in rows: [BankTxn], day: String, amount: String, currency: String, format: String,
                                 supplier: UUID) -> [ImportBalanceEvidence] {
        let booked = BankBookingGroup(day: day, amount: amount, currency: currency, rounding: .hundredths)
        return rows.compactMap { row -> ImportBalanceEvidence? in
            if row.balanceChecked == true, ImportBookingEvidence.hasStatementShape(row.raw),
               let balance = row.balance, let cents = ImportBalanceEvidence.exactCents(balance) {
                guard let booked, BankBookingGroup(day: row.day, amount: row.amount, currency: row.currency,
                                                   rounding: .hundredths) == booked,
                      decimal(row.amount) == decimal(amount) else { return nil }
                return ImportBalanceEvidence(cents: cents, suppliers: [supplier], calculated: true)
            }
            guard sameCurrency(row.currency, currency) else { return nil }
            let given = ImportBookingEvidence.bankGivenBalance(row.balance, raw: row.raw, format: format)
            return ImportBalanceEvidence.legacy(given, suppliers: [supplier])
        }
    }

    private static func differences(_ row: BankTxn, _ payment: StoredPayment) -> Set<ImportPlan.Difference> {
        var differences = Set<ImportPlan.Difference>()
        if row.day != String(payment.bookingDate.prefix(10)) { differences.insert(.day) }
        if decimal(row.amount) != decimal(payment.amount) { differences.insert(.amount) }
        if !sameCurrency(row.currency, payment.currency) { differences.insert(.currency) }
        return differences
    }

    private static func sameCurrency(_ one: String, _ other: String) -> Bool {
        CountedCurrency.code(one) == CountedCurrency.code(other)
    }

    private static func decimal(_ amount: String) -> Decimal? {
        Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Cuts the suppliers of a payment's balances to the imports it still has, while every supplier counts. With one of them
    /// left out the balance was withheld, and naming only the others would bring it back: it goes. So does a balance
    /// without a supplier left.
    private static func keepOwnSuppliers(of held: inout ImportPlan.Provenance, counting: Set<UUID>) {
        let imports = Set(held.keyImports.values.joined())
        var seen = Set<ImportBalanceEvidence>()
        held.balanceEvidence = held.balanceEvidence?.compactMap { evidence -> ImportBalanceEvidence? in
            let suppliers = evidence.suppliers.filter(imports.contains)
            guard suppliers.count == evidence.suppliers.count || counting.isSuperset(of: evidence.suppliers) else { return nil }
            let cut = ImportBalanceEvidence(cents: evidence.cents, suppliers: suppliers, calculated: evidence.calculated)
            return !suppliers.isEmpty && seen.insert(cut).inserted ? cut : nil
        }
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
}
