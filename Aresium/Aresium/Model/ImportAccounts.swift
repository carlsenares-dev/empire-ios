import Foundation
import SwiftData

// Whose payments a file holds. By itself a file says its kind: its account number, its bank or its columns (`AccountKey`).
// Every import keeps its file's kind beside the account it went to, so the next file of that kind goes there too. Where
// several accounts took one kind, the person says which. No payment ever moves to another account.

/// The person's answer for a file without an account number.
nonisolated enum AccountPick: Equatable, Sendable {
    /// A stored account, by its id.
    case stored(String)
    /// A new one with this name.
    case new(String)
}

/// The window's line about the account: which one the file goes to, and those it could go to instead.
nonisolated struct AccountQuestion: Equatable, Sendable {
    struct Choice: Equatable, Identifiable, Sendable {
        let id: String
        let name: String
        /// Its last booked day, `YYYY-MM-DD`; nil: it has no payments.
        let lastDay: String?
    }

    enum Problem: Equatable, Sendable { case noName, nameTaken }

    /// Every account of a bank, the one booked last first.
    let choices: [Choice]
    /// The person's pick, or what is proposed; nil: the person has to say.
    let chosen: AccountPick?
    /// How the chosen one is called.
    let name: String?
    /// A name for a new account that no other one has.
    let newName: String
    /// Why the chosen name can't be used.
    var problem: Problem?
}

/// Where a file's payments would go, and the line about it.
nonisolated struct FileAccount: Equatable, Sendable {
    /// nil: the line has no usable answer yet.
    let account: LedgerAccount?
    /// Saving makes it.
    var isNew = false
    var question: AccountQuestion?
}

extension PhoneLedger {
    /// The account of a file with these answers. Nothing is written; a new account's record comes with its first import.
    func account(for read: ReadFile, among accounts: BankAccounts) throws -> FileAccount {
        guard read.file.source == "bank" else { return FileAccount(account: read.account) }
        let candidates = try candidates(for: read, among: accounts)
        let isOpen = read.account.iban == nil && (["GBP", "USD"].contains(read.home.code) || read.choice.goesTo != nil)
        guard isOpen || candidates.count > 1, !read.file.transactions.isEmpty else {
            // Nobody sees where it goes.
            if let account = candidates.first { return FileAccount(account: Self.merged(account, with: read.account)) }
            let stored = try self.accounts()
            return FileAccount(account: newAccount(for: read, name: Self.freeName(like: read.account.name, among: stored), among: stored), isNew: true)
        }
        // A picked account that is gone is none.
        let picked = read.choice.goesTo.flatMap { pick -> AccountPick? in
            if case let .stored(id) = pick, !accounts.all.contains(where: { $0.id == id }) { nil } else { pick }
        }
        return try accountLine(for: read, chosen: picked ?? proposal(for: read, among: candidates, of: accounts), of: accounts)
    }

    /// The line about the stored account a file goes to, for a window that asks something else about it; nil for a file that
    /// shows its account number.
    func accountQuestion(for read: ReadFile, going account: LedgerAccount, among accounts: BankAccounts) throws -> AccountQuestion? {
        guard read.account.iban == nil else { return nil }
        return try accountLine(for: read, chosen: .stored(account.id), of: accounts).question
    }

    func accountLine(for read: ReadFile, chosen: AccountPick?, of accounts: BankAccounts) throws -> FileAccount {
        let stored = try self.accounts()
        func question(_ name: String?, _ problem: AccountQuestion.Problem? = nil) -> AccountQuestion {
            AccountQuestion(choices: accounts.choices, chosen: chosen, name: name, newName: Self.freeName(like: read.account.name, among: stored),
                            problem: problem)
        }
        switch chosen {
        case let .stored(id):
            let account = accounts.all.first { $0.id == id }.map { Self.merged($0, with: read.account) }
            return FileAccount(account: account, question: question(account?.name))
        case let .new(name):
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let problem: AccountQuestion.Problem? = name.isEmpty ? .noName : Self.isTaken(name, among: stored) ? .nameTaken : nil
            return FileAccount(account: problem == nil ? newAccount(for: read, name: name, among: stored) : nil, isNew: true,
                               question: question(name, problem))
        case nil: return FileAccount(account: nil, question: question(nil))
        }
    }

