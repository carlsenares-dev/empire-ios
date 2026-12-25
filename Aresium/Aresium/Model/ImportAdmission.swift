import Foundation
import SwiftData

// What saving a file would do, and whether the person says Yes to it first. One function judges, `PhoneLedger.admit`: a
// window shows what it said, and `PhoneLedger.add` asks it again in the turn in which it writes, and writes what it says.

/// A file as it was read for one attempt, with the person's answers: what is judged, and saved.
nonisolated struct ReadFile: Sendable {
    let file: BankFile
    let name: String
    let attemptID: UUID
    /// What it was read with.
    let basis: ReadBasis
    var choice: ImportChoice
    let check: CurrencyCheck
    /// The account it names, or that is named after its bank or its columns. `PhoneLedger.account(for:)` says where it goes.
    let account: LedgerAccount
    /// What a store without a home currency takes from it.
    let firstHome: FirstHome
    /// It was read with a layout of the engine's own, a recognised bank's, which is never saved.
    var isBanksOwn = false
    /// For PayPal's file: whether each of the store's headings (`PhoneLedger.storedHeadings`) is PayPal's short file.
    var shortHeadings: [[String]: Bool] = [:]

    /// The currency its open payments get; nil: each of them says its own.
    var openCurrency: String? { check.proposedRows > 0 ? check.proposed : nil }

    /// What the store adds up in with it.
    var home: HomeCurrency { basis.home ?? firstHome.chosen(choice.home) }
}

/// Everything a window shows of what a file would save. A Yes is for exactly this: what the store makes of the file when it
/// is saved has to be equal.
nonisolated struct ImportContent: Equatable, Sendable {
    enum Outcome: Equatable, Sendable {
        case new
        /// The account has it, as the stored payment with this id.
        case known(String)
        /// The file has it twice.
        case repeated
        /// Another account has it, and the person left it out.
        case leftOut
    }

    let payments: [BankTxn]
    /// One for each of the payments.
    let outcomes: [Outcome]
    /// The account they go to, by its id.
    let account: String
    /// Its name, when saving makes it and the window says so; nil: it is stored, or nobody is asked about it.
    let newAccount: String?
    /// What the store adds up in then.
    let home: HomeCurrency
    /// The currency of the payments that name none; nil: there are none.
    let openCurrency: String?
    /// The kinds of payment it names that nobody knows; they count as payments.
    let unknownTypes: [PaypalRowReport.UnknownType]
    /// What is saved for the file's table now; nil: nothing, or it has none.
    let savedLayout: CsvLayout?
    /// `PhoneLedger.storeMark`: no Yes outlives a restored backup.
    let store: UUID
    /// The answers that made it this.
    var answers = ImportAnswers()
    /// Why it doesn't fit what the account has: a Yes imports it all the same.
    var stop: ImportStop?
    /// How many payments the account knows with another day or amount, which it keeps.
    var changedAmount = 0

    var newCount: Int { outcomes.count { $0 == .new } }
    var leftOutCount: Int { outcomes.count { $0 == .leftOut } }
    var alreadyCount: Int { outcomes.count - newCount - leftOutCount }
}

/// What a window asks about a file that was judged.
nonisolated struct ImportProposal: Equatable, Sendable {
    /// What a Yes says; nil: an answer is missing first.
    let content: ImportContent?
    /// The line about its account; nil: nothing to ask.
    let account: AccountQuestion?
    /// Another account has payments of it: the first thing to answer. `account` is only there to change it then.
    var overlap: ImportOverlap?
    /// Why it doesn't fit what the account has. Without a `content` it can't be imported like this, or, where the stop
    /// allows it, the answer to it comes first.
    var stop: ImportStop?
    /// What its table was read with before; nil: the same, or there is nothing to compare. It only informs.
    var earlier: EarlierReading?
}

nonisolated enum ImportAdmission: Equatable, Sendable {
    /// Nothing is open: it is saved without a window.
    case ready(ImportContent)
    /// The person says Yes first.
    case asks(ImportProposal)

    var proposal: ImportProposal {
        switch self {
        case let .ready(content): ImportProposal(content: content, account: nil)
        case let .asks(proposal): proposal
        }
    }
}

/// What became of a file `add` was given.
nonisolated enum ImportOutcome: Equatable, Sendable {
    /// `account`: where its payments are; nil: it had nothing to save.
    case saved(AddedPayments, account: String?)
    /// Nothing was written. The person says Yes to this first, or again.
    case asks(ImportProposal)
}

