import Foundation
import Observation

@MainActor @Observable
final class ReceiptCheckModel {
    enum Field: String, CaseIterable, Identifiable, Sendable {
        case shop, date, total, method
        var id: String { rawValue }
    }

    /// How a field came from the reading.
    enum Mark: Equatable, Sendable {
        /// From the register's code or a clear line.
        case sure
        /// Read, but the engine is not sure of it.
        case unsure
        /// Not found on the receipt.
        case missing
        /// The shop's name as the person corrected it for this reading before (`ShopNames`): nothing to check.
        case corrected
    }

    /// A category the receipt can go to: one of the person's (or Not sorted, `id` nil).
    struct Choice: Identifiable, Equatable {
        let id: String?
        let name: String
        let look: CategoryLook?
    }

    /// The currencies always offered beside the total (`currencyChoices`).
    static let currencies = ["EUR", "GBP", "USD", "CAD", "AUD", "CHF", "SEK", "NOK", "DKK", "PLN", "CZK", "HUF"]

    let reading: ReceiptReading
    /// Editing a saved receipt (nil: checking a new reading).
    let editing: LedgerReceipt?
    @ObservationIgnored let phone: PhoneBackend
    /// What the store counts in.
    let home: HomeCurrency
    var shop: String
    var date: Date
    var totalText: String
    /// ISO 4217; nil until chosen when the receipt's currency is undecided.
    var currency: String? { didSet { rewriteTotal(from: oldValue) } }
    /// A total with a third decimal whose currency was changed to one without: it stays in sight and is no total there.
    private var heldTotal: String?
    var method: ReceiptMethod?
    /// The field under the total: what cash in another currency cost, in `homeAmountCurrency`.
    var homeText: String {
        get { keepsFormerCost ? formerCostText : homeCostText }
        set { if keepsFormerCost { formerCostText = newValue } else { homeCostText = newValue } }
    }
    private var homeCostText = ""
    private var formerCostText = ""
    /// The alert about a former cost (`formerCostQuestion`) is open.
    var asksAboutFormerCost = false
    /// A category id; nil: Not sorted.
    var category: String?
    private(set) var choices: [Choice] = []
    /// The category preset for the shop: the one Aresium learned for it, else the shop list's (when the person has
    /// that category). For a saved receipt, its category as saved.
    private(set) var presetCategory: String?
    /// Who set `presetCategory`.
    private(set) var presetSource: CategorySource = .starter
    /// The shop's name as the person corrected it before for this reading (`shop` starts with it).
    private(set) var correctedShop: String?
    /// Card was chosen because a stored bank payment matches the receipt (it did not say card or cash).
    private(set) var cardBecauseOfMatch = false
    private(set) var isSaving = false
    private(set) var problem: String?
    let newCategory = NewCategoryModel()
    private let readDay: String?
    private let language: AppLanguage
    /// The values as the window opened (after `load`'s presets), to tell what the person changed.
    @ObservationIgnored private var start: Values?

    /// What a saved receipt cost in the currency that was the home when it was typed, and isn't any more.
    private struct FormerCost {
        let amount: Double
        let currency: String
    }
    @ObservationIgnored private var formerCost: FormerCost?

    init(reading: ReceiptReading, phone: PhoneBackend, home: HomeCurrency = .current, today: Date = .now,
         language: AppLanguage = .current) {
        self.reading = reading
        self.editing = nil
        self.phone = phone
        self.home = home
        self.language = language
        shop = reading.shop ?? ""
        readDay = reading.date.flatMap { day in
            guard let read = ReceiptDay.date(day),
                  ReceiptDay.calendar.compare(read, to: today, toGranularity: .day) != .orderedDescending else { return nil }
            return day
        }
        date = readDay.flatMap(ReceiptDay.date) ?? today
        let currency = reading.currency.map(CountedCurrency.code)
        self.currency = currency
        totalText = reading.total.map { ReceiptAmount.shown($0, currency: Self.digits(of: currency, home: home), language: language) } ?? ""
        method = reading.method
        start = values
    }