    /// The file's kind is its id. Where that is taken it gets one of its own, the same however often this attempt is read.
    private func newAccount(for read: ReadFile, name: String, among stored: [LedgerAccount]) -> LedgerAccount {
        let id = stored.contains { $0.id == read.account.id } ? "acct:" + read.attemptID.uuidString : read.account.id
        return LedgerAccount(id: id, name: name, iban: read.account.iban, bank: read.account.bank, currency: read.account.currency)
    }

    /// The accounts of banks, with their payments from banks' files.
    nonisolated struct BankAccounts {
        let all: [LedgerAccount]
        let payments: [String: [StoredPayment]]

        /// The one booked last first.
        var choices: [AccountQuestion.Choice] {
            all.map { account in
                .init(id: account.id, name: account.name, lastDay: payments[account.id]?.map { String($0.bookingDate.prefix(10)) }.max())
            }.sorted { ($1.lastDay ?? "", $0.name, $0.id) < ($0.lastDay ?? "", $1.name, $1.id) }
        }
    }

    func bankAccounts() throws -> BankAccounts {
        let payments = try bankPayments()
        return BankAccounts(all: try accounts().filter { payments[$0.id] != nil || $0.id != "paypal" }, payments: payments)
    }

    /// The payments from banks' files, by account, in the order they came in: which of two equal ones a row is stays the same.
    func bankPayments() throws -> [String: [StoredPayment]] {
        Dictionary(grouping: try fetch(FetchDescriptor<StoredPayment>(sortBy: [SortDescriptor(\.sequence)])).filter { $0.source == "bank" }, by: \.account)
    }

    /// The accounts a file can belong to by its kind: the one whose id that is, and those that took a file of it. A file
    /// without a number belongs to those that took one of its tables, too: the same table can be another kind when its columns
    /// were changed. Not where that file showed a number, or came from another bank the engine recognises.
    private func candidates(for read: ReadFile, among accounts: BankAccounts) throws -> [LedgerAccount] {
        func isBank(_ kind: String) -> Bool { kind.hasPrefix("bank:") }
        let own = read.account.id, kind = Self.kindKey(own), ids = Set(accounts.all.map(\.id))
        let tables = Set((read.file.tables ?? read.file.layout.map { [FileTable($0)] } ?? []).map(Self.tableKey))
        let headings = Set(read.file.transactions.compactMap { Self.headings(of: $0.raw) }.map(ImportTables.key))
        let took = try importTables(of: importRecords().filter { ids.contains($0.account) }, payments: accounts.payments).filter { record, known in
            // From before the kind was kept, a file always went to the account of its kind.
            let its = record.fileAccount ?? record.account
            if let kind, Self.kindKey(its) == kind { return true }
            guard read.account.iban == nil, !its.hasPrefix("iban:"), !isBank(its) || !isBank(own) else { return false }
            return known.contain(tables, headings: headings)
        }
        let found = Set(took.map(\.record.account))
        return accounts.all.filter { found.contains($0.id) || kind != nil && Self.kindKey($0.id) == kind }
    }

    /// How a file's kind compares: a number without its spaces, a table however its headings are spelled. Nil for a table
    /// of which only the separator is known, which tells nothing apart.
    static func kindKey(_ kind: String) -> String? {
        if kind.hasPrefix(AccountKey.layoutPrefix) { return table(ofAccount: kind).map { AccountKey.layoutPrefix + tableKey($0) } }
        return kind.hasPrefix("iban:") ? kind.uppercased().filter { !$0.isWhitespace } : kind
    }

    /// What is chosen until the person picks: the one account the file can belong to; a new one for the store's first. Nothing
    /// where a new kind meets other accounts, or where the account should have the file's payments and has none of them.
    private func proposal(for read: ReadFile, among candidates: [LedgerAccount], of accounts: BankAccounts) throws -> AccountPick? {
        guard let candidate = candidates.first else {
            let isFirst = accounts.all.isEmpty || !["GBP", "USD"].contains(read.home.code)
            return isFirst ? .new(Self.freeName(like: read.account.name, among: try self.accounts())) : nil
        }
        guard candidates.count == 1 else { return nil }
        let stored = accounts.payments[candidate.id] ?? []
        let spans = Self.coveredSpans(of: stored, earlier: try earlierImports())
        guard read.file.transactions.allSatisfy({ row in spans.contains { $0.contains(row.day) } }) else { return .stored(candidate.id) }
        let plan = try? plan(read.file, attemptID: read.attemptID, among: stored, in: candidate.id)
        return plan?.rowsHad(of: read.file.transactions, among: stored).isEmpty == false ? .stored(candidate.id) : nil
    }

