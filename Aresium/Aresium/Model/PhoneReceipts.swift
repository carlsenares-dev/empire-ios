import Foundation

/// What the check window saves.
nonisolated struct ReceiptDraft: Equatable, Sendable {
    var date: String
    var time: String?
    var shop: String?
    var total: Double
    var currency: String
    /// A cash receipt in another currency: what it cost in `homeAmountCurrency`.
    var euroAmount: Double?
    var method: ReceiptMethod
    var category: String?
    var categorySource: CategorySource
    var rows: [String]
    var from: String
    /// The shop's name as the engine read it (nil: none read): a name the person typed instead is remembered for it.
    var shopAsRead: String? = nil
    /// The currency `euroAmount` was typed in (ISO 4217); nil: euros.
    var homeAmountCurrency: String? = nil
    /// A saved receipt's total and cost where the person left them as they were: they go back exactly as stored,
    /// whatever a window makes of them.
    var storedTotal: StoredAmount? = nil
    var storedCost: StoredAmount? = nil

    /// An amount as the store has it: its text, and its currency (nil: none kept, which is euros).
    struct StoredAmount: Equatable, Sendable {
        let text: String?
        let currency: String?
    }

    func receipt(id: String = UUID().uuidString, created: Date = .now) -> LedgerReceipt {
        LedgerReceipt(id: id, date: date, time: time, shop: shop.flatMap { $0.isEmpty ? nil : $0 },
                      total: storedTotal?.text ?? ReceiptAmount.stored(total, currency: currency),
                      currency: storedTotal?.currency ?? currency.uppercased(),
                      euroAmount: cost.text, method: method,
                      category: category, categorySource: category == nil ? .none : categorySource, rows: rows,
                      from: from, paymentID: nil, created: created,
                      shopAsRead: shopAsRead.flatMap { $0.isEmpty ? nil : $0 },
                      homeAmountCurrency: cost.currency)
    }

    /// Only cash in another currency has a cost of its own.
    private var cost: StoredAmount {
        if let storedCost { return storedCost }
        let typedIn = CountedCurrency.code(homeAmountCurrency ?? ReceiptAmount.euro)
        guard let euroAmount, method == .cash, CountedCurrency.code(currency) != typedIn else {
            return StoredAmount(text: nil, currency: nil)
        }
        return StoredAmount(text: ReceiptAmount.stored(euroAmount), currency: typedIn == ReceiptAmount.euro ? nil : typedIn)
    }
}

nonisolated enum ReceiptEdit {
    static func matchesAgain(_ before: LedgerReceipt, _ after: LedgerReceipt) -> Bool {
        before.total != after.total || before.date != after.date || before.currency != after.currency
            || before.method != after.method
    }
}

/// A bank payment offered for a receipt, and why it is asked about (nil: offered by hand, "Join with a payment…").
nonisolated struct ReceiptOption: Identifiable, Equatable, Sendable {
    let payment: LedgerPayment
    let candidate: ReceiptCandidate?
    var id: String { payment.id }
}

/// "Is this the same payment?": a card receipt and the bank payments it may belong to.
nonisolated struct ReceiptQuestion: Identifiable, Equatable, Sendable {
    let receipt: LedgerReceipt
    var options: [ReceiptOption]
    var presentationID = UUID()
    var refusal: ReceiptRefusal?
    var ledgerRevision: LedgerRevision? = nil
    var admissionRevision: UInt64? = nil
    var id: String { receipt.id }

    /// The line under an offered payment: what differs from the receipt, in the receipt's currency.
    func difference(_ option: ReceiptOption, home: HomeCurrency = .current, language: AppLanguage = .current) -> String? {
        ReceiptWording.difference(option.candidate, sameAmount: options.filter { $0.candidate?.why == .severalSame }.count,
                                  receiptCurrency: receipt.currency, home: home, language: language)
    }
}

nonisolated enum ReceiptRefusal: Equatable, Sendable {
    case joined, changed, taken
}

nonisolated enum ReceiptChoice: Equatable, Sendable {
    case joined(LedgerPayment, gaveCategory: Bool)
    case alreadyJoined, declined
    case refused(ReceiptRefusal)
}

nonisolated enum ReceiptAnswer: Equatable, Sendable {
    case joined, declined
    case refused(ReceiptRefusal, ReceiptQuestion?)

    var question: ReceiptQuestion? {
        if case .refused(_, let question) = self { return question }
        return nil
    }

    var line: String {
        switch self {
        case .joined: ReceiptWording.answered(joined: true)
        case .declined: ReceiptWording.answered(joined: false)
        case .refused(let reason, let question): ReceiptWording.refused(reason, hasOptions: question != nil)
        }
    }
}