/// Why a file the person said Yes to asks again.
nonisolated enum ImportChange: Equatable, Sendable {
    /// The store adds up in this now.
    case home(HomeCurrency)
    case restored
    /// Another layout is saved for the file's table.
    case columns
    /// Its payments would go to another account.
    case account
    /// Other payments of the file are in the store.
    case payments
    /// The file itself reads differently.
    case reading
}

extension ImportContent {
    /// What is different now, the most telling first; nil: nothing.
    nonisolated func change(since shown: ImportContent) -> ImportChange? {
        if self == shown { return nil }
        if home != shown.home { return .home(home) }
        if store != shown.store { return .restored }
        if !CsvLayout.readAlike(savedLayout, shown.savedLayout) { return .columns }
        if account != shown.account || newAccount != shown.newAccount { return .account }
        if payments == shown.payments, outcomes != shown.outcomes || stop != shown.stop || answers != shown.answers
            || changedAmount != shown.changedAmount { return .payments }
        return .reading
    }
}

extension ImportProposal {
    /// What is different now for a file the person said Yes to; nil: nothing.
    nonisolated func change(of read: ReadFile, since shown: ImportContent) -> ImportChange? {
        if let content { return content.change(since: shown) }
        if read.home != shown.home { return .home(read.home) }
        if read.basis.store != shown.store { return .restored }
        return stop == nil && overlap == nil ? .account : .payments
    }
}

extension PhoneLedger {
    /// What saving this file would do to the store as it is now. Changes nothing. Throws an `ImportRefusal` or
    /// `importDisagrees` for a file that can't be saved, and an error that `isOutdated` for one that has to be read again
    /// first. For an attempt that is already stored ask `recordedImport` before.
    func admit(_ read: ReadFile) throws -> ImportAdmission { try judge(read).admission }

    /// What is written if it is saved; nil: an answer is missing.
    private typealias Save = (plan: ImportPlan, account: LedgerAccount, leftOut: [LeftOutPayments], untold: [StoredConflict.Import])

    private func judge(_ read: ReadFile) throws -> (admission: ImportAdmission, save: Save?) {
        try checkBasis(of: read)
        try read.checkWhole()
        let untold = try checkPaypal(read)
        let earlier = try earlierReading(than: read), isBank = read.file.source == "bank"
        func asks(_ content: ImportContent?, _ account: AccountQuestion?, _ overlap: ImportOverlap? = nil, stop: ImportStop? = nil)
            -> ImportAdmission {
            .asks(ImportProposal(content: content, account: account, overlap: overlap, stop: stop, earlier: earlier))
        }
        let accounts = try bankAccounts(), beside = try isBank ? accountsBeside(read, among: accounts) : nil
        var goesTo = try account(for: read, among: accounts)
        let said = read.choice.answers ?? ImportAnswers()
        var holding = ImportAnswers(), leftOut: [LeftOutPayments] = [], out = Set<Int>()
        // One other account after the other, the one with the most of the file's payments first. Each answer can change where
        // the file goes, or what is left of it.
        while true {
            let own = goesTo.account
            let stored = try own.map { try storedPayments(of: $0.id) } ?? []
            var plan = try plan(read.file, attemptID: read.attemptID, among: stored, in: own?.id ?? read.account.id,
                                leavingOut: out)
            // The whole file, also what is left out: a day or an amount read wrongly can look like another account's payment.
            let found = isBank ? try readDifferently(read.file.transactions, plan: plan, among: stored) : nil
            if let found, !found.isCertain, found == said.differentPayments { holding.differentPayments = found }
            let reread = holding.differentPayments == found ? nil : found
            if let beside, reread?.isCertain != true,
               let overlap = try overlap(of: read, going: goesTo, leavingOut: out, beside: beside, answered: Set(holding.overlaps.map(\.account))) {
                if let reread { return (asks(nil, goesTo.question, stop: ImportStop(readDifferently: reread, knownDays: nil)), nil) }
                guard let answer = said.overlaps.last(where: { answer in
                    answer.account == overlap.account && answer.payments == overlap.payments
                        && (answer.answer == .other || overlap.beginsAccount == (answer.answer == .sameAccount))
                }) else {
                    // Which account a new one is comes after this.
                    let change = try overlap.beginsAccount ? nil : own.flatMap { try accountQuestion(for: read, going: $0, among: accounts) }
                    return (asks(nil, change, overlap), nil)
                }
                holding.overlaps.append(answer)
                switch answer.answer {
                case .sameAccount:
                    let account = try accountLine(for: read, chosen: .stored(overlap.account), of: accounts)
                    goesTo = FileAccount(account: account.account, question: goesTo.question == nil ? nil : account.question)
                case .leaveOut:
                    out.formUnion(overlap.rows)
                    leftOut.append(LeftOutPayments(payments: overlap.payments.sorted { $0.key < $1.key }.map(\.value),
                                                   account: overlap.account, name: overlap.name))
                case .other: break
                }
                continue
            }
            guard let account = own else { return (asks(nil, goesTo.question), nil) }
            let fit = isBank ? try fit(read, plan: plan, among: stored) : nil
            plan.newOnImportedDays = fit?.newOnImportedDays
            let stop = reread == nil && fit?.knownDays == nil ? nil : ImportStop(readDifferently: reread, knownDays: fit?.knownDays)
            // The person can say that it is another account's.
            let question = try goesTo.question ?? (stop?.knownDays == nil ? nil : accountQuestion(for: read, going: account, among: accounts))
            let content = ImportContent(payments: read.file.transactions, outcomes: plan.rows.map { row in
                switch row.outcome {
                case .new: .new
                case let .known(id, _, _): .known(id)
                case .repeated: .repeated
                case .leftOut: .leftOut
                }
            }, account: account.id, newAccount: goesTo.isNew && goesTo.question != nil ? account.name : nil, home: read.home, openCurrency: read.openCurrency,
                                        unknownTypes: read.unknownTypes, savedLayout: try read.file.layout.flatMap(savedLayout(like:)),
                                        store: storeMark, answers: holding, stop: stop, changedAmount: plan.changedAmount)
            if let stop, !stop.allowsImport { return (asks(nil, question, stop: stop), nil) }
            let isOpen = !read.file.transactions.isEmpty
                && (read.openCurrency != nil || read.choice.layout != nil || goesTo.question != nil || read.choice.dates != nil
                    || !read.unknownTypes.isEmpty || !holding.isEmpty || stop != nil)
            return (isOpen ? asks(content, question, stop: stop) : .ready(content), (plan, account, leftOut, untold))
        }
    }

