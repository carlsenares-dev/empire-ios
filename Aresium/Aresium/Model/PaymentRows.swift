import Foundation

enum PaymentRowPage: Equatable {
    /// A bank payment's page (`TransactionDetailSheet`): Change, while the dashboard has categories to change to.
    case payment
    /// A receipt's or cash entry's page (`ReceiptPageSheet`), with Edit.
    case receipt(id: String)
    /// A withdrawal's covered row, the receipts that took its cash (a list: nothing to change on it).
    case covered(receiptIDs: [String])
}

/// An item of a payment row's long press: the same as a button on the row's page, opening the same window.
enum PaymentRowAction: Hashable {
    /// The payment page's Change: the change sheet (Switch or Add), and after a Switch "Also the other payments from
    /// <shop>?".
    case changeCategory
    /// In a pair the category changes nothing: the page's "Count this one too" instead (`Transaction.followsPair`).
    case countToo
    case countOnce
    case rename
    case allFromName
    /// The receipt's or entry's page's Edit: the check window, or Add cash's window, filled from it.
    case edit
    case addUp
    /// A summed row's: its payments as single rows again, in this category, every month.
    case separate
}

extension DashboardStore {
    /// The page a payment row opens. The ledger also supplies receipts and covered rows.
    func page(for transaction: Transaction) -> PaymentRowPage {
        if phone != nil, let id = transaction.receiptId { return .receipt(id: id) }
        if phone != nil, let ids = transaction.coveredBy { return .covered(receiptIDs: ids) }
        return .payment
    }

    func rowActions(for transaction: Transaction, namePage: String? = nil) -> [PaymentRowAction] {
        let allFrom: [PaymentRowAction] = nameRoute(for: transaction, namePage: namePage) == nil ? [] : [.allFromName]
        switch page(for: transaction) {
        case .payment:
            let choices = dashboard?.recategorisationChoices(amount: transaction.amount) ?? []
            return (choices.isEmpty || transaction.followsPair ? [] : [.changeCategory])
                + (transaction.paypalMark == .purchaseCounts ? [.countToo] : transaction.paypalMark == .apart ? [.countOnce] : [])
                + (offersRename(for: transaction) ? [.rename] : [])
                + allFrom
        case .receipt: return [.edit] + allFrom
        case .covered: return []
        }
    }

    /// A bank payment's page offers Rename while own names show (off, the bank's names show and a rename
    /// would not be seen). Receipts and cash entries keep their Shop (their Edit).
    func offersRename(for transaction: Transaction) -> Bool {
        phone != nil && ownNames && page(for: transaction) == .payment
    }

    func shownNameGroup(id: String, key: String?) -> PaymentNameGroup? {
        guard let key, let group = dashboard?.nameGroups?[key], group.rows.count + group.notCounted.count > 1,
              group.rows.contains(where: { $0.id == id }) || group.notCounted.contains(where: { $0.id == id })
        else { return nil }
        return group
    }

    /// The name's page a row opens with its swipe, its long press and its page's line; nil without other payments of
    /// its name, for a covered row, in the bundled sample, or on that name's own page.
    /// Where a row's "All" leads: the name's payments; from a list of one `month`, the name in that month where it has
    /// others there (`NameLink`), and only where that month's page lists this payment: one that counts on no side (on
    /// Not counted's month list) is not on it, so it leads to every month.
    func nameRoute(for transaction: Transaction, namePage: String? = nil, month: String? = nil) -> DashboardRoute? {
        guard transaction.coveredBy == nil, let key = transaction.nameKey, key != namePage,
              shownNameGroup(id: transaction.id, key: key) != nil else { return nil }
        return NameLink.route(PaymentNameRoute(key: key, title: transaction.place), month: month,
                              paymentsInMonth: month.map { namePayments(key, month: $0, listing: transaction.id) } ?? 0)
    }

    /// How many payments of the name `key` the month's page lists; 0 when it does not list the payment `listing`.
    func namePayments(_ key: String, month: String, listing id: String? = nil) -> Int {
        guard let rows = namePage(key)?.month(month)?.rows else { return 0 }
        return id.map { id in rows.contains { $0.id == id } } ?? true ? rows.count : 0
    }

    func receiptNameLine(receiptID: String, namePage: String? = nil, month: String? = nil) -> NameLine? {
        guard let row = dashboard?.transactions.first(where: { $0.receiptId == receiptID }),
              let route = nameRoute(for: row, namePage: namePage, month: month), let name = route.name,
              let group = shownNameGroup(id: row.id, key: name.key) else { return nil }
        return NameLine(route: route, group: group)
    }

    /// The Cash page's movements with the dashboard row each stands for (a withdrawal's payment, a receipt's or entry's
    /// row), so they open, long-press and swipe as a month's list does. Nil for a movement the dashboard lists nowhere
    /// (its row opens the receipt's page, without the shortcuts).
    func cashRows(_ movements: [CashMovement]) -> [CashMovementLine] {
        let transactions = dashboard?.transactions ?? []
        var payments: [String: Transaction] = [:], receipts: [String: Transaction] = [:]
        for row in transactions where row.coveredBy == nil {
            if let id = row.receiptId { receipts[id] = receipts[id] ?? row }
            else { payments[row.id] = payments[row.id] ?? row }
        }
        return movements.map { movement in
            CashMovementLine(movement: movement,
                             transaction: movement.kind == .withdrawal ? payments[movement.id] : receipts[movement.id])
        }
    }
}

/// A page's "All from <name>" card: the name's page it opens (which names the card) and its payments.
struct NameLine {
    let route: DashboardRoute
    let group: PaymentNameGroup
}

/// One row of the Cash page: the movement, and the dashboard's row for it (nil when the dashboard lists none).
struct CashMovementLine: Identifiable {
    let movement: CashMovement
    let transaction: Transaction?
    var id: String { movement.id }
}
