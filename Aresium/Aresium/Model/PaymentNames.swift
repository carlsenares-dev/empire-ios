import Foundation
import SwiftData

nonisolated enum PaymentNameScope: Sendable { case shop, payment }

nonisolated struct PaymentNameRule: Codable, Equatable, Sendable {
    let merchant: String
    let name: String
}

/// The rename window's starting values, independent of the display setting. Available for stored payments.
nonisolated struct PaymentRenameInfo: Equatable, Sendable {
    let bankName: String
    let merchantKey: String
    /// The payment's own stored name, as stored: also the bank's name kept for this payment (`keepsBankName`).
    let paymentOwnName: String?
    let shopOwnName: String?
    let otherPaymentCount: Int
    /// The own name the payment shows (`PaymentNames.shown`); nil while it shows the bank's name.
    var ownName: String? { PaymentNames.shown(payment: paymentOwnName, shop: shopOwnName, bankName: bankName) }
    var source: PaymentNameSource? {
        guard ownName != nil else { return nil }
        return paymentOwnName != nil ? .payment : .shop
    }
    var keepsBankName: Bool { paymentOwnName != nil && ownName == nil }
    /// Newest non-card bank line that itself names the shop; nil when none qualifies. Independent of Own names.
    var shopBankName: String? = nil
    /// The payment's bank text, which names the shop for a payment through a payment service.
    var bankText: String? = nil
    var bankDisplayName: String {
        PaymentNames.bankSideName(payee: bankName, text: bankText, merchant: merchantKey, shopLine: shopBankName)
    }
    /// The shop as its rows write it without a name of one's own (`bankDisplayName` made clean): what the questions
    /// about the shop's other payments call it.
    var shownBankName: String { MerchantNameRule.shown(bankDisplayName, ownName: false) }
    var shopIdentity: String = ""
    /// The merchant key names only a payment service (`ShopIdentities.serviceOnly`): there is no shop to rename.
    var namesOnlyService = false
    var canRename: Bool { true } // Only produced for a stored bank/PayPal payment.
    var canRenameShop: Bool { !merchantKey.isEmpty && !namesOnlyService }
}

