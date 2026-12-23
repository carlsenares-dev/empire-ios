import Foundation
import Observation

/// How a receipt reads on its page and in lists (pure, so tests pin both languages).
nonisolated enum ReceiptPageWording {
    /// The shop, or "Receipt" when none was read or typed; a hand entry what was typed, or "Cash spent" / "Cash
    /// received".
    static func title(_ receipt: LedgerReceipt, language: AppLanguage = .current) -> String {
        if receipt.kind == .manual { return CashWording.entryTitle(receipt, language: language) }
        return receipt.shop ?? language.string("Receipt")
    }

    /// Where a receipt stands, in one line; a hand entry says what it is.
    static func standing(_ receipt: LedgerReceipt, language: AppLanguage = .current) -> String {
        guard receipt.kind == .manual else { return ReceiptWording.state(receipt.state, language: language) }
        return receipt.direction == .in ? language.string("Cash received") : language.string("Cash, entered by hand")
    }

    static func method(_ method: ReceiptMethod, language: AppLanguage = .current) -> String {
        method == .card ? language.string("Card") : language.string("Cash")
    }

    /// The line under a receipt page's method: where a card receipt stands, or "Entered by hand"; none for a cash
    /// receipt, whose state ("Paid in cash") would only say the method ("Paid by: Cash") again.
    static func methodNote(_ receipt: LedgerReceipt, language: AppLanguage = .current) -> String? {
        if receipt.kind == .manual { return language.string("Entered by hand") }
        return receipt.state == .cash ? nil : ReceiptWording.state(receipt.state, language: language)
    }

    static func shortDate(_ day: String, language: AppLanguage = .current) -> String {
        guard let date = ReceiptDay.date(day) else { return day }
        let calendar = ReceiptDay.calendar
        return DayWording.unbroken(date.formatted(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale,
                                                                   calendar: calendar, timeZone: calendar.timeZone)
            .day().month(.abbreviated).year()))
    }

    /// Where the receipt stands (or how it was paid), then its day: "Paid in cash, 19 Dec 2026".
    static func line(_ receipt: LedgerReceipt, withState: Bool, language: AppLanguage = .current) -> String {
        let fact = withState || receipt.kind == .manual ? standing(receipt, language: language)
                                                         : method(receipt.method, language: language)
        return fact + ", " + shortDate(receipt.date, language: language)
    }

    static func amount(_ receipt: LedgerReceipt, home: HomeCurrency = .current, language: AppLanguage = .current) -> String {
        let sign = receipt.direction == .in ? 1.0 : -1.0
        if receipt.isIn(home) { return Money.transaction(sign * receipt.totalValue, currency: home, language: language) }
        return (sign < 0 ? "−" : "+") + ForeignMoney.amount(receipt.totalValue, code: receipt.currency, language: language)
    }

    /// What a cash receipt in another currency cost at home: "€14.56 in euros", in another home currency the amount alone,
    /// in a former one with its code ("GBP 11.20"). nil without such a cost.
    static func homeAmount(_ receipt: LedgerReceipt, home: HomeCurrency = .current, language: AppLanguage = .current) -> String? {
        let code = receipt.costCurrency
        guard receipt.method == .cash, let cost = receipt.euroAmount.flatMap(Double.init),
              code != CountedCurrency.code(receipt.currency) else { return nil }
        guard home.counts(code) else { return ForeignMoney.amount(cost, code: code, language: language) }
        let amount = Money.precise(cost, currency: home, rounding: .halfEven, language: language)
        return home == .euro ? language.string("\(amount) in euros") : amount
    }

    /// What cash received still holds: what its movement says, in the home currency. Without one it holds all of it, in its
    /// own currency.
    static func left(_ receipt: LedgerReceipt, movement: CashMovement?, home: HomeCurrency = .current,
                     language: AppLanguage = .current) -> String {
        if let left = movement?.left { return Money.precise(left, currency: home, language: language) }
        if receipt.isIn(home) { return Money.precise(receipt.totalValue, currency: home, language: language) }
        return ForeignMoney.amount(receipt.totalValue, code: CountedCurrency.code(receipt.currency), language: language)
    }
}