    /// The window for a saved receipt: its values as the person confirmed them, every field as read (nothing to check
    /// first), the category as saved.
    init(editing receipt: LedgerReceipt, phone: PhoneBackend, home: HomeCurrency = .current,
         language: AppLanguage = .current) {
        reading = ReceiptReading(shop: receipt.shop, date: receipt.date, time: receipt.time, total: receipt.totalValue,
                                 currency: receipt.currency, method: receipt.method, from: receipt.from,
                                 rows: receipt.rows, sure: .init(shop: true, date: true, total: true, method: true))
        editing = receipt
        self.phone = phone
        self.home = home
        self.language = language
        shop = receipt.shop ?? ""
        readDay = ReceiptDay.date(receipt.date) == nil ? nil : receipt.date
        date = ReceiptDay.date(receipt.date) ?? .now
        let currency = CountedCurrency.code(receipt.currency)
        self.currency = currency
        totalText = ReceiptAmount.shown(receipt.totalValue, currency: Self.digits(of: currency, home: home), language: language)
        method = receipt.method
        if let cost = receipt.euroAmount.flatMap(Double.init) {
            let code = receipt.costCurrency
            if home.counts(code) {
                homeCostText = ReceiptAmount.shown(cost, currency: home, language: language)
            } else {
                formerCost = FormerCost(amount: cost, currency: code)
                formerCostText = ReceiptAmount.shown(cost, currency: HomeCurrency(code) ?? .euro, language: language)
            }
        }
        category = receipt.category
        presetCategory = receipt.category
        presetSource = receipt.categorySource
        start = values
    }

    // MARK: what the window shows

    func mark(_ field: Field) -> Mark {
        if editing != nil { return .sure }
        if field == .shop, correctedShop != nil { return .corrected }
        let found: Bool, sure: Bool
        switch field {
        case .shop: (found, sure) = (reading.shop?.isEmpty == false, reading.sure.shop)
        case .date: (found, sure) = (readDay != nil, reading.sure.date)
        case .total: (found, sure) = (reading.total != nil, reading.sure.total)
        case .method: (found, sure) = (reading.method != nil, reading.sure.method)
        }
        return !found ? .missing : sure ? .sure : .unsure
    }

    /// The fields to check first, in the window's order: not sure or not found, and the total while its currency is open.
    var fieldsToCheck: [Field] {
        Field.allCases.filter { [.unsure, .missing].contains(mark($0)) || ($0 == .total && currencyNote != nil) }
    }
    /// The other fields: read clearly (and a shop the person corrected before).
    var fieldsRead: [Field] {
        let toCheck = fieldsToCheck
        return Field.allCases.filter { !toCheck.contains($0) }
    }
    /// Nothing at all was read: every field waits to be typed.
    var nothingRead: Bool { Field.allCases.allSatisfy { mark($0) == .missing } }

    /// The line under the total when the receipt leaves its currency open: Save confirms it with the amount. nil when
    /// the receipt states it, when the person has to choose one anyway, and where they type or typed everything
    /// themselves (nothing read, a saved receipt).
    var currencyNote: String? {
        guard editing == nil, !nothingRead, reading.currency != nil, let source = reading.currencySource else { return nil }
        return switch source {
        case .stated: nil
        case .ambiguous: language.string("This slip names two currencies. Check the amount and the currency.")
        case .symbol, .inferred, .assumed, .unknown: language.string("The receipt doesn’t say its currency.")
        }
    }

    /// The currencies offered beside the total, each once: the home currency, the usual ones, the receipt's own. At home
    /// in euros a receipt's own unusual one stands first.
    var currencyChoices: [String] {
        let own = reading.currency.map(CountedCurrency.code).flatMap { Self.currencies.contains($0) ? nil : $0 }
        let usual = Self.currencies
        if home == .euro { return (own.map { [$0] } ?? []) + usual }
        return [home.code] + (usual + (own.map { [$0] } ?? [])).filter { $0 != home.code }
    }

    /// A receipt not in the home currency (or one whose currency is undecided).
    var isForeign: Bool { currency.map(home.counts) != true }
    /// Another currency paid in cash: what it cost at home is asked (the bank statement will never say).
    var needsHomeAmount: Bool { isForeign && method == .cash }
    /// Whether the field under the total shows: where a cost is asked, and for one from a former home currency.
    var showsHomeAmount: Bool { needsHomeAmount || keepsFormerCost }
    /// The currency of `homeText`: the stored cost's own while that stays, else the home currency.
    var homeAmountCurrency: String { keepsFormerCost ? formerCost?.currency ?? home.code : home.code }

    /// The digits the total is typed with: the home currency's, three where its currency has them, or two for any other.
    var totalDigits: HomeCurrency { Self.digits(of: currency, home: home) }
    /// The digits `homeText` is typed with.
    var homeAmountDigits: HomeCurrency { HomeCurrency(homeAmountCurrency) ?? .euro }

    var total: Double? {
        guard !isHeld(in: totalDigits) else { return nil }
        if let editing, keepsTotal { return editing.totalValue }
        return ReceiptAmount.typed(totalText, currency: totalDigits)
    }
    var homeAmount: Double? { ReceiptAmount.typed(homeText, currency: homeAmountDigits) }

