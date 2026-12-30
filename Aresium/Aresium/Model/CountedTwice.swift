import Foundation
import Observation

/// Once after the update that stopped counting them twice: the bank payments to PayPal that the person had sorted into a
/// category that counts, and whose purchase in PayPal's file counts instead from now on. Months the person knows can show
/// less spending, so the Month screen says why until the list was opened. A new store and a restored one never knew the old
/// numbers, so there it says nothing.
@MainActor @Observable
final class CountedTwice {
    /// True: updated, and the pairs aren't known yet. Then the payments' ids; none once there is nothing to say any more.
    static let key = "aresium.phone.countedTwice"

    private(set) var payments: Set<String>
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        payments = Set(defaults.stringArray(forKey: Self.key) ?? [])
    }

    /// The pairs of the first count after the update are still to be named.
    var isDue: Bool { defaults.object(forKey: Self.key) as? Bool == true }

    /// At a start, before the sort: whether an earlier version has counted this store.
    func storeOpened(countedBefore: Bool) {
        guard defaults.object(forKey: Self.key) == nil else { return }
        if countedBefore { defaults.set(true, forKey: Self.key) } else { settle() }
    }

    func settle(_ payments: Set<String> = []) {
        defaults.set(payments.sorted(), forKey: Self.key)
        self.payments = payments
    }

    /// Those that still make a pair.
    func notice(in dashboard: Dashboard?) -> PaypalNotice? {
        guard !payments.isEmpty, let dashboard else { return nil }
        return PaypalNotice(kind: .pairs, ids: payments).remaining(in: dashboard)
    }
}

extension PhoneBackend {
    /// After a dashboard is shown. Without an answer it stays due for the next one. A payment in a currency that isn't counted
    /// was in no total before either.
    func nameCountedTwice() async {
        guard countedTwice.isDue, let named = await paypalPayments(today: today()), let dashboard = try? await dashboard(),
              countedTwice.isDue, !isEnded else { return }
        let sorted = Set(named.first { $0.kind == .pairs }?.sorted.keys.map(\.self) ?? [])
        countedTwice.settle(sorted.subtracting(dashboard.transactions.lazy.filter(\.isForeignCurrency).map(\.id)))
    }
}