/// How the dashboard's payment list names receipt and entry rows: a receipt (its shop) with where it stands, a hand
/// entry with what it is, and a withdrawal's covered row ("Accounted for": the part of it spent with receipts or entries
/// and counted in their categories) in the app's language (the engine names it in English). `movement`: the row's cash
/// movement on the Cash page, which tells a hand entry from a cash receipt.
nonisolated enum ReceiptRowWording {
    static func title(_ transaction: Transaction, movement: CashMovement? = nil, language: AppLanguage = .current) -> String {
        if transaction.coveredBy != nil { return language.string("Accounted for") }
        if transaction.receiptId != nil, transaction.place.isEmpty {
            if transaction.amount > 0 { return language.string("Cash received") }
            return movement?.kind == .manual ? language.string("Cash spent") : language.string("Receipt")
        }
        return transaction.place
    }

    static func line(_ transaction: Transaction, movement: CashMovement? = nil, language: AppLanguage = .current) -> String {
        if transaction.coveredBy != nil { return language.string("Counted where it was spent") }
        if transaction.receiptId != nil {
            if transaction.amount > 0 { return language.string("Cash received") }
            if movement?.kind == .manual { return language.string("Cash, entered by hand") }
            return ReceiptWording.state(transaction.isWaitingReceipt ? .waiting : .cash, language: language)
        }
        return transaction.city
    }
}

@MainActor @Observable
final class ReceiptPageModel: Identifiable {
    /// Edit's sheet: the check window, then, when the corrected values have bank payments to ask about, the question.
    struct Editing: Identifiable {
        enum Phase {
            case checking(ReceiptCheckModel)
            case asking(ReceiptQuestion)
            /// A hand entry: the Add cash window filled from it.
            case entry(CashEntryModel)
        }
        let id = UUID()
        var phase: Phase
    }

    /// What the page is doing after a tap, so that button shows the spinner.
    enum Work: Equatable {
        case edit, paidFrom, category, unjoin, delete
        /// Join with a payment…: the payment tapped.
        case join(String)
    }

    let id: String
    @ObservationIgnored let phone: PhoneBackend
    private(set) var receipt: LedgerReceipt?
    /// The Cash page's data, for a cash receipt's or entry's Paid from (or what a received entry still holds).
    private(set) var cash: CashPage?
    /// Cash was spent in the receipt's currency.
    private var isSpentFrom = false
    /// What the store counts in.
    private(set) var home: HomeCurrency = .current
    /// The bank payment it is joined to.
    private(set) var payment: LedgerPayment?
    private(set) var paymentLeftOut = false
    private(set) var choices: [ReceiptCheckModel.Choice] = []
    /// "Join with a payment…": the payments offered (nil until asked for).
    private(set) var joinList: ReceiptQuestion?
    private(set) var notice: String?
    /// The work under way (nil: none).
    private(set) var working: Work?
    var isWorking: Bool { working != nil }
    private(set) var problem: String?
    /// Deleted: the page closes.
    private(set) var isDeleted = false
    /// Edit's sheet while it is open.
    private(set) var editing: Editing?
    /// Edit was opened from a payment list or detail and needs a receipt page to show its result.
    private(set) var showsEditResult = false
    @ObservationIgnored private let changed: () async -> Void

    init(id: String, phone: PhoneBackend, changed: @escaping () async -> Void) {
        self.id = id
        self.phone = phone
        self.changed = changed
    }

    var categoryName: String? {
        guard let receipt else { return nil }
        return choices.first { $0.id == receipt.category }?.name
    }

