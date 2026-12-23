import Foundation

/// One choice of a category, worked out once for one state of the ledger: what it teaches, which other payments an answer
/// takes along and the numbers the question shows. A payment's page, a selection, Add and Edit where the category itself
/// changes, Quick sort and receipts all ask for it (`ShopSnapshot.choice`); none decides any of this for itself. Which keys
/// it covers is `ShopIdentities.keys(coveredBy:)`.
nonisolated struct CategoryChoice: Sendable {
    let target: String
    /// It leaves the totals (Savings & investing, Own transfers) and so holds for exactly the names it was made for.
    let leavesTotals: Bool
    /// The merchant keys of the payments and receipts the person chose, where a key can learn: taught by the choice itself.
    let chosen: Set<String>
    /// Every key it covers, `chosen` among them: taught by All and by "These and new ones".
    let keys: [String]
    /// The payment services ("klarna") whose rule from before ends with it: the person gives one of their payments another
    /// category by hand. Nothing is taught in its place, and no other payment changes.
    var ended: Set<String> = []
    /// The other payments All moves, and those of them that are not sorted yet ("These and new ones").
    var moving: Set<String> = []
    var unsorted: Set<String> = []
    /// Something it covers was chosen differently before, so it asks even when no other payment would move.
    var conflicts = false
    /// The shops it is about, and those with payments to move; each with the name the question calls it.
    var shops: Set<ShopIdentities.RuleIdentity> = []
    var movingShops: Set<ShopIdentities.RuleIdentity> = []
    var titles: [ShopIdentities.RuleIdentity: String] = [:]

    var rules: [String: String] { Self.rules(keys, target) }
    var chosenRules: [String: String] { Self.rules(chosen, target) }

    static func rules(_ keys: some Sequence<String>, _ category: String) -> [String: String] {
        Dictionary(keys.map { ($0, category) }, uniquingKeysWith: { first, _ in first })
    }

    /// The question about the others; nil when there is nothing to ask. `atOnce` (Quick sort) has taught the choice
    /// already and asks nobody: what is left is taking the shop's other payments along, which a choice that leaves the
    /// totals never does by itself. `switching`: the chosen payments, which an answer makes a choice for the shop.
    func question(category name: String, switching: Set<String>, atOnce: Bool) -> BatchFollowUpPlan? {
        guard atOnce ? !moving.isEmpty && !leavesTotals : !moving.isEmpty || conflicts else { return nil }
        let asked = moving.isEmpty ? shops : movingShops
        return BatchFollowUpPlan(ids: moving, keys: keys, unsortedIDs: unsorted, switching: switching, target: target,
                                 categoryName: name, shopCount: asked.count,
                                 shop: asked.count == 1 ? asked.first.flatMap { titles[$0] } : nil,
                                 learnsMultipleShops: shops.count > 1, exactNames: leavesTotals)
    }
}

nonisolated extension ShopSnapshot {
    /// The choice of `category` made for payments and receipts with the keys `chosen`; `selected` are the rows the person
    /// changes with it, `changing` the bank payments among them that take it as their category. `spreads` false: it stays
    /// on those keys (a receipt whose payment names only a payment service).
    func choice(of category: String, madeFor chosen: Set<String>, besides selected: Set<String> = [],
                changing: Set<String> = [], spreads: Bool = true) -> CategoryChoice {
        let own = chosen.filter(shops.canLearn)
        let keys = spreads ? shops.keys(coveredBy: category, chosenFor: own, learned: learned, transfers: transfers) : own.sorted()
        var choice = CategoryChoice(target: category, leavesTotals: transfers.contains(category), chosen: own, keys: keys)
        choice.ended = endedRules(by: category, changing: changing)
        guard !keys.isEmpty else { return choice }
        choice.shops = Set(own.map(shops.ruleIdentity))
        choice.conflicts = keys.contains { key in learned[key].map { $0 != category } ?? false }
        let covered = Set(keys), lines = shopLines()
        // One exact name is called as the bank writes it for that payment, not as the shop's newest line does.
        let names = choice.leavesTotals ? Dictionary(grouping: keys, by: shops.ruleIdentity) : [:]
        for (index, (payment, key)) in zip(payments, paymentKeys).enumerated() where covered.contains(key) {
            let shop = shops.ruleIdentity(key)
            choice.titles[shop] = shownShop(at: index, lines: names[shop]?.count == 1 ? [:] : lines)
            guard !selected.contains(payment.id) else { continue }
            if payment.categorySource == .manual || payment.categorySource == .single, payment.category != category {
                choice.conflicts = true
            }
            guard !CategorySource.keeps(payment.categorySource.rawValue),
                  payment.categorySource != .structural, payment.category != CategoryCatalog.ownTransfers,
                  payment.category != category else { continue }
            choice.moving.insert(payment.id)
            if payment.category == nil { choice.unsorted.insert(payment.id) }
            choice.movingShops.insert(shop)
        }
        for (receipt, key) in zip(receipts, receiptKeys) where receipt.kind == .receipt && covered.contains(key) {
            let shop = shops.ruleIdentity(key)
            if choice.titles[shop] == nil { choice.titles[shop] = receipt.shop }
            if !selected.contains(receipt.id), receipt.categorySource == .manual || receipt.categorySource == .single,
               receipt.category != category { choice.conflicts = true }
        }
        return choice
    }

    /// A key that names only a payment service can't be taught any more, so a rule it has from before could never be
    /// changed. It ends when a payment with exactly that key gets a category other than its own and the rule's.
    private func endedRules(by category: String, changing: Set<String>) -> Set<String> {
        guard !changing.isEmpty else { return [] }
        return Set(zip(payments, paymentKeys).compactMap { payment, key in
            guard changing.contains(payment.id), shops.serviceOnly.contains(key), payment.category != category,
                  let rule = learned[key], rule != category else { return nil }
            return key
        })
    }
}
