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
    /// Schema 13: the tables it was read from, also when all its payments were already there. A ZIP can have several;
    /// empty: it has none (CAMT, MT940); nil: they are not known.
    var tables: [FileTable]?
    /// Schema 13: what its result said beside the counts above (`AddedPayments`), to say it again when the same attempt
    /// is replayed; nil: not kept.
    var keptOtherCurrency: Int?
    var sameDayOtherCurrency: Int?
    /// Known payments that came with another day or amount.
    var changedAmount: Int?
    /// Schema 13: how many of its new payments are on days the account had already imported; nil: not counted.
    var newOnImportedDays: Int?
    /// Schema 14: the account id its file gets by itself (`AccountKey`), whichever account it went to; nil: from before that
    /// was kept, when every file went there.
    var fileAccount: String?
    /// Schema 14: the file's payments that were left out because other accounts have them; nil: none.
    var leftOutPayments: [LeftOutPayments]?

    /// Those of the last four that are kept.
    var resultCounts: [Int] { [keptOtherCurrency, sameDayOtherCurrency, changedAmount, newOnImportedDays].compactMap(\.self) }
}

/// Payments of a file that the person left out, as another account has them.
nonisolated struct LeftOutPayments: Codable, Equatable, Sendable {
    /// The other account's payments, by their ids. Any of them may be gone by now,
    var payments: [String]
    /// and so may the account: its id, and its name then.
    let account: String
    let name: String

    var count: Int { payments.count }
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
    /// The imports whose files left payments out because of some that go or stop counting now, newest first,
    var missedBy: [LedgerImport] = []
    /// and how many of those there are, each once.
    var missedCount = 0
    /// The other imports that hold the payments that stay, newest first. Empty while every payment of the deleted import
    /// is in the home currency.
    var retainedIn: [LedgerImport] = []
    var sort = ImportSortPlan()
}

extension PhoneLedger {
    /// What `add` would do with this file in this account as the store is now. Changes nothing. `attemptID`: the import it
    /// would become. Throws `importDisagrees` where `add` does. For an attempt that is already stored, or whose import was
    /// deleted, `add` doesn't get this far: ask `recordedImport` first. The account is the file's own.
    func plan(_ file: BankFile, account: LedgerAccount, attemptID: UUID) throws -> ImportPlan {
        try plan(file, attemptID: attemptID, among: storedPayments(of: account.id), in: account.id)
    }