    /// A total stays the same amount when its currency changes: "12.340" dinars are "12.34" in euros, not 12340.
    private func rewriteTotal(from old: String?) {
        let before = Self.digits(of: old, home: home), after = totalDigits
        guard (before.decimals == 3) != (after.decimals == 3), !isHeld(in: before),
              let value = ReceiptAmount.typed(totalText, currency: before) else { return }
        if after.decimals != 3, ReceiptAmount.hasThirdDecimal(value) {
            heldTotal = totalText
        } else {
            totalText = ReceiptAmount.shown(value, currency: after, language: language)
        }
    }

    private func isHeld(in digits: HomeCurrency) -> Bool { digits.decimals != 3 && heldTotal == totalText }

    /// What Save still waits for, in one line; nil when it can save.
    var missing: String? {
        if isHeld(in: totalDigits) {
            return totalDigits.decimals == 0 ? HomeWords.noDecimals(in: totalDigits.code, language: language)
                : language.string("Type the total with two decimals.")
        }
        if total == nil {
            return ReceiptAmount.read(totalText, currency: totalDigits) == .noDecimals
                ? HomeWords.noDecimals(in: totalDigits.code, language: language) : language.string("Type the total.")
        }
        if currency == nil { return language.string("Choose the currency.") }
        if method == nil { return language.string("Choose card or cash.") }
        if showsHomeAmount, !keepsCost {
            switch ReceiptAmount.read(homeText, currency: homeAmountDigits) {
            case .value: break
            case .noDecimals: return HomeWords.noDecimals(in: homeAmountCurrency, language: language)
            case .empty, .noNumber: return HomeWords.typeCost(in: homeAmountCurrency, language: language)
            }
        }
        return nil
    }

    private static func digits(of currency: String?, home: HomeCurrency) -> HomeCurrency {
        guard let currency, !home.counts(currency) else { return currency == nil ? .euro : home }
        let own = HomeCurrency.digits(of: currency)
        return own.decimals == 3 ? own : .euro
    }

    // MARK: what a saved receipt keeps

    /// The person left the total and its currency as they were.
    private var keepsTotal: Bool {
        guard editing != nil, let start, !isHeld(in: totalDigits) else { return false }
        return ReceiptAmount.meaning(totalText, currency: totalDigits) == start.total && currency == start.currency
    }

    /// The total, its currency and card or cash are as they were: what it cost still belongs to them.
    private var keepsPurchase: Bool { keepsTotal && method == start?.method }

    /// A cost in a former home currency stays, in its own currency, until the purchase it belongs to is changed.
    private var keepsFormerCost: Bool { formerCost != nil && editing?.method == .cash && (start == nil || keepsPurchase) }

    /// The stored cost goes back as it is, also a missing one. A changed purchase keeps only a cost in the home currency.
    private var keepsCost: Bool {
        guard let editing, let start, ReceiptAmount.meaning(homeText) == start.homeAmount else { return false }
        return keepsPurchase || (needsHomeAmount && formerCost == nil && editing.euroAmount != nil)
    }

    /// The question before a save that drops a cost in a former home currency and needs no other; nil: nothing to ask.
    var formerCostQuestion: String? {
        guard let formerCost, !keepsPurchase, !needsHomeAmount else { return nil }
        let amount = ForeignMoney.amount(formerCost.amount, code: formerCost.currency, language: language)
        return language.string("Save without the cost of \(amount)?")
    }

    /// Save was tapped: whether it can go on, or the alert asks first.
    func confirmsSave() -> Bool {
        guard canSave else { return false }
        asksAboutFormerCost = formerCostQuestion != nil
        return !asksAboutFormerCost
    }

    var canSave: Bool { missing == nil && !isSaving }

    /// Editing: the values that decide its bank payment changed, so saving matches it again (`ReceiptEdit`). Said
    /// above Save when it was joined or will be a card receipt (a cash receipt joins nothing).
    var matchesAgainNote: String? {
        guard let editing, let draft = draft() else { return nil }
        let after = draft.receipt(id: editing.id, created: editing.created)
        guard ReceiptEdit.matchesAgain(editing, after), editing.paymentID != nil || after.method == .card else { return nil }
        return language.string("Aresium looks for its bank payment again when you save.")
    }

    /// The line under a field that is not sure or not found.
    func note(_ field: Field) -> String? {
        switch (field, mark(field)) {
        case (_, .sure): nil
        case (_, .corrected):
            // Only while it still shows that name: one typed over it is the person's own again.
            shop == correctedShop ? language.string("Corrected by you before.") : nil
        case (.method, .missing) where cardBecauseOfMatch:
            language.string("Not on the receipt. Card is chosen because a bank payment matches.")
        case (_, .missing): language.string("Not found on the receipt.")
        case (_, .unsure): language.string("Aresium is not sure about this.")
        }
    }

