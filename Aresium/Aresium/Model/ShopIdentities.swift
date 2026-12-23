import Foundation

/// A job's complete merchant universe. Unknown shop identities depend on the supplied keys, so every lookup uses
/// payments, receipts and both kinds of stored rule together. Stored rules and exports remain merchant-keyed.
nonisolated struct ShopIdentities: Sendable {
    let byKey: [String: String]
    /// The keys that name only a payment service ("sumup", "klarna bank ab (publ)"): any shop paid through it can be
    /// behind one. A choice for such a payment is for that payment alone, so these keys never get a rule or a name,
    /// neither for themselves nor as a spelling of a shop. Rules and names they have from before still apply.
    var serviceOnly: Set<String> = []
    /// The keys that only cash entered by hand has: made of what the person typed for an occasion, never of a bank's
    /// line, so no choice is learned under one. They still take part in the grouping of names.
    var typedOnly: Set<String> = []

    func identity(_ key: String) -> String { byKey[key] ?? "" }

    enum RuleIdentity: Hashable {
        case shop(String), exact(String)
    }

    /// The engine also uses exact rules for nonempty keys that have no grouped identity.
    func ruleIdentity(_ key: String) -> RuleIdentity {
        let shop = identity(key)
        return shop.isEmpty ? .exact(key) : .shop(shop)
    }

    /// Whether a choice made for a payment with this key can hold for others: it has a key, and the key names a shop.
    func canLearn(_ key: String) -> Bool { !key.isEmpty && !serviceOnly.contains(key) }

    /// Whether a bank payment with this key names only a payment service. Most services are their payments' key; a PayPal
    /// line that names no seller has no key at all, so there its payee tells it from another line without one.
    func namesOnlyService(_ key: String, payee: String) -> Bool {
        key.isEmpty ? MerchantNameRule.startsWithService(payee) : serviceOnly.contains(key)
    }

    // Learned categories follow the engine's `sortPayments` (docs/merchant-keys.md there). One that counts reaches the
    // shop's other spellings. One that leaves the totals (Savings & investing, Own transfers: `transfers`, the catalog's
    // `transferIDs`) holds for exactly the merchant key it was chosen for: it may be the shop's bank or card bill, and
    // purchases there must not drop out of the totals unseen. The next two functions are the only place for that rule.

    /// Every key a choice of `category` covers when the person made it for payments with the keys `chosen`. These always
    /// take it. A counting choice also reaches the shop's other keys, but none whose own rule leaves the totals.
    func keys(coveredBy category: String, chosenFor chosen: Set<String>, learned: [String: String],
              transfers: Set<String>) -> [String] {
        let own = chosen.filter(canLearn)
        guard !own.isEmpty, !transfers.contains(category) else { return own.sorted() }
        let shops = Set(own.map(ruleIdentity))
        let others = byKey.keys.filter { key in
            canLearn(key) && !typedOnly.contains(key) && shops.contains(ruleIdentity(key))
                && learned[key].map(transfers.contains) != true
        }
        return own.union(others).sorted()
    }

    /// The learned category that applies to each key: its own rule first, and one of a category that isn't offered (any
    /// more) blocks the others; without a rule of its own, the lexical first offered and counting one of its shop.
    func categories(learned: [String: String], offered: Set<String>, transfers: Set<String>) -> [String: String] {
        let counting = learned.filter { offered.contains($0.value) && !transfers.contains($0.value) }
        return spread(own: learned, counting).filter { offered.contains($0.value) }
    }

    /// The name of one's own that applies to each key: its own first, then the lexical first one of its shop.
    func names(_ rules: [String: String]) -> [String: String] { spread(own: rules, rules) }

    private func spread(own: [String: String], _ shared: [String: String]) -> [String: String] {
        guard !own.isEmpty else { return [:] }
        var byShop: [String: String] = [:]
        for (key, value) in shared.sorted(by: { $0.key < $1.key }) {
            let shop = identity(key)
            if !shop.isEmpty, byShop[shop] == nil { byShop[shop] = value }
        }
        return byKey.reduce(into: [:]) { result, item in
            guard !item.key.isEmpty else { return }
            result[item.key] = own[item.key] ?? byShop[item.value]
        }
    }
}

nonisolated struct ShopSnapshot: Sendable {
    /// The ledger's state it was read from.
    let revision: LedgerRevision
    let payments: [LedgerPayment]
    let receipts: [LedgerReceipt]
    let paymentKeys: [String]
    let receiptKeys: [String]
    /// Identity of each eligible place-alone line, in payment order; empty for card-statement lines.
    let bankLineIdentities: [String]
    let names: [String: String]
    let learned: [String: String]
    let shops: ShopIdentities
    /// The payments and receipts whose own merchant key names only a payment service (`ShopIdentities.serviceOnly`).
    let serviceOnly: Set<String>
    /// The categories that leave the totals (`CategoryCatalog.transferIDs`).
    let transfers: Set<String>
}