nonisolated enum PaymentNames {
    static let maximumLength = 60

    /// Trim, then keep at most 60 extended grapheme clusters. Empty removes the selected scope's name.
    static func normalized(_ typed: String) -> String {
        String(typed.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumLength))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func shown(payment: String?, shop: String?, bankName: String) -> String? {
        guard let payment else { return shop }
        return payment == keptBankName(bankName) ? nil : payment
    }

    /// What Only this one stores as the payment's own name: the bank's name as a name is kept (trimmed, at most 60
    /// characters). Empty for a bank line without words, where it cannot be kept.
    static func keptBankName(_ bankName: String) -> String { normalized(bankName) }

    /// Prefixes keep a person's name, an engine shop identity and an exact bank line in separate namespaces.
    static func key(ownName: String?, merchant: String, bankName: String) -> String {
        if let ownName {
            return "own:" + ownName.folding(options: [.caseInsensitive, .diacriticInsensitive],
                                           locale: Locale(identifier: "en_US_POSIX")).precomposedStringWithCanonicalMapping
        }
        return merchant.isEmpty ? "bank:" + bankName : "merchant:" + merchant
    }

    /// Newest qualifying booking date, then later store order. A line must itself name this shop according to the
    /// engine and not be a card statement, so neither a payment service nor a payment-specific card line names the shop.
    static func bankNames(payments: [LedgerPayment], keys: [String], bankLineIdentities: [String],
                          identities: ShopIdentities) -> [String: String] {
        assert(payments.count == keys.count && keys.count == bankLineIdentities.count)
        var newest: [String: LedgerPayment] = [:]
        for ((payment, key), lineIdentity) in zip(zip(payments, keys), bankLineIdentities) where !key.isEmpty {
            let identity = identities.identity(key)
            guard !identity.isEmpty, lineIdentity == identity else { continue }
            if newest[identity].map({ $0.bookingDate <= payment.bookingDate }) ?? true { newest[identity] = payment }
        }
        return newest.mapValues(\.place)
    }

    /// The name a stored payment shows from the bank's side, before a name of one's own: its shop's newest bank line
    /// (`bankNames`, given as `shopLine`), else its payee. A payment service's own line ("Klarna Bank AB (publ)") shows
    /// the service's short name ("Klarna"). A payment whose payee is a payment service shows the shop its text names
    /// only where the engine keys it by that shop (`merchant` a shop, not a service: a German PayPal purchase), else the
    /// service's short name, so a row never shows a shop other than the one it adds up under.
    static func bankSideName(payee: String, text: String?, merchant: String, shopLine: String?) -> String {
        let line = merchant.isEmpty ? nil : shopLine.map { MerchantNameRule.service($0) ?? $0 }
        guard let service = MerchantNameRule.service(payee) else { return line ?? payee }
        guard !merchant.isEmpty, MerchantNameRule.service(merchant) == nil else { return service }
        return line ?? MerchantNameRule.paidThrough(payee: payee, text: text) ?? service
    }

    /// After the engine has finished counting: names never enter its sorting, receipt matching or cash allocation.
    static func apply(to dashboard: inout Dashboard, payments: [LedgerPayment], paymentKeys: [String], bankLineIdentities: [String],
                      receipts: [LedgerReceipt], receiptKeys: [String], rules: [String: String], identities: ShopIdentities, enabled: Bool) {
        assert(!Thread.isMainThread)
        let bank = Dictionary(uniqueKeysWithValues: zip(payments, paymentKeys).map { ($0.0.id, ($0.0, $0.1)) })
        let bankNames = bankNames(payments: payments, keys: paymentKeys, bankLineIdentities: bankLineIdentities, identities: identities)
        let shops = Dictionary(uniqueKeysWithValues: zip(receipts, receiptKeys).map { ($0.0.id, ($0.0, $0.1)) })
        for index in dashboard.transactions.indices {
            var row = dashboard.transactions[index]
            guard row.coveredBy == nil else { continue }
            if let receiptID = row.receiptId, let (receipt, merchant) = shops[receiptID] {
                // A receipt/entry keeps its editable Shop. Its identity joins the shop's bank payments.
                let own = enabled && !merchant.isEmpty ? rules[merchant] : nil
                row.nameKey = key(ownName: own, merchant: identities.identity(merchant), bankName: receipt.shop ?? row.place)
                if !receipt.teachesShop || !identities.canLearn(merchant) { dashboard.teachesNothingIds.insert(row.id) }
                row.namesOnlyService = identities.serviceOnly.contains(merchant) ? true : nil
            } else if let (payment, merchant) = bank[row.id] {
                if !identities.canLearn(merchant) { dashboard.teachesNothingIds.insert(row.id) }
                row.namesOnlyService = identities.namesOnlyService(merchant, payee: payment.place) ? true : nil
                row.ledgerSequence = payment.sequence
                row.fixedCostKey = key(ownName: nil, merchant: merchant, bankName: payment.place)
                let own = enabled ? shown(payment: payment.ownName, shop: rules[merchant], bankName: payment.place) : nil
                let line = merchant.isEmpty ? nil : bankNames[identities.identity(merchant)]
                row.place = own ?? bankSideName(payee: payment.place, text: payment.text, merchant: merchant, shopLine: line)
                row.bankName = row.place == payment.place ? nil : payment.place
                row.isOwnName = own != nil
                row.ownNameSource = own == nil ? nil : payment.ownName == own ? .payment : .shop
                // By the engine's shop identity only; `bankSideName` shows a shop only where the engine keys by it.
                row.nameKey = key(ownName: own, merchant: identities.identity(merchant), bankName: payment.place)
            }
            dashboard.transactions[index] = row
        }
        if var cash = dashboard.cash {
            for index in cash.movements.indices {
                let movement = cash.movements[index]
                guard movement.kind == .withdrawal, let (payment, merchant) = bank[movement.id] else { continue }
                let own = enabled ? shown(payment: payment.ownName, shop: rules[merchant], bankName: payment.place) : nil
                let line = merchant.isEmpty ? nil : bankNames[identities.identity(merchant)]
                cash.movements[index].place = own
                    ?? bankSideName(payee: payment.place, text: payment.text, merchant: merchant, shopLine: line)
            }
            dashboard.cash = cash
        }
        var grouped: [String: [Transaction]] = [:], notCounted: [String: [Transaction]] = [:]
        let transfers = dashboard.transferNames
        for row in dashboard.transactions {
            guard row.coveredBy == nil, let key = row.nameKey else { continue }
            if !row.categoriesIn.isEmpty || !row.incomeBuckets.isEmpty { grouped[key, default: []].append(row) }
            else if row.isNotCounted(transfers) { notCounted[key, default: []].append(row) }
        }
        let emptyMonths = Dictionary(uniqueKeysWithValues: dashboard.months.map { ($0.key, PaymentNameAmounts()) })
        // Stable ties preserve the engine's import order on the same day.
        func newestFirst(_ rows: [Transaction]) -> [Transaction] {
            rows.enumerated().sorted {
                $0.element.date == $1.element.date ? $0.offset < $1.offset : $0.element.date > $1.element.date
            }.map(\.element)
        }
        let keys = Set(grouped.keys).union(notCounted.keys)
        dashboard.nameGroups = Dictionary(uniqueKeysWithValues: keys.map { key in
            let rows = grouped[key] ?? []
            var total = PaymentNameAmounts()
            var months = emptyMonths
            // Integer cents match the dashboard's euro precision without accumulating floating point errors.
            var out = 0, incoming = 0
            var monthOut: [String: Int] = [:], monthIn: [String: Int] = [:]
            for row in rows {
                let cents = Int((abs(row.countedAmount) * 100).rounded())
                if row.amount < 0 { out += cents; monthOut[row.month, default: 0] += cents }
                else { incoming += cents; monthIn[row.month, default: 0] += cents }
            }
            total.moneyOut = Double(out) / 100
            total.moneyIn = Double(incoming) / 100
            for month in months.keys {
                months[month] = PaymentNameAmounts(moneyOut: Double(monthOut[month, default: 0]) / 100,
                                                  moneyIn: Double(monthIn[month, default: 0]) / 100)
            }
            let sorted = newestFirst(rows), besides = newestFirst(notCounted[key] ?? [])
            // Keep every searchable spelling, including own names hidden by the display setting or an override.
            var names: [String] = []
            var seen = Set<String>()
            func add(_ name: String?) {
                if let name, !name.isEmpty, seen.insert(name).inserted { names.append(name) }
            }
            for row in sorted + besides {
                add(row.place)
                if let (payment, merchant) = bank[row.id] {
                    add(payment.place)
                    add(payment.ownName)
                    add(rules[merchant])
                } else if let receiptID = row.receiptId, let (_, merchant) = shops[receiptID] {
                    add(rules[merchant])
                }
            }
            return (key, PaymentNameGroup(rows: sorted, amounts: total, months: months, names: names, notCounted: besides))
        })
    }
}