/// What saving a receipt led to.
nonisolated enum ReceiptSaved: Equatable, Sendable {
    /// A card receipt joined to its bank payment at once (the one exact match); `gaveCategory`: the payment was not
    /// sorted and took the receipt's category.
    case joined(LedgerPayment, gaveCategory: Bool)
    /// A card receipt with bank payments to ask about.
    case question(ReceiptQuestion)
    /// A card receipt whose payment is not in the store yet.
    case waiting
    /// A cash receipt.
    case cash
    /// A saved receipt corrected without matching it again (its shop, category or euro amount changed).
    case updated
    /// The receipt was deleted while it was being matched.
    case removed
}

/// What matching the waiting card receipts after a bank import did.
nonisolated struct ReceiptMatchRound: Equatable, Sendable {
    /// Receipt id → the payment it joined.
    var joined: [String: String] = [:]
    var questions: [ReceiptQuestion] = []
}

extension PhoneBackend {
    // MARK: reading

    /// The engine's reading of what Vision saw. A receipt that names no currency is read in the home currency, and the
    /// reading always says where its currency came from: an answer without that is no evidence.
    func readReceipt(_ capture: ReceiptCapture) async throws -> ReceiptReading {
        var reading = try await engine.readReceipt(capture, assumedCurrency: ledger.countedHome().code)
        reading.currencySource = reading.currencySource ?? .unknown
        return reading
    }

    // MARK: keeping

    func receipts() async throws -> [LedgerReceipt] { try await ledger.receipts() }

    func receipt(_ id: String) async throws -> LedgerReceipt? { try await ledger.receipt(id) }

    /// The receipt joined to a payment (its page's Receipt section).
    func receipt(joinedTo paymentID: String) async throws -> LedgerReceipt? { try await ledger.receipt(joinedTo: paymentID) }

    /// Keeps a checked receipt. A category the person picked themselves teaches Aresium the shop. A card receipt is
    /// then matched to the stored payments: one exact match joins at once, candidates are asked, none waits.
    func saveReceipt(_ draft: ReceiptDraft) async throws -> ReceiptSaved {
        #if DEBUG
        try await beforeWork?(.saveReceipt)
        #endif
        let receipt = draft.receipt()
        let learning = try await learnShop(of: receipt, category: draft.categorySource == .manual ? receipt.category : nil,
                                           matching: true)
        try await ledger.addReceipt(receipt, learning: learning)
        if let change = ShopNames.change(read: receipt.shopAsRead, saved: receipt.shop) { try await ledger.apply(change) }
        let matched = try await matchSaved(receipt.id)
        if case .joined = matched { await handOverCategories() }
        try await refresh()
        return try await ledger.receiptSaved(receipt.id, matched: matched)
    }

    func updateReceipt(_ id: String, with draft: ReceiptDraft) async throws -> ReceiptSaved {
        guard let before = try await ledger.receipt(id) else { throw LedgerError.receiptNotFound }
        var after = draft.receipt(id: id, created: before.created)
        after.direction = before.direction
        after.kind = before.kind
        after.categorySource = CategorySource.stored(after.categorySource, with: after.category, after: before.categorySource.rawValue)
        let teaching = draft.categorySource == .manual && after.category != before.category ? after.category : nil
        let matching = ReceiptEdit.matchesAgain(before, after)
        after.paymentID = matching ? nil : before.paymentID
        let learning = try await learnShop(of: after, category: teaching, matching: matching)
        #if DEBUG
        try await beforeWork?(.updateReceipt)
        #endif
        let replaced = try await ledger.updateReceipt(after, learning: learning)
        let again = ReceiptEdit.matchesAgain(replaced, after)
        if again { retireReceiptQuestions(for: replaced) }
        if after.shop != replaced.shop, let change = ShopNames.change(read: replaced.shopAsRead, saved: after.shop) {
            try await ledger.apply(change)
        }
        // A payment left without the category it had from the receipt is sorted again with the others not sorted.
        if replaced.paymentID != nil, again || after.category == nil { try await sort() }
        let matched = again ? try await matchSaved(id) : .updated
        if case .joined = matched { await handOverCategories() }
        try await refresh()
        return try await ledger.receiptSaved(id, matched: matched)
    }

