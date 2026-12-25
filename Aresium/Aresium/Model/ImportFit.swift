import Foundation

// Whether a file fits the payments its account already has. Columns read another way, or the wrong account, show in what
// saving it would do: known rows would get other days or amounts, or days the account already has would fill with payments
// it never had. Then the person decides first; nothing is chosen for them, and nothing is written. A known file, a longer
// period, late bookings and a few changed rows don't stop.

/// Why a file waits for the person though it can be read: it doesn't fit what its account has.
nonisolated struct ImportStop: Equatable, Sendable {
    /// A row of the file that the store has too, with another day or amount.
    struct Reread: Equatable, Sendable {
        struct Value: Equatable, Sendable {
            let day: String
            let amount: String
            let currency: String
        }

        /// Who it is about, as the file has it now.
        let title: String
        let file: Value
        let stored: Value
    }

    /// Rows of the file that were stored before, read differently.
    struct ReadDifferently: Equatable, Sendable {
        let rows: [Reread]
        /// The imports they came with.
        let earlier: StoredConflict
        /// They can't be other payments that only look the same: importing them would count them twice.
        let isCertain: Bool
    }

    /// Rows on days the account has from earlier imports.
    struct KnownDays: Equatable, Sendable {
        /// Those the account doesn't have,
        let missing: Int
        /// of all on these days.
        let rows: Int
    }

    let readDifferently: ReadDifferently?
    let knownDays: KnownDays?

    /// The person can import the file all the same.
    var allowsImport: Bool { readDifferently?.isCertain != true }
    /// What the window says about the days: nothing when the rows read differently are all that is missing there.
    var toldDays: KnownDays? { knownDays.flatMap { $0.missing > readDifferently?.rows.count ?? 0 ? $0 : nil } }
}

/// What the files of a table were read with before, where the confirmed columns read it another way. A line in the window: on
/// days the account doesn't have yet nothing else shows it.
nonisolated enum EarlierReading: Equatable, Sendable {
    /// A column, by its heading.
    case date(String), amount(String), name(String), text(String), currency(String)
    /// Two columns, for money out and in.
    case amounts(out: String, in: String)
    case dateFormat(String)
    case numberFormat(String)
    /// Money in and out by another sign.
    case direction
    case otherwise
}

nonisolated extension CsvLayout {
    /// The most telling thing the earlier layout of the same table read another way; nil: the payments read the same. Its
    /// name, the spelling of its headings and what it notes for the engine say nothing about that.
    func difference(from earlier: CsvLayout) -> EarlierReading? {
        let now = columns, old = earlier.columns
        func heading(_ column: Int?) -> String? {
            guard let column else { return nil }
            let heading = earlier.header.indices.contains(column) ? earlier.header[column].trimmingCharacters(in: .whitespaces) : ""
            return heading.isEmpty ? AppLanguage.current.string("Column \(column + 1)") : heading
        }
        func named(_ column: Int?, _ reading: (String) -> EarlierReading) -> EarlierReading { heading(column).map(reading) ?? .otherwise }

        if now.date != old.date { return named(old.date, EarlierReading.date) }
        if dateFormat != earlier.dateFormat { return .dateFormat(earlier.dateFormat) }
        if now.amount != old.amount || now.debit != old.debit || now.credit != old.credit {
            if old.amount == nil, let out = heading(old.debit), let `in` = heading(old.credit) { return .amounts(out: out, in: `in`) }
            return named(old.amount, EarlierReading.amount)
        }
        if now.sign != old.sign || (invertSign ?? false) != (earlier.invertSign ?? false) { return .direction }
        if numberFormat != earlier.numberFormat { return .numberFormat(earlier.numberFormat) }
        if now.fees ?? [] != old.fees ?? [] || now.addAmounts ?? [] != old.addAmounts ?? [] { return .otherwise }
        if now.counterparty ?? [] != old.counterparty ?? [] || now.payer != old.payer || now.payee != old.payee {
            return named(old.counterparty?.first ?? old.payee ?? old.payer, EarlierReading.name)
        }
        if now.text ?? [] != old.text ?? [] { return named(old.text?.first, EarlierReading.text) }
        if now.currency != old.currency { return named(old.currency, EarlierReading.currency) }
        return nil
    }
}

extension PhoneLedger {
    /// How the saved columns read the file's table, where the confirmed ones read it another way and payments of earlier
    /// files of the table are still there.
    func earlierReading(than read: ReadFile) throws -> EarlierReading? {
        guard let confirmed = read.choice.layout, let saved = try savedLayout(like: confirmed),
              let difference = confirmed.difference(from: saved) else { return nil }
        let payments = try bankPayments()
        let isThere = try importTables(of: importRecords().filter { payments[$0.account] != nil }, payments: payments).contains { record, tables in
            tables.contain(confirmed) && payments[record.account]?.contains { $0.importIDs.contains(record.id) } == true
        }
        return isThere ? difference : nil
    }

