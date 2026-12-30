import Foundation
import os
import SwiftData

/// The words about a bank payment to PayPal whose purchase is in PayPal's file.
nonisolated enum PaypalPairWording {
    static func counts(language: AppLanguage = .current) -> String { language.string("The purchase in PayPal’s file counts") }
    static func countToo(language: AppLanguage = .current) -> String { language.string("Count this one too") }
    static func countOnce(language: AppLanguage = .current) -> String { language.string("Count once") }

    // After the change, beside Undo.
    static func countsToo(language: AppLanguage = .current) -> String { language.string("This payment counts too") }
    static func countsOnce(language: AppLanguage = .current) -> String { language.string("This payment counts once") }
    static func stillCounts(language: AppLanguage = .current) -> String { language.string("This payment still counts") }

    /// Why it could not be done. `BatchChangeError.changed` asks to select payments again, and nobody selected any here.
    @MainActor static func failure(_ error: any Error) -> String? {
        error as? BatchChangeError == .changed ? AppLanguage.current.string("The payments changed meanwhile. Try again.")
            : error.ledgerFailureMessage
    }

    /// The category window, for a payment that has no category to count in.
    static func chooseCategory(language: AppLanguage = .current) -> String { language.string("Choose the category it counts in.") }
}

nonisolated enum PaypalPairSymbol {
    static let countToo = "plus.circle"
    static let countOnce = "minus.circle"
}