    /// The name the person gave a shop read as `read` before (`ShopNames`), if they corrected it.
    func correctedShopName(read: String?) async throws -> String? {
        guard let read else { return nil }
        let key = ShopNames.key(read)
        guard !key.isEmpty else { return nil }
        return try await ledger.shopName(read: key)
    }

    /// The category Aresium learned for a shop (a receipt's category picked by hand, or a Switch of one of its bank
    /// payments), when that category is on the person's list.
    func learnedCategory(forShop shop: String?) async throws -> String? {
        guard let shop = shop?.trimmingCharacters(in: .whitespacesAndNewlines), !shop.isEmpty else { return nil }
        let list = try await categories(), home = try await ledger.countedHome()
        return try await ledger.learnedCategory(for: Self.shopPayment(shop, total: 0, currency: home.code,
                                                                     date: ReceiptDay.day(.now), home: home),
                                                engine: engine, catalog: list.catalog)
    }

    /// One exact match may join automatically. A refused write starts over with a fresh receipt and payments.
    private func matchSaved(_ id: String, among fresh: Set<String>? = nil) async throws -> ReceiptSaved {
        for _ in 0..<3 {
            let revision = receiptQuestionRevision
            let admission = await ledger.importAdmissionRevision
            guard let receipt = try await ledger.receipt(id), receipt.state == .waiting else { break }
            let match = try await match(receipt, declined: receipt.declined)
            if let exact = match.exact {
                guard fresh?.contains(exact) ?? true else { return .waiting }
                #if DEBUG
                try await beforeReceiptJoin?(receipt, exact)
                #endif
                try Task.checkCancellation()
                let choice = try await ledger.applyReceiptChoice(receipt, paymentID: exact, automatically: true, engine: engine)
                if case .joined(let payment, let gaveCategory) = choice {
                    retireReceiptQuestions(for: receipt)
                    return .joined(payment, gaveCategory: gaveCategory)
                }
            } else if let options = try await options(for: receipt, match: match),
                      admission == (await ledger.importAdmissionRevision), revision == receiptQuestionRevision {
                guard options.contains(where: { fresh?.contains($0.id) ?? true }) else { return .waiting }
                return .question(ReceiptQuestion(receipt: receipt, options: options, admissionRevision: admission))
            }
        }
        return .waiting
    }

    /// A refusal can offer a new choice, including the engine's exact payment. It never joins by itself here.
    @discardableResult
    func answer(_ question: ReceiptQuestion, with paymentID: String?) async throws -> ReceiptAnswer {
        // Keep the open sheet available for a replacement while its answer is being checked.
        answeringReceiptQuestions.insert(question.presentationID)
        defer { answeringReceiptQuestions.remove(question.presentationID) }
        #if DEBUG
        try await beforeWork?(.answerReceipt)
        #endif
        let choice = try await ledger.applyReceiptChoice(question.receipt, paymentID: paymentID,
                                                         declining: question.options.map(\.id), expectedRevision: question.ledgerRevision,
                                                         expectedAdmissionRevision: question.admissionRevision, engine: engine)
        switch choice {
        case .refused(let reason):
            var next: ReceiptQuestion?
            if reason != .joined, var offer = try await receiptOffer(question.id, byHand: false), !offer.options.isEmpty {
                offer.presentationID = question.presentationID
                offer.refusal = reason
                next = offer
            }
            if let index = receiptQuestions.firstIndex(where: { $0.presentationID == question.presentationID }) {
                if let next { receiptQuestions[index] = next }
                else { receiptQuestions.remove(at: index) }
            }
            return .refused(reason, next)
        case .joined, .alreadyJoined, .declined:
            if choice != .declined { await handOverCategories() }
            #if DEBUG
            try await beforeWork?(.refreshReceiptAnswer)
            #endif
            try await refresh()
            dismissQuestion(question)
            retireReceiptQuestions(for: question.receipt)
            return choice == .declined ? .declined : .joined
        }
    }

    /// The question about a receipt was closed without an answer: it is not asked again for this import.
    func dismissQuestion(_ question: ReceiptQuestion) {
        receiptQuestions.removeAll { $0.presentationID == question.presentationID }
    }

    private func retireReceiptQuestions(for receipt: LedgerReceipt) {
        receiptQuestionRevision += 1
        receiptQuestions.removeAll {
            $0.id == receipt.id && !answeringReceiptQuestions.contains($0.presentationID)
                && !ReceiptEdit.matchesAgain($0.receipt, receipt)
        }
    }

