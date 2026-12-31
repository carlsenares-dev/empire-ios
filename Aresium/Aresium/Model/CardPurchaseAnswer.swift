import Foundation

/// A phone preference. The ledger and its export never store this answer.
nonisolated enum CardPurchaseAnswer: Codable, Equatable, Sendable {
    case no
    /// `knownAccounts`: the ones that counted when it was given. Any other can be the card's own or pay one of the cards.
    case account(id: String, knownAccounts: Set<String>)

    static let key = "aresium.cardPurchasesPaidFrom"

    /// The bank and card accounts an answer is given and checked with. PayPal's own is none of them.
    nonisolated struct Accounts: Equatable, Sendable {
        let stored: Set<String>
        /// Those with an import that isn't left out.
        let counting: Set<String>

        init(stored: some Sequence<String>, counting: some Sequence<String>) {
            self.stored = Set(stored.filter { $0 != "paypal" })
            self.counting = Set(counting.filter { $0 != "paypal" })
        }
    }

    /// An answer for this account, or No without one; nil when the account isn't stored.
    static func given(for id: String?, among accounts: Accounts) -> Self? {
        guard let id else { return .no }
        guard accounts.stored.contains(id) else { return nil }
        return .account(id: id, knownAccounts: accounts.counting.union([id]))
    }

    /// The answer as it holds with these accounts; whoever uses one asks here. nil, so the question comes again: its account
    /// is gone, or one counts that it wasn't given with. A known account that is left out stays known, one that is gone
    /// is forgotten, as a new one can get the same id.
    func kept(with accounts: Accounts) -> Self? {
        guard case let .account(id, known) = self else { return self }
        guard accounts.stored.contains(id), accounts.counting.isSubset(of: known) else { return nil }
        return .account(id: id, knownAccounts: known.intersection(accounts.stored))
    }

    var accountID: String? {
        if case let .account(id, _) = self { return id }
        return nil
    }

    static func read(from defaults: UserDefaults) -> Self? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }

    static func write(_ answer: Self?, to defaults: UserDefaults) {
        if let answer, let data = try? JSONEncoder().encode(answer) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}