    func load() async {
        do {
            let observer = await phone.ledger.batchObserver()
            for _ in 0..<3 {
                let token = observer.token
                let stored = try await phone.ledger.receiptWithBooking(id)
                let list = try await phone.categories()
                let available = CashCategories.choices(list, for: stored.receipt?.kind == .manual ? stored.receipt?.direction : nil)
                let view = stored.receipt?.method == .cash ? try await phone.cash().map(CashPage.init) : nil
                let counted = try await phone.ledger.countedHome()
                let spends = stored.receipt?.direction == .in ? try await phone.receipts().contains {
                    $0.method == .cash && $0.direction == .out
                        && CountedCurrency.code($0.currency) == CountedCurrency.code(stored.receipt?.currency ?? "")
                } : false
                let published = observer.publish(at: token) {
                    receipt = stored.receipt
                    payment = stored.booking
                    paymentLeftOut = stored.leftOut
                    choices = available
                    cash = view
                    home = counted
                    isSpentFrom = spends
                    if receipt == nil { problem = LedgerError.receiptNotFound.localizedDescription }
                }
                if published { return }
            }
            throw BatchChangeError.changed
        } catch {
            problem = error.ledgerFailureMessage
        }
    }

    // MARK: cash

    /// Cash going out (a cash receipt, a spent entry) that counts in the home currency, as its sources do: it has Paid
    /// from. One in another currency keeps the source it has.
    var hasPaidFrom: Bool {
        guard let receipt, receipt.method == .cash, receipt.direction == .out else { return false }
        return receipt.homeAmount(in: home) != nil
    }

    /// This receipt's movement on the Cash page (nil for a card receipt or one in another currency).
    var movement: CashMovement? { cash?.movement(id) }

    /// What cash received still holds can be said: its movement says it, or none of its currency was spent. Without a
    /// movement the app doesn't know what the spending took from it.
    var knowsWhatIsLeft: Bool { movement?.left != nil || !isSpentFrom }

    /// Paid from's choice in words: Automatic, or the source chosen.
    var paidFromChoice: String {
        CashWording.choice(receipt?.paidFrom.flatMap { cash?.movement($0) }.map(CashSource.init))
    }

    /// Where the engine took the cash from: "From the withdrawal of 18 Oct", "From cash not recorded here".
    var paidFromLine: String? {
        guard let movement, let cash else { return nil }
        return CashWording.paidFrom(movement, in: cash)
    }

    /// Paid from's choices: withdrawals and cash received on or before the receipt's day, newest first.
    var sources: [CashSource] {
        guard let receipt, let cash else { return [] }
        return cash.sources(onOrBefore: receipt.date, besides: id)
    }

    func setPaidFrom(_ source: String?) async {
        guard source != receipt?.paidFrom else { return }
        await work(.paidFrom) { try await self.phone.setPaidFrom(self.id, to: source) }
    }

    func setCategory(_ category: String?) async {
        guard category != receipt?.category else { return }
        await work(.category) { try await self.phone.setReceiptCategory(self.id, to: category) }
    }

    /// False when the receipt no longer waits and the list should close.
    func loadJoinOptions() async -> Bool {
        joinList = nil
        notice = nil
        problem = nil
        do {
            joinList = try await phone.joinOptions(for: id)
            if joinList == nil { await load() }
            return joinList != nil
        } catch {
            problem = error.ledgerFailureMessage
            return true
        }
    }

    /// True when the list should close.
    func join(_ paymentID: String) async -> Bool {
        guard !isWorking, let list = joinList, list.options.contains(where: { $0.id == paymentID }) else { return false }
        working = .join(paymentID)
        notice = nil
        problem = nil
        defer { working = nil }
        #if DEBUG
        await DebugLaunch.holdWork()
        #endif
        do {
            let choice = try await phone.join(receipt: list.receipt, to: paymentID, expectedRevision: list.ledgerRevision)
            if case .refused(let reason) = choice {
                if var next = try await phone.joinOptions(for: id) {
                    next.refusal = reason
                    joinList = next
                    await load()
                    return false
                }
                await load()
                notice = ReceiptWording.refused(reason, hasOptions: false)
            } else {
                await changed()
                await load()
            }
            joinList = nil
            return true
        } catch {
            problem = error.ledgerFailureMessage
            return false
        }
    }