    /// Joins by hand using the receipt the list was loaded for.
    @discardableResult
    func join(receipt: LedgerReceipt, to paymentID: String, expectedRevision: LedgerRevision? = nil) async throws -> ReceiptChoice {
        #if DEBUG
        try await beforeWork?(.joinReceipt)
        #endif
        let choice = try await ledger.applyReceiptChoice(receipt, paymentID: paymentID, expectedRevision: expectedRevision, engine: engine)
        switch choice {
        case .joined, .alreadyJoined:
            retireReceiptQuestions(for: receipt)
            await handOverCategories()
            try await refresh()
        case .refused, .declined: break
        }
        return choice
    }

    /// Unjoins by hand: the receipt waits again; a category its payment took from it goes, and the payment is sorted
    /// again with the others not sorted.
    func unjoin(receipt receiptID: String) async throws {
        try await ledger.unjoin(receiptID)
        try await sort()
        try await refresh()
    }

    /// Deletes a receipt: unjoined first (as above), and the cash it covered is uncovered.
    func deleteReceipt(_ receiptID: String) async throws {
        try await ledger.deleteReceipt(receiptID)
        receiptQuestionRevision += 1
        receiptQuestions.removeAll { $0.id == receiptID && !answeringReceiptQuestions.contains($0.presentationID) }
        try await sort()
        try await refresh()
    }

    /// The receipt's category, changed by the person: Aresium learns its shop, as a Switch does (not for a hand entry,
    /// `addCashEntry`).
    func setReceiptCategory(_ receiptID: String, to category: String?) async throws {
        guard let receipt = try await ledger.receipt(receiptID) else { throw LedgerError.receiptNotFound }
        let learning = try await learnShop(of: receipt, category: category)
        try await ledger.setReceiptCategory(receiptID, category: category, source: .manual, learning: learning)
        try await refresh()
    }

    /// The payments "Join with a payment…" offers: the engine's (exact first, then its candidates); when it has none,
    /// the money going out from the receipt's day to 7 days later that no other receipt has, nearest day first.
    func joinOptions(for receiptID: String) async throws -> ReceiptQuestion? {
        try await receiptOffer(receiptID, byHand: true)
    }

    private func receiptOffer(_ id: String, byHand: Bool) async throws -> ReceiptQuestion? {
        let observer = await ledger.batchObserver()
        for _ in 0..<3 {
            let token = observer.token
            let revision = receiptQuestionRevision
            guard let receipt = try await ledger.receipt(id), receipt.state == .waiting else { return nil }
            let match = try await match(receipt, declined: byHand ? [] : receipt.declined, countedOnly: true)
            if let options = try await options(for: receipt, match: match, byHand: byHand),
               revision == receiptQuestionRevision, token == observer.token {
                return ReceiptQuestion(receipt: receipt, options: options, ledgerRevision: token)
            }
        }
        return nil
    }

    /// Before saving (the check window): whether the stored payments hold a match for these values, exact or asked
    /// about. Card is then chosen when the receipt did not say card or cash.
    func hasMatch(date: String, total: Double, currency: String, shop: String?) async throws -> Bool {
        let draft = ReceiptDraft(date: date, shop: shop, total: total, currency: currency, method: .card,
                                 categorySource: .none, rows: [], from: "text")
        let match = try await match(draft.receipt(), declined: [])
        return match.exact != nil || !match.candidates.isEmpty
    }

    // MARK: after a bank import

    /// Matches the receipts that were waiting when the import began this round.
    func matchWaitingReceipts(among fresh: Set<String>? = nil) async throws -> ReceiptMatchRound {
        var round = ReceiptMatchRound()
        for receipt in try await ledger.receipts() where receipt.state == .waiting {
            let revision = receiptQuestionRevision
            switch try await matchSaved(receipt.id, among: fresh) {
            case .joined(let payment, _):
                round.joined[receipt.id] = payment.id
            case .question(let question):
                guard revision == receiptQuestionRevision else { continue }
                round.questions.append(question)
                if !receiptQuestions.contains(where: { $0.id == question.id }) {
                    receiptQuestions.append(question)
                }
            default: break
            }
        }
        return round
    }

    // MARK: helpers