    /// Whether the store still has what the file was read with.
    private func checkBasis(of read: ReadFile) throws {
        let basis = read.basis, counted = try countedHome()
        guard try homeCurrency() == basis.home else { throw LedgerError.homeChanged(counted) }
        guard basis.store == storeMark, basis.counted == counted else { throw LedgerError.readingOutdated }
        let tables = Set((read.file.tables ?? []).map(Self.tableKey) + [read.file.layout].compactMap(\.self).map(Self.tableKey))
        guard !tables.isEmpty else { return }
        let now = try layouts()
        for table in tables {
            let given = basis.layouts.first { Self.tableKey($0) == table }
            guard given == now.first(where: { Self.tableKey($0) == table }) else { throw LedgerError.readingOutdated }
        }
    }

    /// Stores the file's new payments, with everything that belongs to them, or nothing. A file that asks something is saved
    /// only when the person said Yes (`ImportChoice.yes`) to exactly what it does now. The first payments decide the
    /// store's home currency.
    func add(_ read: ReadFile, at date: Date = .now) throws -> ImportOutcome {
        if let (record, counts) = try recordedImport(read.attemptID) { return .saved(counts, account: record.account) }
        let (admission, save) = try judge(read)
        let proposal = admission.proposal
        let isYes = if let yes = read.choice.yes { yes == proposal.content } else if case .ready = admission { true } else { false }
        guard let save, isYes else {
            guard read.choice.yes != nil, read.choice.answers != nil else { return .asks(proposal) }
            // What was said about stored payments is asked again too, not taken as said.
            var again = read
            again.choice.withdrawYes()
            return .asks(try judge(again).admission.proposal)
        }
        guard !read.file.transactions.isEmpty || read.file.statementProblems?.isEmpty == false else {
            return .saved(AddedPayments(accountName: read.account.name, skippedBookedCount: read.file.skippedBookedCount ?? 0),
                          account: nil)
        }
        var added = try self.save(read, as: save.plan, in: save.account, leavingOut: save.leftOut, at: date)
        added.untoldImports = save.untold
        return .saved(added, account: save.account.id)
    }
}