    func unjoin() async {
        await work(.unjoin) { try await self.phone.unjoin(receipt: self.id) }
    }

    func delete() async {
        await work(.delete, reload: false) { try await self.phone.deleteReceipt(self.id) }
        if problem == nil { isDeleted = true }
    }

    // MARK: Edit

    /// Opens Edit: the check window with the receipt as stored now.
    func beginEdit() async {
        guard editing == nil, !isWorking else { return }
        working = .edit
        notice = nil
        problem = nil
        defer { working = nil }
        do {
            guard let stored = try await phone.receipt(id) else { throw LedgerError.receiptNotFound }
            if stored.kind == .manual {
                let entry = CashEntryModel(editing: stored, phone: phone)
                await entry.load()
                editing = Editing(phase: .entry(entry))
                return
            }
            let check = ReceiptCheckModel(editing: stored, phone: phone, home: try await phone.ledger.countedHome())
            await check.load()
            editing = Editing(phase: .checking(check))
        } catch {
            problem = error.ledgerFailureMessage
        }
    }

    /// Save in Edit: kept (`PhoneBackend.updateReceipt`); with bank payments to ask about, the question follows in the
    /// same sheet, else it closes and the page shows the receipt as it is now.
    func saveEdit(_ check: ReceiptCheckModel) async {
        guard let saved = await check.save() else { return }
        if case let .question(question) = saved {
            editing?.phase = .asking(question)
        } else {
            await finishEdit()
        }
    }

    /// Save in an entry's Edit: kept, and the sheet closes.
    func saveEntry(_ entry: CashEntryModel) async {
        guard await entry.save() != nil else { return }
        await finishEdit()
    }

    /// "Is this the same payment?" after Edit: a payment, or nil ("None of these": it waits).
    func answerEdit(_ question: ReceiptQuestion, with paymentID: String?) async {
        problem = nil
        do {
            let result = try await phone.answer(question, with: paymentID)
            if let next = result.question {
                editing?.phase = .asking(next)
            } else if case .refused = result {
                await changed()
                await load()
                notice = result.line
                showsEditResult = true
                editing = nil
            } else {
                await finishEdit()
            }
        } catch {
            problem = error.ledgerFailureMessage
        }
    }

    /// Edit's sheet closed (Cancel, or the question swiped away: the receipt waits). Anything saved already stays.
    @discardableResult
    func endEdit() -> Task<Void, Never>? {
        guard let editing else { return nil }
        self.editing = nil
        // The corrected values were kept before the question: the page and the dashboard show them.
        if case .asking = editing.phase { return Task { await changed(); await load() } }
        return nil
    }

    #if DEBUG
    /// Screenshots: a total typed into Edit's window (`-editReceiptTotal`).
    func debugType(total: String?) {
        guard let total, case .checking(let check)? = editing?.phase else { return }
        check.totalText = total
    }
    #endif

    private func finishEdit() async {
        editing = nil
        await changed()
        await load()
    }

    private func work(_ kind: Work, reload: Bool = true, _ change: @escaping () async throws -> Void) async {
        guard !isWorking else { return }
        working = kind
        notice = nil
        problem = nil
        defer { working = nil }
        #if DEBUG
        await DebugLaunch.holdWork()
        #endif
        do {
            try await change()
            await changed()
            if reload { await load() }
        } catch {
            problem = error.ledgerFailureMessage
        }
    }
}

private extension Optional {
    func asyncMap<T>(_ transform: (Wrapped) async throws -> T) async rethrows -> T? {
        guard let self else { return nil }
        return try await transform(self)
    }
}