    /// A stored account with what the file says about it besides.
    static func merged(_ account: LedgerAccount, with named: LedgerAccount) -> LedgerAccount {
        LedgerAccount(id: account.id, name: account.name, iban: account.iban ?? named.iban, bank: account.bank ?? named.bank,
                      currency: named.currency)
    }

    /// The table a kind is made of; nil for another kind, and for the id that all tables without headings shared before their
    /// columns were counted in it.
    private static func table(ofAccount id: String) -> FileTable? {
        guard id.hasPrefix(AccountKey.layoutPrefix) else { return nil }
        let parts = id.dropFirst(AccountKey.layoutPrefix.count).split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        if parts.count == 2, parts[1].hasPrefix("#"), let columns = Int(parts[1].dropFirst()) {
            return FileTable(header: [], separator: parts[0], columns: columns)
        }
        let table = FileTable(header: Array(parts.dropFirst()), separator: parts[0])
        return table.header.contains { !headingKey($0).isEmpty } ? table : nil
    }

    /// What is known of the tables these imports were read from: what each one keeps; for one from before that was kept, what
    /// its account's id is made of, or the original rows of its payments. `payments`: by account.
    func importTables(of records: [LedgerImport], payments: [String: [StoredPayment]]) throws
        -> [(record: LedgerImport, tables: ImportTables)] {
        func known(_ record: LedgerImport) -> ImportTables? {
            ImportTables(kept: record) ?? Self.table(ofAccount: record.account).map { ImportTables(tables: [$0]) }
        }
        let told = rowTables(of: records.filter { known($0) == nil }, payments: payments)
        return records.map { ($0, known($0) ?? told[$0.id] ?? ImportTables(isCertain: false)) }
    }

    /// What the original rows of their payments say about the files of these imports.
    private func rowTables(of records: [LedgerImport], payments: [String: [StoredPayment]]) -> [UUID: ImportTables] {
        // A payment's original row is from the import that brought it first.
        var rows: [UUID: [Data]] = [:], told: [UUID: ImportTables] = [:]
        let originals = OriginalRows()
        for account in Set(records.map(\.account)) {
            for payment in payments[account] ?? [] {
                guard let first = payment.keyImports[payment.key]?.first else { continue }
                rows[first, default: []].append(payment.raw)
            }
        }
        for record in records {
            let own = rows[record.id] ?? []
            var tables = ImportTables(isCertain: !own.isEmpty && (record.earlier || own.count == record.newCount))
            for row in own {
                let raw = originals.fields(of: row).map { JSONValue.object($0.mapValues(JSONValue.string)) }
                    ?? (try? JSONDecoder().decode(JSONValue.self, from: row))
                if let headings = Self.headings(of: raw) { tables.rowHeadings.insert(headings) }
                else if ImportBookingEvidence.hasStatementShape(raw) { tables.hasStatement = true }
                else { tables.isCertain = false }
            }
            told[record.id] = tables
        }
        return told
    }

    /// The imports of an account that are for certain of one format, and not of this file's. A format is a statement (CAMT, MT940) or
    /// a table, whichever number or bank the file shows. An import from before its tables were kept could be a ZIP of several files:
    /// all its payments' original rows have to say it, as the account's id is only one file's. `stored`: the account's payments.
    func importsOfOtherFormats(than file: BankFile, in account: String, among stored: [StoredPayment]) throws -> Set<UUID> {
        guard let tables = file.knownTables else { return [] }
        let own = ImportTables(tables: tables, rowHeadings: Set(file.transactions.compactMap { Self.headings(of: $0.raw) }), hasStatement: tables.isEmpty)
        let records = try importRecords().filter { $0.account == account }
        let told = rowTables(of: records.filter { $0.tables == nil }, payments: [account: stored])
        return Set(records.filter { record in
            guard let known = ImportTables(kept: record) ?? told[record.id], known.isOneFormat else { return false }
            return !known.couldBe(of: own)
        }.map(\.id))
    }

