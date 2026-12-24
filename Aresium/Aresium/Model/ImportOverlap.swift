import Foundation

// Another account may have payments of a file already: the statement and the table of one account, or two accounts that
// one bank account became. They would count twice, and only the person knows whether they are the same. So they are asked,
// before anything else about how the file fits. The answer holds for this file: the next larger overlap asks again.

/// What the person said about payments that an account has already. Each answer names what it was given for, so it no
/// longer holds once that is different.
nonisolated struct ImportAnswers: Equatable, Sendable {
    struct Overlap: Equatable, Sendable {
        enum Answer: Sendable {
            /// The file, which would begin an account, is from that one.
            case sameAccount
            /// The same payments: this file's stay out.
            case leaveOut
            /// Another account's, or other payments.
            case other
        }

        /// The other account's id.
        let account: String
        /// The file's payments it has, by their index, each with the id of the stored one.
        let payments: [Int: String]
        let answer: Answer
    }

    /// In the order they were given.
    var overlaps: [Overlap] = []
    /// Payments that only look like stored ones which were read differently.
    var differentPayments: ImportStop.ReadDifferently?

    var isEmpty: Bool { self == ImportAnswers() }
}

/// Another account that has payments of a file which the file's own account doesn't have.
nonisolated struct ImportOverlap: Equatable, Sendable {
    /// A payment of the file, and what the other account calls it.
    struct Pair: Equatable, Sendable {
        let payment: BankTxn
        let stored: String

        /// The other account has another name for it. Capitals and spaces make none.
        var hasTwoNames: Bool {
            func plain(_ name: String) -> String { name.lowercased().filter { !$0.isWhitespace } }
            return !stored.isEmpty && plain(stored) != plain(payment.name)
        }
    }

    let account: String
    let name: String
    /// The file's payments it has, by their index, each with the id of the stored one,
    let payments: [Int: String]
    /// of so many, each once.
    let count: Int
    /// The name of the stored account the file goes to: only these payments are asked about. Nil: the file begins an account,
    /// unless it is from that one.
    let goesTo: String?
    /// How many payments the other account gets if the file is from it.
    let adds: Int
    /// Up to three of them, those with two names first.
    let pairs: [Pair]
    /// The file's account number, as it shows it.
    let number: String?
    /// The person has answered about another account's payments of this file already.
    var isAnother = false

    var rows: Set<Int> { Set(payments.keys) }
    var beginsAccount: Bool { goesTo == nil }
}

/// The accounts beside a file, with their payments that count now on its days.
nonisolated struct AccountsBeside {
    let accounts: PhoneLedger.BankAccounts
    let counted: [String: [StoredPayment]]
    /// The account numbers of the files each one took.
    let numbers: [String: Set<String>]
}

extension PhoneLedger {
    /// Fewer payments than these don't raise the question: two accounts can have the same fees.
    private static let enoughInCommon = 3

    func accountsBeside(_ read: ReadFile, among accounts: BankAccounts) throws -> AccountsBeside {
        let days = Set(read.file.transactions.map(\.day)), records = try importRecords()
        let counting = Set(records.filter { !$0.isLeftOut }.map(\.id))
        let counted = accounts.payments.mapValues { payments in
            payments.filter { days.contains(String($0.bookingDate.prefix(10))) && !counting.isDisjoint(with: $0.importIDs) }
        }
        let kinds = accounts.all.map { ($0.id, $0.id) } + records.map { ($0.account, $0.fileAccount ?? $0.account) }
        let numbers = Dictionary(grouping: kinds.filter { $0.1.hasPrefix("iban:") }, by: \.0)
            .mapValues { Set($0.compactMap { Self.kindKey($0.1) }) }
        return AccountsBeside(accounts: accounts, counted: counted, numbers: numbers)
    }

    /// The account that has most payments of the file which its own one doesn't have: at least three, and more than are
    /// missing there on the days it has payments on. `own`: nil while none is chosen. `out`: the rows that are left out
    /// already. `answered`: the accounts the person decided about.
    func overlap(of read: ReadFile, going own: FileAccount, leavingOut out: Set<Int>, beside: AccountsBeside, answered: Set<String>) throws
        -> ImportOverlap? {
        let file = read.file.transactions
        /// The rows an account has among its payments that count, each with its payment. A row can have the id of a payment in
        /// another currency: in another account that is another payment.
        func had(by account: String, without rows: Set<Int>) throws -> [Int: String] {
            guard let stored = beside.counted[account], !stored.isEmpty else { return [:] }
            do {
                let had = try plan(read.file, attemptID: read.attemptID, among: stored, in: account, leavingOut: rows)
                    .rowsHad(of: file, among: stored)
                guard account != own.account?.id else { return had }
                let currencies = Dictionary(uniqueKeysWithValues: stored.map { ($0.id, CountedCurrency.code($0.currency)) })
                return had.filter { currencies[$1] == CountedCurrency.code(file[$0].currency) }
            } catch LedgerError.importDisagrees { return [:] }
        }
        var seen = Set<String>()
        let rows = file.indices.filter { seen.insert(file[$0].externalId).inserted && !out.contains($0) }
        let ownRows = try own.isNew ? [] : own.account.map { Set(try had(by: $0.id, without: out).keys) } ?? []
        let number = read.account.iban == nil ? nil : Self.kindKey(read.account.id)
        var most: (account: LedgerAccount, there: [Int: String])?
        for account in beside.accounts.all where account.id != own.account?.id && !answered.contains(account.id) {
            guard let stored = beside.counted[account.id], stored.count >= Self.enoughInCommon else { continue }
            if let number, let its = beside.numbers[account.id], !its.contains(number) { continue }
            let there = try had(by: account.id, without: out.union(ownRows))
            guard there.count >= Self.enoughInCommon, there.count > most?.there.count ?? 0 else { continue }
            let days = Set(stored.map { String($0.bookingDate.prefix(10)) }), all = try had(by: account.id, without: out)
            let missing = rows.count { days.contains(file[$0].day) && all[$0] == nil }
            if there.count > missing { most = (account, there) }
        }
        guard let (account, there) = most else { return nil }
        let names = Dictionary(uniqueKeysWithValues: (beside.counted[account.id] ?? []).map { ($0.id, BankTxn.name($0.counterparty, $0.text)) })
        let pairs = there.sorted { $0.key < $1.key }.map { ImportOverlap.Pair(payment: file[$0.key], stored: names[$0.value] ?? "") }
        let goesTo = own.isNew ? nil : own.account?.name
        let stored = beside.accounts.payments[account.id] ?? []
        return ImportOverlap(
            account: account.id, name: account.name, payments: there, count: rows.count, goesTo: goesTo,
            adds: goesTo == nil ? try plan(read.file, attemptID: read.attemptID, among: stored, in: account.id,
                                           leavingOut: out).newCount : 0,
            pairs: Array((pairs.filter(\.hasTwoNames) + pairs.filter { !$0.hasTwoNames }).prefix(3)), number: read.account.iban,
            isAnother: !answered.isEmpty)
    }
}