    /// Whether a bank's file would fill days the account had already imported with payments it doesn't have, and how many of
    /// its new payments are on such days. `plan`: what it would do there.
    func fit(_ read: ReadFile, plan: ImportPlan, among stored: [StoredPayment]) throws
        -> (knownDays: ImportStop.KnownDays?, newOnImportedDays: Int) {
        let file = read.file.transactions
        let spans = Self.coveredSpans(of: stored, earlier: try earlierImports())
        let onKnownDays = file.indices.filter { index in
            !plan.rows[index].isRepeated && plan.rows[index].outcome != .leftOut && spans.contains { $0.contains(file[index].day) }
        }
        let had = plan.rowsHad(of: file, among: stored)
        let missing = onKnownDays.count { had[$0] == nil }
        // Fewer are late bookings, or rows the bank wrote anew.
        let knownDays = missing >= 3 && 2 * missing > onKnownDays.count
            ? ImportStop.KnownDays(missing: missing, rows: onKnownDays.count) : nil
        return (knownDays, onKnownDays.count { plan.rows[$0].isNew })
    }

    /// The table rows of a file that the account has word for word, with another day or amount. Of several alike in the
    /// store one that agrees is enough.
    func readDifferently(_ file: [BankTxn], plan: ImportPlan, among stored: [StoredPayment]) throws
        -> ImportStop.ReadDifferently? {
        var originals = OriginalRows()
        var open: [String: [Int]] = [:]
        for index in file.indices where !plan.rows[index].isRepeated && !plan.rows[index].agreesByKey {
            if let text = originals.text(of: file[index].raw) { open[text, default: []].append(index) }
        }
        guard !open.isEmpty else { return nil }
        var alike: [String: [StoredPayment]] = [:]
        for payment in stored {
            if let text = originals.text(of: payment.raw), open[text] != nil { alike[text, default: []].append(payment) }
        }
        var pairs: [(index: Int, payment: StoredPayment)] = [], imports = Set<UUID>()
        for (text, payments) in alike {
            let payments = payments.sorted { $0.sequence < $1.sequence }
            // One to one: more rows alike than the account has are payments it never had.
            for (index, payment) in zip(open[text] ?? [], payments) {
                let row = file[index]
                guard !payments.contains(where: { $0.bookingDate.prefix(10) == row.day && BankTxn.sameAmount($0.amount, row.amount) })
                else { continue }
                pairs.append((index, payment))
                imports.formUnion(payments.flatMap(\.importIDs))
            }
        }
        guard !pairs.isEmpty else { return nil }
        let haveReference = pairs.contains { file[$0.index].hasBankReference || BankTxn.isBankReference($0.payment.externalId) }
        pairs.sort { $0.index < $1.index }
        let rows = pairs.map { index, payment in
            let row = file[index]
            return ImportStop.Reread(title: row.counterparty ?? row.description,
                                     file: .init(day: row.day, amount: row.amount, currency: row.currency),
                                     stored: .init(day: String(payment.bookingDate.prefix(10)), amount: payment.amount,
                                                   currency: payment.currency))
        }
        return ImportStop.ReadDifferently(rows: rows, earlier: try conflict(with: imports),
                                          isCertain: pairs.count >= 3 || haveReference)
    }
}

nonisolated extension ImportPlan.Row {
    var isRepeated: Bool { if case .repeated = outcome { true } else { false } }
    var isNew: Bool { if case .new = outcome { true } else { false } }

    /// The account has it under its own key, with this day and amount.
    var agreesByKey: Bool {
        if case let .known(_, .key, differences) = outcome { differences.isDisjoint(with: [.day, .amount]) } else { false }
    }
}

nonisolated extension ImportPlan {
    /// The rows the account has, by their index, each with its payment's id: those found with their day and amount and, one to
    /// one, those for which a payment of the same day, amount and currency is left that no other row is. `stored`: the
    /// account's payments.
    func rowsHad(of file: [BankTxn], among stored: [StoredPayment]) -> [Int: String] {
        var had: [Int: String] = [:], taken = Set<String>(), open: [Int] = []
        for (index, row) in rows.enumerated() {
            switch row.outcome {
            case let .known(id, match, differences):
                taken.insert(id)
                if match == .evidence || differences.isDisjoint(with: [.day, .amount]) { had[index] = id }
            case .new: open.append(index)
            case .repeated, .leftOut: break
            }
        }
        let days = Set(open.map { file[$0].day })
        var left: [BankBookingGroup: [String]] = [:]
        for payment in stored where payment.source == "bank" && days.contains(String(payment.bookingDate.prefix(10)))
            && !taken.contains(payment.id) {
            guard let group = BankBookingGroup(day: payment.bookingDate, amount: payment.amount, currency: payment.currency,
                                               rounding: .ownDecimals) else { continue }
            left[group, default: []].append(payment.id)
        }
        for index in open {
            let row = file[index]
            guard let group = BankBookingGroup(day: row.day, amount: row.amount, currency: row.currency, rounding: .ownDecimals),
                  let id = left[group]?.popLast() else { continue }
            had[index] = id
        }
        return had
    }
}

nonisolated extension BankTxn {
    /// Its id is the bank's own reference.
    var hasBankReference: Bool { Self.isBankReference(externalId) }

    /// The engine makes any other id from the row, as 24 hexadecimal digits.
    static func isBankReference(_ id: String) -> Bool {
        id.count != 24 || !id.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) }
    }
}