extension LedgerReceipt {
    /// The receipt's shop as the sorting rules see a payment there: its merchant key is the shop's.
    nonisolated var sorting: SortingPayment {
        SortingPayment(counterparty: shop, description: shop ?? "", source: "bank", account: "receipt",
                       amount: -totalValue, currency: currency, date: date)
    }
}

nonisolated struct ReceiptLearning: Sendable {
    let revision: UInt64
    let rules: [String: String]
}

extension PhoneLedger {
    /// One identity bridge call per job, over distinct keys only; large arrays stay on the ledger executor.
    func shopSnapshot(engine: AresiumEngine, including extraKeys: [String] = [],
                      counted: CountedPayments? = nil) async throws -> ShopSnapshot {
        assert(!Thread.isMainThread)
        let token = batchObserver().token
        if let counted, counted.token != token { throw BatchChangeError.changed }
        let payments = try PickerTiming.measure("names.snapshot") { try counted?.rows ?? self.allStoredPayments() }
        let receipts = try receipts().filter { receipt in
            receipt.paymentID.map { counted?.ids.contains($0) ?? true } ?? true
        }
        let names = Dictionary(uniqueKeysWithValues: try paymentNames().map { ($0.merchant, $0.name) })
        let learned = try learned()
        let input = payments.map { $0.sorting(raw: false) } + receipts.map(\.sorting)
        // Ask the engine about the displayed bank lines too: a payment service can name the actual shop only in
        // the description. Batch keys and the engine's card-statement checks with the full payments in one call.
        let lines = payments.map {
            SortingPayment(counterparty: $0.place, description: "", source: $0.source, account: $0.account,
                           amount: $0.amountValue, currency: $0.currency, date: $0.bookingDate)
        }
        let checked = try await engine.nameKeys(input, lines: lines)
        let paymentKeys = Array(checked.keys.prefix(payments.count))
        let receiptKeys = Array(checked.keys.dropFirst(payments.count))
        let lineKeys = checked.lineKeys
        let current = Set(paymentKeys + receiptKeys + names.keys + learned.keys + extraKeys)
        let typed = zip(receipts, receiptKeys).filter { $0.0.kind == .manual }.map(\.1)
        let typedOnly: Set<String> = typed.isEmpty ? [] : Set(typed).subtracting(paymentKeys)
            .subtracting(zip(receipts, receiptKeys).filter { $0.0.kind == .receipt }.map(\.1))
            .subtracting(names.keys).subtracting(learned.keys).subtracting(extraKeys)
        let distinct = Array(current.union(lineKeys)).sorted()
        let shops = try await engine.shops(distinct)
        let byKey = shops.byKey
        guard token == batchObserver().token else { throw BatchChangeError.changed }
        return ShopSnapshot(revision: token, payments: payments, receipts: receipts,
                            paymentKeys: paymentKeys, receiptKeys: receiptKeys,
                            bankLineIdentities: zip(lineKeys, checked.cardLines).map { $0.1 ? "" : byKey[$0.0] ?? "" },
                            names: names, learned: learned,
                            // Line-only probes check display names; they must not create learned/name rule keys.
                            shops: ShopIdentities(byKey: byKey.filter { current.contains($0.key) },
                                                  serviceOnly: shops.serviceOnly.intersection(current),
                                                  typedOnly: typedOnly),
                            serviceOnly: Set(zip(payments.map(\.id) + receipts.map(\.id), checked.keys)
                                .filter { shops.serviceOnly.contains($0.1) }.map(\.0)),
                            transfers: transferCategoryIDs)
    }

    /// What a receipt's category teaches (`CategoryChoice`, made for the receipt's own shop key). The receipt of a payment
    /// that names only a payment service (`paymentID`) teaches its key alone, a receipt whose shop is such a service nothing.
    func receiptLearning(_ payment: SortingPayment, category: String, joinedTo paymentID: String?,
                         engine: AresiumEngine) async throws -> ReceiptLearning? {
        guard let key = try await engine.merchantKeys([payment]).first, !key.isEmpty else { return nil }
        let snapshot = try await shopSnapshot(engine: engine, including: [key])
        let choice = snapshot.choice(of: category, madeFor: [key],
                                     spreads: paymentID.map(snapshot.serviceOnly.contains) != true)
        guard !choice.keys.isEmpty else { return nil }
        return ReceiptLearning(revision: snapshot.revision.revision, rules: choice.rules)
    }

    /// The learned category for one shop (a receipt's preset). As the engine's `sortPayments` does for one payment:
    /// identities over this key and the learned keys only, so opening a receipt never reads every stored payment.
    func learnedCategory(for payment: SortingPayment, engine: AresiumEngine, catalog: CategoryCatalog) async throws -> String? {
        assert(!Thread.isMainThread)
        guard let key = try await engine.merchantKeys([payment]).first, !key.isEmpty else { return nil }
        let learned = try learned()
        let allowed = Set(PhoneCategoryList(catalog: catalog, chosen: try chosen()).sortingIDs)
        let distinct = Array(Set(learned.keys).union([key])).sorted()
        let shops = try await engine.shops(distinct)
        return shops.categories(learned: learned, offered: allowed, transfers: catalog.transferIDs)[key]
    }
}