nonisolated extension ShopSnapshot {
    /// Each shop's newest bank line that names it, by shop identity (`PaymentNames.bankNames`).
    func shopLines() -> [String: String] {
        PaymentNames.bankNames(payments: payments, keys: paymentKeys, bankLineIdentities: bankLineIdentities, identities: shops)
    }

    /// The shop of the payment at `index` as its row writes it without a name of one's own (`PaymentNames.bankSideName`
    /// made clean): what a question about the shop's other payments calls it. `lines` is `shopLines()`.
    func shownShop(at index: Int, lines: [String: String]) -> String {
        let payment = payments[index], key = paymentKeys[index]
        let name = PaymentNames.bankSideName(payee: payment.place, text: payment.text, merchant: key,
                                             shopLine: key.isEmpty ? nil : lines[shops.identity(key)])
        return MerchantNameRule.shown(name, ownName: false)
    }
}

extension PhoneLedger {
    func namedDetail(id: String, engine: AresiumEngine, catalog: CategoryCatalog,
                     language: AppLanguage, enabled: Bool) async throws -> TransactionDetail {
        guard let payment = try countedPayment(id) else { throw LedgerError.notFound }
        let token = batchObserver().token
        let info = try await renameInfo(id: id, engine: engine)
        guard token == batchObserver().token else { throw BatchChangeError.changed }
        return try PickerTiming.measure("names.detail") {
            let list = PhoneCategoryList(catalog: catalog, chosen: try chosen(), language: language)
            var detail = PhoneDashboard.detail(payment, account: try account(payment.account), list: list)
            let own = enabled ? info.ownName : nil
            detail.place = own ?? info.bankDisplayName
            detail.bankName = detail.place == info.bankName ? nil : info.bankName
            detail.isOwnName = own != nil
            detail.ownNameSource = own == nil ? nil : info.source
            detail.nameKey = PaymentNames.key(ownName: own, merchant: info.shopIdentity, bankName: info.bankName)
            return detail
        }
    }