    /// `matchReceipt` over every stored payment; `taken` are the payments other receipts have and the declined ones.
    private func match(_ receipt: LedgerReceipt, declined: [String], countedOnly: Bool = false) async throws -> ReceiptMatch {
        let input = try await ledger.receiptMatchInput(receipt, declined: declined, countedOnly: countedOnly)
        return try await engine.matchReceipt(input.receipt, payments: input.payments, taken: input.taken)
    }

    private func options(for receipt: LedgerReceipt, match: ReceiptMatch, byHand: Bool = false) async throws -> [ReceiptOption]? {
        let ids = match.candidates.map(\.id) + (match.exact.map { [$0] } ?? [])
        guard let available = try await ledger.availableReceiptPayments(receipt, byHand: byHand,
                                                                        ids: byHand ? nil : ids) else { return nil }
        if !ids.isEmpty, available.isEmpty { return nil }
        let payments = Dictionary(uniqueKeysWithValues: available.map { ($0.id, $0) })
        let counted = try await ledger.countedPayments().ids
        var options = match.candidates.compactMap { candidate in
            counted.contains(candidate.id) ? payments[candidate.id].map { ReceiptOption(payment: $0, candidate: candidate) } : nil
        }
        if let exact = match.exact, counted.contains(exact), let payment = payments[exact] {
            options.insert(ReceiptOption(payment: payment, candidate: nil), at: 0)
        }
        guard byHand, options.isEmpty, let day = ReceiptDay.date(receipt.date) else { return options }
        return available.compactMap { payment -> (Int, ReceiptOption)? in
            guard payment.amountValue < 0, let booked = ReceiptDay.date(payment.bookingDate),
                  let days = ReceiptDay.calendar.dateComponents([.day], from: day, to: booked).day, (0...7).contains(days)
            else { return nil }
            return (days, ReceiptOption(payment: payment, candidate: nil))
        }
        .sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// Teaches Aresium the receipt's shop (`learn`, as a Switch does with a payment's merchant). What it teaches depends
    /// on the payment it belongs to; `matching`: it is matched right after this and joins an exact payment by itself.
    private func learnShop(of receipt: LedgerReceipt, category: String?, matching: Bool = false) async throws -> ReceiptLearning? {
        guard let category, receipt.teachesShop, let shop = receipt.shop, !shop.isEmpty else { return nil }
        let payment = Self.shopPayment(shop, total: receipt.totalValue, currency: receipt.currency, date: receipt.date,
                                       home: try await ledger.countedHome())
        let joined = matching && receipt.state == .waiting ? try await match(receipt, declined: []).exact : receipt.paymentID
        return try await ledger.receiptLearning(payment, category: category, joinedTo: joined, engine: engine)
    }

    /// A shop as the sorting rules see a payment of it imported now: the merchant a receipt teaches and looks up.
    private static func shopPayment(_ shop: String, total: Double, currency: String, date: String,
                                    home: HomeCurrency) -> SortingPayment {
        SortingPayment(counterparty: shop, description: shop, source: "bank", account: "receipt", amount: -total,
                       currency: currency, date: date, homeAtImport: home.code)
    }
}

extension PhoneLedger {
    /// `applyReceiptChoice` for the app: also finds out whether a preset that leaves the totals holds for the payment.
    func applyReceiptChoice(_ asMatched: LedgerReceipt, paymentID: String?, declining: [String] = [],
                            automatically: Bool = false, expectedRevision: LedgerRevision? = nil,
                            expectedAdmissionRevision: UInt64? = nil, engine: AresiumEngine) async throws -> ReceiptChoice {
        let observer = batchObserver()
        for _ in 0..<3 {
            let token = observer.token
            let sameKey = try await presetNeedsSameKey(asMatched.id) ? sharesKey(asMatched.id, with: paymentID, engine: engine) : false
            guard token == observer.token else { continue }
            return try applyReceiptChoice(asMatched, paymentID: paymentID, declining: declining, automatically: automatically,
                                          expectedRevision: expectedRevision,
                                          expectedAdmissionRevision: expectedAdmissionRevision, sameKey: sameKey)
        }
        throw BatchChangeError.changed
    }

    private func presetNeedsSameKey(_ receiptID: String) throws -> Bool {
        try receipt(receiptID).map { Self.needsSameKey($0, transfers: transferCategoryIDs) } ?? false
    }

    /// A receipt's category that was preset from a learned choice leaving the totals: it holds for that merchant key only,
    /// and only while the key has the rule (`sharesKey`).
    nonisolated static func needsSameKey(_ receipt: LedgerReceipt, transfers: Set<String>) -> Bool {
        receipt.categorySource == .learned && receipt.category.map(transfers.contains) == true
    }