    /// The headings a payment's original row holds, in no order; nil for a statement's and an unknown one. A table can have headings like a
    /// statement's fields, but more than MT940's two, and its cells are text, where CAMT has its days in elements of their own.
    private static func headings(of raw: JSONValue?) -> [String]? {
        guard case let .object(fields)? = raw, !Set(fields.keys).isSubset(of: [":61:", ":86:"]) else { return nil }
        for name in ["BookgDt", "ValDt"] { if case .object? = fields[name] { return nil } }
        return fields.keys.sorted()
    }

    /// The imports made of what an old store held before it kept them: their days say nothing.
    func earlierImports() throws -> Set<UUID> {
        Set(try fetch(FetchDescriptor<StoredImport>(predicate: #Predicate { $0.earlier })).map(\.id))
    }

    /// The days each import covers for certain, between its first booking's day and its last one's. On those two days
    /// themselves a bank can add bookings later. Imports that are left out count.
    static func coveredSpans(of payments: [StoredPayment], earlier: Set<UUID>) -> [CoveredSpan] {
        var days: [UUID: (first: String, last: String)] = [:]
        for payment in payments {
            let day = String(payment.bookingDate.prefix(10))
            for id in payment.importIDs where !earlier.contains(id) {
                let span = days[id] ?? (day, day)
                days[id] = (min(span.first, day), max(span.last, day))
            }
        }
        return days.values.map { CoveredSpan(after: $0.first, before: $0.last) }
    }

    private static func isTaken(_ name: String, among stored: [LedgerAccount]) -> Bool {
        stored.contains { $0.name.compare(name, options: [.caseInsensitive]) == .orderedSame }
    }

    /// The name, or with the first number that makes it one no account has: "Monzo 2".
    private static func freeName(like name: String, among stored: [LedgerAccount]) -> String {
        guard isTaken(name, among: stored) else { return name }
        return (2...).lazy.map { "\(name) \($0)" }.first { !isTaken($0, among: stored) } ?? name
    }
}

/// What is known of the tables an import was read from.
nonisolated struct ImportTables: Equatable, Sendable {
    var tables: [FileTable] = []
    /// The headings of its payments' original rows, sorted, once for each table; only where the import keeps no tables.
    var rowHeadings: Set<[String]> = []
    /// It holds a statement, which has no table.
    var hasStatement = false
    /// These are all of them.
    var isCertain = true

    /// For certain, one table or a statement.
    var isOneFormat: Bool {
        isCertain && Set(tables.map { PhoneLedger.tableKey($0) }).count + Set(rowHeadings.map(Self.key)).count + (hasStatement ? 1 : 0) == 1
    }

    /// Whether one of these tables is among them: by its key (`PhoneLedger.tableKey`), or by its headings where only rows are
    /// known.
    func contain(_ keys: Set<String>, headings: Set<Set<String>>) -> Bool {
        tables.contains { keys.contains(PhoneLedger.tableKey($0)) } || rowHeadings.contains { headings.contains(Self.key($0)) }
    }

    /// Whether a file of these tables could have the same format. A table with a column more or less can be the same one: some lines end with
    /// an empty column, and banks add new ones.
    func couldBe(of file: ImportTables) -> Bool {
        if hasStatement || file.hasStatement { return hasStatement && file.hasStatement }
        let theirs = file.columnNames
        return columnNames.contains { own in theirs.contains { $0.isSubset(of: own) || own.isSubset(of: $0) } }
    }

    /// The names of each table's columns; where it has no headings, those that the reader gives them in a row.
    private var columnNames: [Set<String>] {
        let named = tables.map { table in table.header.isEmpty ? (0..<(table.columns ?? 0)).map { "Column \($0 + 1)" } : table.header }
        return (named + rowHeadings).map { Self.key($0).subtracting([""]) }
    }

    /// Whether the table of these columns is among them.
    func contain(_ layout: CsvLayout) -> Bool { contain([PhoneLedger.tableKey(layout)], headings: [Self.key(layout.header)]) }

    /// Headings however they are spelled and ordered.
    static func key(_ headings: [String]) -> Set<String> { Set(headings.map { PhoneLedger.headingKey($0) }) }
}

nonisolated extension ImportTables {
    /// What an import keeps itself; nil for one from before.
    init?(kept record: LedgerImport) {
        guard let tables = record.tables else { return nil }
        self.init(tables: tables, hasStatement: tables.isEmpty)
    }
}

/// The days between two days, without them.
nonisolated struct CoveredSpan: Equatable, Sendable {
    let after: String
    let before: String

    func contains(_ day: String) -> Bool { after < day && day < before }
}