    func paymentNames() throws -> [PaymentNameRule] {
        try fetch(FetchDescriptor<StoredPaymentName>(sortBy: [SortDescriptor(\.merchant)]))
            .map { PaymentNameRule(merchant: $0.merchant, name: $0.name) }
    }

    /// Fetching, key construction, counting and the lifetime of the full payment array stay on the ledger worker.
    func renameInfo(id: String, engine: AresiumEngine) async throws -> PaymentRenameInfo {
        assert(!Thread.isMainThread)
        let counted = try countedPayments()
        let snapshot = try await shopSnapshot(engine: engine)
        guard counted.token == batchObserver().token, counted.ids.contains(id) else { throw LedgerError.notFound }
        guard let index = snapshot.payments.firstIndex(where: { $0.id == id }) else { throw LedgerError.notFound }
        let payment = snapshot.payments[index]
        let merchant = snapshot.paymentKeys[index]
        let identity = snapshot.shops.identity(merchant)
        let rule = snapshot.shops.names(snapshot.names)[merchant]
        // A key without a shop identity is its own shop (`ShopIdentities.ruleIdentity`), as its rule is.
        let shop = snapshot.shops.ruleIdentity(merchant)
        let count = !snapshot.shops.canLearn(merchant) ? 0 : zip(snapshot.payments, snapshot.paymentKeys).filter {
            $0.0.id != id && snapshot.shops.canLearn($0.1) && snapshot.shops.ruleIdentity($0.1) == shop
        }.count
        let indices = snapshot.payments.indices.filter { counted.ids.contains(snapshot.payments[$0].id) }
        let shopName = PaymentNames.bankNames(payments: indices.map { snapshot.payments[$0] },
                                              keys: indices.map { snapshot.paymentKeys[$0] },
                                              bankLineIdentities: indices.map { snapshot.bankLineIdentities[$0] },
                                              identities: snapshot.shops)[identity]
        return PaymentRenameInfo(bankName: payment.place, merchantKey: merchant, paymentOwnName: payment.ownName,
                                 shopOwnName: rule, otherPaymentCount: count,
                                 shopBankName: merchant.isEmpty ? nil : shopName, bankText: payment.text,
                                 shopIdentity: identity, namesOnlyService: snapshot.serviceOnly.contains(id))
    }

    /// A payment's manual correction becomes the rule of its key where none is stored. The key's last correction counts; one
    /// that counts in the totals is left out where a rule of the shop already covers the key, one that leaves them never is
    /// (`ShopIdentities.categories`).
    /// Engine revisions can shorten foreign-card keys. Keep absent shops, and move only obsolete name keys to
    /// their longest current whole-word prefix. An existing current rule wins; lexical old-key order breaks ties.
    /// A key that names only a payment service gets nothing: no manual correction is replayed into a rule for it, and
    /// no name or mark of an absent shop ("sumup *fiktiv cafe") moves to its bare "sumup".
    func rebuildMerchantRules(engine: AresiumEngine) async throws {
        assert(!Thread.isMainThread)
        for _ in 0..<3 {
            if try await rebuildMerchantRulesIfCurrent(engine: engine) { return }
        }
        throw BatchChangeError.changed
    }