    private func sharesKey(_ receiptID: String, with paymentID: String?, engine: AresiumEngine) async throws -> Bool {
        guard let paymentID, let payment = try allStoredPayment(paymentID),
              let receipt = try receipt(receiptID) else { return false }
        let keys = try await engine.merchantKeys([receipt.sorting, payment.sorting(raw: false)])
        guard keys.count == 2, !keys[0].isEmpty, keys[0] == keys[1] else { return false }
        // The preset may come from the shop's name before the person corrected it, or from a rule that has gone since.
        return try learned()[keys[0]] == receipt.category
    }
}

/// Receipt days (`YYYY-MM-DD`) as dates and back, in the Gregorian calendar of the iPhone's time zone (the day the
/// person paid, as the date picker shows it).
nonisolated enum ReceiptDay {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// Noon of that day (so a time zone change never moves it to another day); nil when it is not a day.
    static func date(_ day: String) -> Date? {
        guard LedgerExport.isDay(String(day.prefix(10))) else { return nil }
        let parts = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    static func day(_ date: Date) -> String { LedgerExport.day(date, calendar: calendar) }

    /// Days since 1970 for a `YYYY-MM-DD` day (the engine's `dayNumber`), nil when it is not one.
    static func number(_ day: String) -> Int? {
        let parts = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        return Int((date.timeIntervalSince1970 / 86_400).rounded())
    }
}

/// The words for receipts (English here, German in the catalog): pure, so tests pin both languages.
nonisolated enum ReceiptWording {
    /// Where a receipt stands, in one line.
    static func state(_ state: ReceiptState, language: AppLanguage = .current) -> String {
        switch state {
        case .joined: language.string("Counted as its bank payment")
        case .waiting: language.string("Waiting for the bank statement")
        case .cash: language.string("Paid in cash")
        }
    }

    /// What differs between a receipt and a payment it is asked about. `sameAmount`: how many payments have the
    /// receipt's exact amount. An amount is written in the receipt's currency (the engine compares only payments in it).
    static func difference(_ candidate: ReceiptCandidate?, sameAmount: Int, receiptCurrency: String? = nil,
                           home: HomeCurrency = .current, language: AppLanguage = .current) -> String? {
        guard let candidate else { return nil }
        switch candidate.why {
        case .severalSame:
            return language.string("One of \(max(sameAmount, 2)) payments with this amount")
        case .otherCurrency:
            return language.string("Paid in another currency")
        case .amountDiffers:
            let code = CountedCurrency.code(receiptCurrency ?? home.code)
            guard let difference = candidate.difference,
                  abs(difference) >= (HomeCurrency(code) ?? .euro).smallestShown else { return nil }
            let money = home.counts(code) ? Money.precise(abs(difference), currency: home, rounding: .halfEven, language: language)
                : ForeignMoney.amount(abs(difference), code: code, language: language)
            return difference > 0 ? language.string("\(money) more: cash back or a tip?")
                                  : language.string("\(money) less than the receipt")
        }
    }

    /// The line after saving, in the import's result banner.
    static func saved(_ saved: ReceiptSaved, language: AppLanguage = .current) -> String {
        switch saved {
        case .joined: language.string("Receipt saved. It belongs to a bank payment and counts once.")
        case .waiting, .question: language.string("Receipt saved. It waits for the bank statement.")
        case .cash, .updated: language.string("Receipt saved.")
        case .removed: language.string("This receipt is no longer on this iPhone.")
        }
    }

    static func refused(_ reason: ReceiptRefusal, hasOptions: Bool, language: AppLanguage = .current) -> String {
        switch (reason, hasOptions) {
        case (.taken, true): language.string("That payment belongs to another receipt now. Choose another one.")
        case (.taken, false): language.string("That payment belongs to another receipt now. Nothing was joined.")
        case (.changed, true): language.string("This receipt was changed in the meantime. These payments fit it now.")
        case (.changed, false): language.string("This receipt was changed in the meantime. Nothing was joined.")
        case (.joined, _): language.string("This receipt already belongs to a bank payment. Nothing was changed.")
        }
    }

    /// After "Is this the same payment?".
    static func answered(joined: Bool, language: AppLanguage = .current) -> String {
        joined ? language.string("Receipt saved. It belongs to a bank payment and counts once.")
               : language.string("Receipt saved. It waits for the bank statement.")
    }
}