    func storedPayments(of account: String) throws -> [StoredPayment] {
        try fetch(FetchDescriptor<StoredPayment>(predicate: #Predicate { $0.account == account }))
    }

    /// Writes what the plan says, all or nothing (`add` in ImportAdmission.swift, which judged it in this same turn).
    func save(_ read: ReadFile, as plan: ImportPlan, in account: LedgerAccount, leavingOut leftOut: [LeftOutPayments] = [], at date: Date) throws
        -> AddedPayments {
        let file = read.file, attemptID = read.attemptID
        let accountID = account.id
        var added = AddedPayments(accountName: account.name, skippedBookedCount: file.skippedBookedCount ?? 0, leftOut: leftOut)
        let problems = file.statementProblems ?? []
        let stored = try storedPayments(of: accountID)
        added.record(plan)
        let euroBreak = problems.isEmpty ? nil
            : Self.breakDays(of: problems, bookingDays: file.transactions.map(\.day), at: date)
        let otherBreaks = try currencyBreaks(in: file, stored: stored, at: date)

        try withImportSave {
            // Before any payment is added: a store without amounts takes the file's home currency.
            var stamp: HomeCurrency?
            if plan.newCount > 0 {
                let isFirst = try homeCurrency() == nil
                let settled = try settleHome(read.home)
                if isFirst { added.firstHome = settled }
                stamp = settled
            }
            try keepLayout(of: read, at: date)
            if let storedAccount = try fetch(FetchDescriptor<StoredAccount>(predicate: #Predicate { $0.id == accountID })).first {
                if storedAccount.iban == nil { storedAccount.iban = account.iban }
                if storedAccount.bank == nil { storedAccount.bank = account.bank }
                added.accountName = storedAccount.name
            } else {
                modelContext.insert(StoredAccount(id: accountID, name: account.name, iban: account.iban,
                                                  bank: account.bank, currency: account.currency))
            }
            var sequence = try lastSequence()
            for payment in stored {
                guard let held = plan.changes[payment.id] else { continue }
                payment.keyImports = held.keyImports
                if let evidence = held.balanceEvidence { payment.balanceEvidence = evidence }
            }
            for (row, txn) in zip(plan.rows, file.transactions) {
                guard case let .new(addition) = row.outcome else { continue }
                sequence += 1
                let payment = LedgerPayment(id: UUID().uuidString, account: accountID, source: file.source,
                                            externalId: txn.externalId, bookingDate: txn.day,
                                            valueDate: txn.valueDate.map { String($0.prefix(10)) }, amount: txn.amount,
                                            currency: txn.currency, text: txn.description, counterparty: txn.counterparty,
                                            counterpartyIban: txn.counterpartyIban, balance: txn.balance, raw: txn.raw,
                                            category: nil, categorySource: .none, extraCategories: [], sequence: sequence,
                                            checkAgainst: addition.checkAgainst, keyImports: [row.key: addition.imports],
                                            bankBalance: addition.bankBalance, balanceEvidence: addition.balanceEvidence,
                                            homeAtImport: stamp?.code)
                modelContext.insert(StoredPayment(payment))
                added.newIDs.append(payment.id)
            }
            let record = LedgerImport(id: attemptID, account: accountID, fileName: read.name, importedAt: date,
                                      earlier: false, newCount: added.added, alreadyCount: added.already, markedCount: added.marked,
                                      balanceBreakFirstDay: euroBreak?.first, balanceBreakLastDay: euroBreak?.last,
                                      skippedBookedCount: file.skippedBookedCount, balanceBreaks: otherBreaks,
                                      tables: file.knownTables, keptOtherCurrency: added.keptOtherCurrency,
                                      sameDayOtherCurrency: added.sameDayOtherCurrency, changedAmount: added.changedAmount,
                                      newOnImportedDays: plan.newOnImportedDays, fileAccount: read.account.id,
                                      leftOutPayments: leftOut.isEmpty ? nil : leftOut)
            modelContext.insert(StoredImport(record))
            if !file.transactions.isEmpty {
                modelContext.insert(StoredFollowUp(importID: attemptID, paymentIDs: added.newIDs, at: date))
            }
        }
        return added
    }

    /// What the bank's next files are read with: the layout the person confirmed for this one, or the one saved before, and
    /// as their proposal the currency chosen for the payments that name none.
    private func keepLayout(of read: ReadFile, at date: Date) throws {
        guard !read.isBanksOwn, let used = read.choice.layout ?? read.file.layout else { return }
        guard var layout = read.choice.layout == nil ? try savedLayout(like: used) : used else { return }
        let proposed = layout.currency
        if let currency = read.openCurrency { layout.currency = currency }
        if read.choice.layout != nil || layout.currency != proposed { try storeLayout(layout, at: date) }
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
                                           changedAmount: record.changedAmount ?? 0,
                                           newOnImportedDays: record.newOnImportedDays ?? 0,
                                           leftOut: record.value.leftOutPayments ?? []))
    }

    func sortedImportPaymentIDs() throws -> Set<String> {
        Set(try fetch(FetchDescriptor<StoredPayment>(predicate: #Predicate { $0.category != nil })).map(\.id))
    }

    func importRecords() throws -> [LedgerImport] {
        try fetch(FetchDescriptor<StoredImport>(sortBy: [SortDescriptor(\.importedAt, order: .reverse)]))
            .map(\.value)
    }

    func cardPurchaseAccounts() throws -> CardPurchaseAnswer.Accounts {
        let counting = try fetch(FetchDescriptor<StoredImport>(predicate: #Predicate { !$0.isLeftOut })).map(\.account)
        return CardPurchaseAnswer.Accounts(stored: try accounts().map(\.id), counting: counting)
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

    /// Clears a mark or merges into one of its live candidates. A merge never copies personal edits or references. Only
    /// "left unsorted" goes over to a payment that has no category: the copy said it of the same payment.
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
        let copyWasLeft = copy.categorySource == CategorySource.left.rawValue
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
            // A file that left the copy out left out this payment.
            for record in try fetch(FetchDescriptor<StoredImport>()) {
                guard var missed = record.leftOutPayments, missed.contains(where: { $0.payments.contains(id) }) else { continue }
                for index in missed.indices { missed[index].payments = missed[index].payments.map { $0 == id ? candidateID : $0 } }
                record.leftOutPayments = missed
            }
            try removeImportedPayments([id])
            try applySort(ids: plan.effects.sort.ids, results: plan.effects.sort.results, fresh: [],
                          token: plan.effects.token, saving: false)
            if copyWasLeft, candidate.category == nil { candidate.categorySource = CategorySource.left.rawValue }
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
        let deleted = Set(members.filter { $0.importIDs.count == 1 }.map(\.id))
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
        let going = deleted.union(plan.newlyLeftOut)
        var missed = Set<String>()
        for record in records {
            let its = going.intersection((record.leftOutPayments ?? []).flatMap(\.payments))
            guard !its.isEmpty else { continue }
            plan.missedBy.append(record)
            missed.formUnion(its)
        }
        plan.missedCount = missed.count
        return plan
    }

    func removalEffects(id: UUID, token: LedgerRevision, deleted: Set<String>,
                        sort: ImportSortPlan) throws -> ImportDeletionPlan {
        let stored = try allStoredPayments()
        let removed = stored.filter { deleted.contains($0.id) }
        let receipts = try receipts(), home = try countedHome()
        let paybacks = stored.reduce(0) { count, payment in
            count + (payment.paysBack ?? []).count { deleted.contains(payment.id) || deleted.contains($0.payment) }
        }
        // A purchase's category isn't lost while a bank payment for it stays and has the same.
        let staying = Dictionary(stored.lazy.filter { !deleted.contains($0.id) }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let bank = Dictionary(grouping: knownPairs, by: \.value).mapValues { $0.compactMap { staying[$0.key] } }
        func isKept(_ payment: LedgerPayment) -> Bool {
            let same = bank[payment.id, default: []].filter { $0.category == payment.category }
            return !same.isEmpty && Set(payment.extraCategories).isSubset(of: same.flatMap(\.extraCategories))
        }
        return ImportDeletionPlan(id: id, token: token, deleted: deleted, shared: 0,
            categories: removed.count { ($0.categorySource.isByHand || !$0.extraCategories.isEmpty) && !isKept($0) },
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
        let tables = try importTables(of: importRecords(), payments: bankPayments())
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
            try forgetLayouts(readBy: tables)
            try applySort(ids: plan.sort.ids, results: plan.sort.results, fresh: [], token: plan.token, saving: false)
        }
        return deleted
    }

    /// Saved columns go with the last import that was read with them, so the next file of their table asks how it looks again.
    /// `tables`: what the imports were read from before some went. Columns that no import was read with stay.
    private func forgetLayouts(readBy tables: [(record: LedgerImport, tables: ImportTables)]) throws {
        let left = Set(try importRecords().map(\.id))
        for saved in try fetch(FetchDescriptor<StoredLayout>()) {
            guard let layout = Self.decoded(saved) else { continue }
            let imports = tables.filter { $0.tables.contain(layout) }.map(\.record.id)
            if !imports.isEmpty, left.isDisjoint(with: imports) { modelContext.delete(saved) }
        }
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