/// A purchase takes over the category of the bank payment it pairs with, so that nothing the person sorted before PayPal's
/// file came is lost once the purchase counts instead.
nonisolated enum PaypalHandover {
    struct Given: Equatable {
        let category: String
        let tags: [String]
    }

    /// How many days after PayPal's row the bank books the same money at the latest (the engine's `SETTLEMENT_DAYS`).
    static let settlementDays = 10
    private static let cash = "cash"

    /// The person sorted it, by hand or with its receipt, into a category that counts. Cash says what a payment was, not
    /// what a purchase is.
    static func isChosen(_ payment: LedgerPayment, transfers: Set<String>) -> Bool {
        guard let category = payment.category, category != cash, !transfers.contains(category) else { return false }
        return CategorySource.keeps(payment.categorySource.rawValue)
    }

    /// Nobody chose the purchase's category, or left it without one on purpose.
    static func isOpen(_ purchase: LedgerPayment) -> Bool {
        purchase.source == "paypal" && [.none, .starter, .learned].contains(purchase.categorySource)
    }

    /// What each purchase takes over, by its id. A pair that could also be another one passes its category on only where
    /// every way to pair them gives the same.
    static func given(_ pairs: [PaypalPair], in payments: [LedgerPayment], transfers: Set<String>) -> [String: Given] {
        let rows = Dictionary(payments.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let debits = pairs.filter { $0.purchase != nil }
        let shared = sharedTags(debits, rows: rows, payments: payments, transfers: transfers)
        var given: [String: Given] = [:]
        for (purchase, own) in Dictionary(grouping: debits, by: { $0.purchase ?? "" }) {
            guard let row = rows[purchase], isOpen(row) else { continue }
            let chosen = own.compactMap { pair in
                rows[pair.bank].flatMap { isChosen($0, transfers: transfers) ? (pair: pair, payment: $0) : nil }
            }
            guard let category = chosen.first?.payment.category, chosen.allSatisfy({ $0.payment.category == category })
            else { continue }
            let certain = chosen.compactMap { $0.pair.unambiguous ? $0.payment.extraCategories : shared[$0.pair.bank] }
            guard !certain.isEmpty else { continue }
            var tags: [String] = []
            for tag in certain.joined() where tag != category && !tags.contains(tag) { tags.append(tag) }
            given[purchase] = Given(category: category, tags: tags)
        }
        return given
    }

    /// Whole cents, as the engine pairs them. Nil for an amount too large for that, which no bank books: a store from an
    /// earlier version can hold one.
    static func cents(_ payment: LedgerPayment) -> Int? { Int(exactly: (abs(payment.amountValue) * 100).rounded()) }

    private struct Money: Hashable {
        let cents: Int
        let currency: String

        init?(_ payment: LedgerPayment) {
            guard let cents = PaypalHandover.cents(payment) else { return nil }
            self.cents = cents
            currency = payment.countedCurrency
        }
    }

    /// The bank payments of ambiguous pairs that can change places without changing a category, with the tags they all
    /// have: every payment of that amount around those days has the same category, and every deposit of it in PayPal's file
    /// has its payment, so that no purchase stands beside them that is another person's or from the balance.
    private static func sharedTags(_ pairs: [PaypalPair], rows: [String: LedgerPayment], payments: [LedgerPayment],
                                   transfers: Set<String>) -> [String: [String]] {
        let amounts = Set(pairs.lazy.filter { !$0.unambiguous }.compactMap { rows[$0.bank].flatMap(Money.init) })
        guard !amounts.isEmpty else { return [:] }
        let currencies = Set(amounts.map(\.currency))
        let paired = Set(pairs.map(\.bank)), purchases = Set(pairs.compactMap(\.purchase))
        var debits: [Money: [(day: Int, payment: LedgerPayment)]] = [:]
        /// Days of PayPal's rows of that amount: money in, and purchases without a pair.
        var deposits: [Money: [Int]] = [:], alone: [Money: [Int]] = [:]
        for payment in payments {
            guard currencies.contains(payment.countedCurrency), let money = Money(payment), amounts.contains(money),
                  let day = ReceiptDay.number(payment.bookingDate) else { continue }
            if payment.source == "paypal" {
                if payment.amountValue > 0 { deposits[money, default: []].append(day) }
                else if !purchases.contains(payment.id) { alone[money, default: []].append(day) }
            } else if payment.amountValue < 0, payment.categorySource != .apart {
                debits[money, default: []].append((day, payment))
            }
        }
        var tags: [String: [String]] = [:]
        for (money, all) in debits {
            var rest = all.sorted { ($0.day, $0.payment.id) < ($1.day, $1.payment.id) }[...]
            while let first = rest.first {
                // Two payments further apart than this can't have been the same deposit's.
                var last = first.day
                let group = rest.prefix { one in
                    guard one.day - last <= settlementDays else { return false }
                    last = one.day
                    return true
                }
                rest = rest.dropFirst(group.count)
                let days = (first.day - settlementDays)...last
                guard group.allSatisfy({ isChosen($0.payment, transfers: transfers) && $0.payment.category == first.payment.category }),
                      deposits[money, default: []].count(where: days.contains) == group.count(where: { paired.contains($0.payment.id) }),
                      !alone[money, default: []].contains(where: days.contains) else { continue }
                let common = first.payment.extraCategories.filter { tag in
                    group.allSatisfy { $0.payment.extraCategories.contains(tag) }
                }
                for one in group { tags[one.payment.id] = common }
            }
        }
        return tags
    }
}

extension PhoneLedger {
    /// Gives purchases in PayPal's file the category and tags of their bank payments (`PaypalHandover`), in one save, for
    /// good: they are the person's from then on, whatever becomes of the pair. Returns the categories given.
    @discardableResult
    func handOverCategories(engine: AresiumEngine, catalog: CategoryCatalog, today: String = LedgerExport.day(.now),
                            preferences: DashboardPreferences = DashboardPreferences()) async throws -> [String: String] {
        guard try hasPaypalPayments() else { return [:] }
        let transfers = catalog.transferIDs
        for _ in 0..<3 {
            try Task.checkCancellation()
            let payments = try countedPayments().rows
            // The pairs take a count of everything; often there is none that could give or take a category.
            let paypal = payments.filter { $0.source == "paypal" }
            guard paypal.contains(where: { $0.amountValue < 0 && PaypalHandover.isOpen($0) }) else { return [:] }
            let deposits = Set(paypal.lazy.filter { $0.amountValue > 0 }.compactMap(PaypalHandover.cents))
            guard payments.contains(where: {
                $0.source == "bank" && $0.amountValue < 0 && PaypalHandover.isChosen($0, transfers: transfers)
                    && PaypalHandover.cents($0).map(deposits.contains) == true
            }) else { return [:] }
            let dashboard: Dashboard
            do {
                // As the screens ask for it: without a change here they get this answer.
                dashboard = try await self.dashboard(engine: engine, catalog: catalog, language: .current, today: today,
                                                     preferences: preferences)
            } catch BatchChangeError.changed { continue }
            guard dashboard.ledgerRevision == batchObserver().token else { continue }
            let given = PaypalHandover.given(dashboard.pairs ?? [], in: payments, transfers: transfers)
            guard !given.isEmpty else { return [:] }
            do {
                for payment in try fetch(FetchDescriptor<StoredPayment>(predicate: #Predicate { $0.source == "paypal" })) {
                    guard let one = given[payment.id] else { continue }
                    payment.category = one.category
                    payment.categorySource = CategorySource.single.rawValue
                    payment.extraCategories.removeAll { $0 == one.category }
                    payment.extraCategories += one.tags.filter { !payment.extraCategories.contains($0) }
                }
                try saveChanges()
            } catch {
                modelContext.rollback()
                throw error
            }
            return given.mapValues(\.category)
        }
        throw BatchChangeError.changed
    }

    // MARK: count this one too

    /// Lets a bank payment count beside PayPal's file, for this payment alone (`CategorySource.apart`): in `category` from
    /// now on, or in the one it has. Nil, and nothing is saved, when it has none that counts. Refused without its pair, as
    /// the screens had it for this revision: then the payment counts by itself.
    func countToo(_ id: String, in category: String? = nil, offerOnOtherSide: Set<String> = [], catalog: CategoryCatalog,
                  expectedRevision: LedgerRevision) throws -> BatchLedgerResult? {
        let transfers = catalog.transferIDs
        return try changingBankPayment(id, expectedRevision: expectedRevision) { payment in
            guard cachedDashboard?.revision == expectedRevision.revision, knownPairs[id] != nil else { throw BatchChangeError.changed }
            guard let target = category ?? payment.category, !transfers.contains(target) else {
                if category != nil { throw LedgerError.notFound }
                return false
            }
            for other in offerOnOtherSide { try setOtherSide(true, for: other, saving: false) }
            payment.category = target
            payment.categorySource = CategorySource.apart.rawValue
            payment.extraCategories.removeAll { $0 == target }
            return true
        }
    }

    /// Takes `countToo` back: the payment keeps its category as a choice by hand, and counts unless its purchase does.
    func countOnce(_ id: String, expectedRevision: LedgerRevision) throws -> BatchLedgerResult? {
        try changingBankPayment(id, expectedRevision: expectedRevision) { payment in
            guard payment.categorySource == CategorySource.apart.rawValue else { throw BatchChangeError.changed }
            payment.categorySource = CategorySource.single.rawValue
            return true
        }
    }

    /// One save with its undo; nil when `change` leaves the payment as it is.
    private func changingBankPayment(_ id: String, expectedRevision: LedgerRevision,
                                     _ change: (StoredPayment) throws -> Bool) throws -> BatchLedgerResult? {
        assert(!Thread.isMainThread)
        let observer = batchObserver()
        guard expectedRevision == observer.token else { throw BatchChangeError.changed }
        let before = try batchSnapshot()
        guard let payment = try storedPayment(id), payment.source == "bank", payment.amount.hasPrefix("-")
        else { throw BatchChangeError.invalidSelection }
        do {
            guard try change(payment) else { return nil }
            try saveChanges()
        } catch {
            modelContext.rollback()
            throw error
        }
        return BatchLedgerResult(changed: BatchCounts(bankPayments: 1), skipped: BatchCounts(),
                                 undo: BatchLedgerUndo(ledger: observer.id, revision: observer.value, before: before,
                                                       after: try batchSnapshot()))
    }
}