    private func rebuildMerchantRulesIfCurrent(engine: AresiumEngine) async throws -> Bool {
        let observer = batchObserver(), revision = observer.value
        let all = try allStoredPayments()
        let saved = try learned()
        let keys = try await engine.merchantKeys(all.map { $0.sorting(raw: false) })
        let current = Set(keys.filter { !$0.isEmpty })
        let teachable = current.subtracting(try await engine.serviceOnlyKeys(current.sorted()))
        let catalog = try await engine.catalog(), transfers = catalog.transferIDs
        var corrections: [String: String] = [:]
        for (payment, key) in zip(all, keys) where payment.categorySource == .manual && saved[key] == nil && teachable.contains(key) {
            corrections[key] = payment.category
        }
        if !saved.isEmpty, corrections.values.contains(where: { !transfers.contains($0) }) {
            let offered = Set(PhoneCategoryList(catalog: catalog, chosen: try chosen()).sortingIDs)
            let covered = try await engine.shops(Array(Set(keys).union(saved.keys)).sorted())
                .categories(learned: saved, offered: offered, transfers: transfers)
            corrections = corrections.filter { covered[$0.key] == nil || transfers.contains($0.value) }
        }
        guard observer.value == revision else { return false }
        do {
            try updateRules(corrections)
            let candidates = teachable.sorted { $0.count == $1.count ? $0 < $1 : $0.count > $1.count }
            let stored = try fetch(FetchDescriptor<StoredPaymentName>(sortBy: [SortDescriptor(\.merchant)]))
            var occupied = Set(stored.map(\.merchant))
            for rule in stored where !current.contains(rule.merchant) {
                guard let key = candidates.first(where: { rule.merchant.hasPrefix($0 + " ") }) else { continue }
                if !occupied.contains(key) {
                    modelContext.insert(StoredPaymentName(merchant: key, name: rule.name))
                    occupied.insert(key)
                }
                modelContext.delete(rule)
            }
            try moveFixedCostMarks(current: current, to: teachable)
            try saveChanges()
        } catch {
            modelContext.rollback()
            throw error
        }
        return true
    }

    func rename(id: String, name: String, scope: PaymentNameScope, engine: AresiumEngine) async throws {
        assert(!Thread.isMainThread)
        guard try countedPayment(id) != nil else { throw LedgerError.notFound }
        let normalized = PickerTiming.measure("names.normalize") { PaymentNames.normalized(name) }
        switch scope {
        case .payment:
            let stored = try fetch(FetchDescriptor<StoredPayment>(predicate: #Predicate { $0.id == id })).first
            stored?.ownName = normalized.isEmpty ? nil : normalized
        case .shop:
            let snapshot = try await shopSnapshot(engine: engine)
            guard let index = snapshot.payments.firstIndex(where: { $0.id == id }) else { throw LedgerError.notFound }
            let merchant = snapshot.paymentKeys[index]
            guard snapshot.shops.canLearn(merchant) else { throw LedgerError.notFound }
            let identity = snapshot.shops.ruleIdentity(merchant)
            let rules = try fetch(FetchDescriptor<StoredPaymentName>())
            for rule in rules where rule.merchant != merchant && snapshot.shops.canLearn(rule.merchant)
                && snapshot.shops.ruleIdentity(rule.merchant) == identity {
                modelContext.delete(rule)
            }
            let stored = rules.first { $0.merchant == merchant }
            if normalized.isEmpty {
                if let stored { modelContext.delete(stored) }
            } else if let stored { stored.name = normalized }
            else { modelContext.insert(StoredPaymentName(merchant: merchant, name: normalized)) }
        }
        try saveChanges()
    }
}

extension PhoneBackend {
    static let ownNamesKey = "aresium.ownNames"

    func renameInfo(id: String) async throws -> PaymentRenameInfo { try await ledger.renameInfo(id: id, engine: engine) }

    /// Save only; the detail store rebuilds the dashboard as category changes do.
    func rename(id: String, name: String, scope: PaymentNameScope) async throws -> TransactionDetail {
        try await ledger.rename(id: id, name: name, scope: scope, engine: engine)
        try await refresh()
        return try await transactionDetail(id: id)
    }
}

extension DashboardStore {
    var ownNames: Bool { phone?.ownNames ?? true }

    /// Settings must use this call so the dashboard and widget rebuild after the preference changes.
    func setOwnNames(_ enabled: Bool) async {
        guard let phone, phone.ownNames != enabled else { return }
        phone.setOwnNames(enabled)
        await reloadAfterTransactionChange()
    }

    /// O(1) access to the group built with the dashboard; nil for excluded rows and the bundled sample.
    /// Search hits and name routes already carry the opaque group key.
    func nameGroup(_ key: String) -> PaymentNameGroup? { dashboard?.nameGroups?[key] }

    func nameGroup(for transaction: Transaction) -> PaymentNameGroup? {
        transaction.nameKey.flatMap { nameGroup($0) }
    }
}