    // MARK: Cancel

    /// The values the person can change, compared by what they mean (the day, the amounts as numbers).
    private struct Values: Equatable {
        let shop: String
        let day: String
        let total: String
        let currency: String?
        let method: ReceiptMethod?
        let homeAmount: String
        let category: String?
    }

    private var values: Values {
        Values(shop: shop, day: ReceiptDay.day(date), total: ReceiptAmount.meaning(totalText, currency: totalDigits), currency: currency, method: method,
               homeAmount: ReceiptAmount.meaning(homeText), category: category)
    }

    /// Something was typed or changed since the window opened.
    var hasChanges: Bool { values != start }

    var hasSomethingToDiscard: Bool {
        if editing != nil { return hasChanges }
        return !nothingRead || !reading.rows.isEmpty || hasChanges
    }

    // MARK: work

    /// The person's categories; for a new reading also the shop's name as they corrected it before, the category
    /// preset (the one learned for the shop, else the shop list's when the person has it), and Card when the receipt
    /// did not say card or cash but a stored bank payment matches it. Called before the window shows.
    func load() async {
        // What `load` presets is no change of the person's (it runs before the window shows).
        defer { start = values }
        let list = await loadChoices()
        guard editing == nil else { return }
        if let corrected = try? await phone.correctedShopName(read: reading.shop), corrected != reading.shop,
           shop == (reading.shop ?? "") {
            correctedShop = corrected
            shop = corrected
        }
        if let learned = try? await phone.learnedCategory(forShop: trimmedShop) {
            presetCategory = learned
            presetSource = .learned
            category = learned
        } else if let list, let id = reading.categoryId, list.isListed(id) {
            presetCategory = id
            presetSource = .starter
            category = id
        }
        guard reading.method == nil, method == nil, let total, let currency else { return }
        let matches = (try? await phone.hasMatch(date: ReceiptDay.day(date), total: total, currency: currency,
                                                 shop: trimmedShop)) ?? false
        if matches, method == nil {
            method = .card
            cardBecauseOfMatch = true
        }
    }

    /// The person's categories, then Not sorted.
    @discardableResult
    private func loadChoices() async -> PhoneCategoryList? {
        guard let list = try? await phone.categories(language: language) else { return nil }
        choices = CashCategories.choices(list, for: .out, keeping: category)
        return list
    }

    func createCategory() async {
        await newCategory.create(in: phone, side: .spend) { id, _ in
            guard let list = await loadChoices() else { return LedgerError.notFound.localizedDescription }
            if !choices.contains(where: { $0.id == id }), let name = list.name(of: id) {
                choices.insert(.init(id: id, name: name, look: list.look(of: id)), at: max(0, choices.count - 1))
            }
            category = id
            return nil
        }
    }

    /// Keeps the receipt (and joins or asks, `PhoneBackend.saveReceipt`; editing: `updateReceipt`); nil when it could
    /// not be saved (`problem`).
    func save() async -> ReceiptSaved? {
        guard canSave, let draft = draft() else { return nil }
        isSaving = true
        problem = nil
        defer { isSaving = false }
        do {
            if let editing { return try await phone.updateReceipt(editing.id, with: draft) }
            return try await phone.saveReceipt(draft)
        }
        catch {
            problem = error.ledgerFailureMessage
            return nil
        }
    }

    /// The receipt as the person confirmed it.
    func draft() -> ReceiptDraft? {
        guard let total, let currency, let method else { return nil }
        let day = ReceiptDay.day(date)
        let source: CategorySource = category == nil ? .none : category == presetCategory ? presetSource : .manual
        var draft = ReceiptDraft(date: day, time: day == readDay ? reading.time : nil, shop: trimmedShop, total: total,
                                 currency: currency, euroAmount: showsHomeAmount ? homeAmount : nil, method: method,
                                 category: category, categorySource: source, rows: reading.rows, from: reading.from,
                                 shopAsRead: editing == nil ? reading.shop : editing?.shopAsRead)
        if draft.euroAmount != nil, homeAmountCurrency != ReceiptAmount.euro { draft.homeAmountCurrency = homeAmountCurrency }
        if let editing {
            if keepsTotal { draft.storedTotal = .init(text: editing.total, currency: editing.currency) }
            if keepsCost { draft.storedCost = .init(text: editing.euroAmount, currency: editing.homeAmountCurrency) }
        }
        return draft
    }

    private var trimmedShop: String? {
        let shop = shop.trimmingCharacters(in: .whitespacesAndNewlines)
        return shop.isEmpty ? nil : shop
    }
}
