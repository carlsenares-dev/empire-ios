import Foundation

extension PhoneBackend {
    /// The Cash page's data: the engine's `cash` of a dashboard built now (nil only from an engine without it).
    func cash() async throws -> CashView? {
        try await dashboard().cash
    }

    /// Paid from's choices for a cash payment on `day`: the withdrawals and cash received on or before it, newest first,
    /// each with what it still holds (`besides`: the entry itself).
    func cashSources(onOrBefore day: String, besides id: String? = nil) async throws -> [CashSource] {
        guard let cash = try await cash() else { return [] }
        return CashPage(cash: cash).sources(onOrBefore: day, besides: id)
    }

    /// Keeps a hand entry (Add cash): a receipt of kind manual, cash, never joined to a bank payment. Its category is not
    /// learned for what was typed: an entry names an occasion ("Flohmarkt", "Basar") more often than a
    /// shop, and a rule from it could sort bank payments that only share a word.
    @discardableResult
    func addCashEntry(_ draft: CashEntryDraft) async throws -> LedgerReceipt {
        let entry = draft.receipt()
        let token = try await cashSourceRevision(entry.paidFrom, for: entry)
        try await ledger.addReceipt(entry, admissionRevision: token)
        try await refresh()
        return entry
    }

    /// Keeps an entry's corrected values (Edit on its page). One that was cash received and is now spent is no source
    /// any more: what was paid from it goes back to automatic.
    @discardableResult
    func updateCashEntry(_ id: String, with draft: CashEntryDraft) async throws -> LedgerReceipt {
        guard let before = try await ledger.receipt(id), before.kind == .manual else { throw LedgerError.receiptNotFound }
        var after = draft.receipt(id: id, created: before.created)
        after.categorySource = CategorySource.stored(after.categorySource, with: after.category, after: before.categorySource.rawValue)
        let token = after.paidFrom == before.paidFrom ? nil : try await cashSourceRevision(after.paidFrom, for: after)
        try await ledger.updateReceipt(after, admissionRevision: token)
        try await refresh()
        return after
    }

    /// Paid from on a cash receipt's or spent entry's page: a withdrawal or received entry, or nil (automatic).
    func setPaidFrom(_ receiptID: String, to source: String?) async throws {
        guard let receipt = try await ledger.receipt(receiptID) else { throw LedgerError.receiptNotFound }
        guard source != receipt.paidFrom else { return }
        let token = try await cashSourceRevision(source, for: receipt)
        try await ledger.setReceiptPaidFrom(receiptID, to: source, admissionRevision: token)
        try await refresh()
    }
    private func cashSourceRevision(_ source: String?, for receipt: LedgerReceipt) async throws -> LedgerRevision? {
        guard let source else { return nil }
        let dashboard = try await dashboard()
        // The sources are in the home currency: what doesn't count in it is paid from none.
        guard let cash = dashboard.cash, receipt.homeAmount(in: dashboard.homeCurrency) != nil,
              CashPage(cash: cash).sources(onOrBefore: receipt.date, besides: receipt.id).contains(where: { $0.id == source })
        else { throw LedgerError.notFound }
        return dashboard.ledgerRevision
    }

}
