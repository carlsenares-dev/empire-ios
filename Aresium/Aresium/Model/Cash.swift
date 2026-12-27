import Foundation
import Observation

/// What the Add cash window saves.
nonisolated struct CashEntryDraft: Equatable, Sendable {
    var direction: ReceiptDirection
    /// In `currency`.
    var amount: Double
    /// `YYYY-MM-DD`.
    var date: String
    /// Spent: where or what for; received: from whom or what for.
    var what: String?
    /// A category id; nil: Not sorted.
    var category: String?
    /// Spent: the withdrawal or received entry it was paid from; nil: automatic.
    var paidFrom: String?
    /// ISO 4217: the home currency for a new entry; a saved one keeps its own, as stored.
    var currency: String = HomeCurrency.current.code
    /// A saved entry's amount, and what it cost at home, where the person left the amount as it was: they go back exactly
    /// as stored, whatever a window makes of them.
    var storedTotal: String? = nil
    var storedCost: ReceiptDraft.StoredAmount? = nil

    func receipt(id: String = UUID().uuidString, created: Date = .now) -> LedgerReceipt {
        let what = what?.trimmingCharacters(in: .whitespacesAndNewlines)
        return LedgerReceipt(id: id, date: date, time: nil, shop: what.flatMap { $0.isEmpty ? nil : $0 },
                             total: storedTotal ?? ReceiptAmount.stored(amount, currency: currency), currency: currency, euroAmount: storedCost?.text,
                             method: .cash, category: category, categorySource: category == nil ? .none : .manual,
                             rows: [], from: "text", paymentID: nil, created: created, direction: direction,
                             kind: .manual, paidFrom: direction == .out ? paidFrom : nil,
                             homeAmountCurrency: storedCost?.currency)
    }
}

/// A source a cash payment can be paid from: a withdrawal or cash received, with what it still holds.
nonisolated struct CashSource: Identifiable, Equatable, Sendable {
    let id: String
    let kind: CashMovement.Kind
    let date: String
    let amount: Double
    let place: String
    let left: Double

    init(_ movement: CashMovement) {
        id = movement.id
        kind = movement.kind
        date = movement.date
        amount = movement.amount
        place = movement.place
        left = movement.left ?? 0
    }
}

/// The Cash page's logic over the engine's `cash`, pure so tests pin it.
nonisolated struct CashPage: Equatable {
    let cash: CashView

    /// A month's numbers (none: all zero).
    func month(_ key: String) -> CashMonth { cash.months[key] ?? .none }

    /// The months with a movement, newest first (Overview).
    var monthKeys: [String] { cash.months.keys.sorted(by: >) }

    /// A month's movements, newest first (on one day, money out above the money in it took from).
    func movements(in month: String) -> [CashMovement] {
        Array(cash.movements.filter { $0.month == month }.reversed())
    }

    func movement(_ id: String) -> CashMovement? { cash.movements.first { $0.id == id } }

    /// The sources a payment can be paid from: withdrawals and cash received, newest first
    /// (`besides`: the entry itself).
    func sources(onOrBefore day: String? = nil, besides id: String? = nil) -> [CashSource] {
        cash.movements.filter { movement in
            movement.isSource && movement.id != id && (day.map { movement.date <= $0 } ?? true)
        }.reversed().map(CashSource.init)
    }

    static let lookbackDays = 92

    /// Paid from's sources (newest first) split for the list: the ones Automatic could take (at most `lookbackDays` before
    /// `day`) and the older ones. A chosen older source stays with the first, so the choice is always in sight.
    static func split(_ sources: [CashSource], before day: String, selected: String?) -> (recent: [CashSource], older: [CashSource]) {
        guard let end = dayNumber(day) else { return (sources, []) }
        var recent: [CashSource] = [], older: [CashSource] = []
        for source in sources {
            if source.id != selected, let start = dayNumber(source.date), end - start > lookbackDays {
                older.append(source)
            } else {
                recent.append(source)
            }
        }
        return (recent, older)
    }

    /// Days since 1970 for a `YYYY-MM-DD` day (the engine's `dayNumber`), nil when it is not one.
    private static func dayNumber(_ day: String) -> Int? {
        let parts = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        return Int((date.timeIntervalSince1970 / 86_400).rounded())
    }
}

/// The words for cash (English here, German in the catalog): pure, so tests pin both languages.
nonisolated enum CashWording {
    static func kind(_ kind: CashMovement.Kind, language: AppLanguage = .current) -> String {
        switch kind {
        case .withdrawal: language.string("Withdrawal")
        case .received: language.string("Received")
        case .receipt: language.string("Receipt")
        case .manual: language.string("Entry")
        }
    }

    /// A movement's quiet line: a withdrawal's kind alone, as its category names the same thing; an entry's category
    /// alone ("Eating out"), as every row on the page is an entry; a receipt's or cash received's kind and category
    /// ("Receipt, Eating out").
    static func line(_ kind: CashMovement.Kind, category: String, language: AppLanguage = .current) -> String {
        let shown = CategoryName.shown(category, language: language)
        switch kind {
        case .withdrawal: return Self.kind(kind, language: language)
        case .manual: return shown.isEmpty ? Self.kind(kind, language: language) : shown
        case .received, .receipt:
            return [Self.kind(kind, language: language), shown].filter { !$0.isEmpty }.joined(separator: ", ")
        }
    }

    /// A movement's title: its place, else what it is.
    static func title(_ movement: CashMovement, language: AppLanguage = .current) -> String {
        if !movement.place.isEmpty { return movement.place }
        switch movement.kind {
        case .received: return language.string("Cash received")
        case .manual: return language.string("Cash spent")
        case .withdrawal, .receipt: return kind(movement.kind, language: language)
        }
    }

    /// A hand entry's title: what was typed, else what it is.
    static func entryTitle(_ receipt: LedgerReceipt, language: AppLanguage = .current) -> String {
        if let shop = receipt.shop, !shop.isEmpty { return shop }
        return receipt.direction == .in ? language.string("Cash received") : language.string("Cash spent")
    }

    /// "26 Oct" / "26. Okt.".
    static func day(_ day: String, language: AppLanguage = .current) -> String {
        guard let date = ReceiptDay.date(day) else { return day }
        let calendar = ReceiptDay.calendar
        return DayWording.unbroken(date.formatted(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale,
                                                                   calendar: calendar, timeZone: calendar.timeZone)
            .day().month(.abbreviated)))
    }

    /// "the withdrawal of 18 Oct" / "the cash received on 3 Oct", as part of a sentence.
    static func source(kind: CashMovement.Kind, date: String, language: AppLanguage = .current) -> String {
        let day = day(date, language: language)
        return kind == .withdrawal ? language.string("the withdrawal of \(day)")
                                   : language.string("the cash received on \(day)")
    }

    /// Where a payment out came from, as the engine counted it: "From the withdrawal of 18 Oct", "… and 1 more", or
    /// "From cash not recorded here" when no withdrawal or received cash covered it.
    static func paidFrom(_ movement: CashMovement, in page: CashPage, language: AppLanguage = .current) -> String? {
        guard let from = movement.paidFrom else { return nil }
        let sources = from.compactMap(page.movement)
        guard let first = sources.first else { return language.string("From cash not recorded here") }
        let named = source(kind: first.kind, date: first.date, language: language)
        return sources.count == 1 ? language.string("From \(named)")
                                  : language.string("From \(named) and \(sources.count - 1) more")
    }

    static func left(_ amount: Double, currency: HomeCurrency = .current, language: AppLanguage = .current) -> String {
        language.string("\(Money.precise(amount, currency: currency, rounding: .halfEven, language: language)) left")
    }

    /// Paid from's choice: "Automatic", or the source by kind and day.
    static func choice(_ source: CashSource?, language: AppLanguage = .current) -> String {
        guard let source else { return language.string("Automatic") }
        let day = day(source.date, language: language)
        return source.kind == .withdrawal ? language.string("Withdrawal of \(day)")
                                          : language.string("Cash received on \(day)")
    }

    /// The month's numbers, by name. The big one is the engine's `unaccounted`: the part of the withdrawals no receipt
    /// or entry covers, worded as that part ("€93.50 of withdrawals without a receipt"), never as a sum of the three.
    static func withdrawn(_ language: AppLanguage = .current) -> String { language.string("Withdrawn") }
    static func received(_ language: AppLanguage = .current) -> String { language.string("Received") }
    static func spent(_ language: AppLanguage = .current) -> String { language.string("Spent") }
    static func unaccounted(_ language: AppLanguage = .current) -> String { language.string("Withdrawals without a receipt or cash entry.") }
}

/// The categories a receipt or entry can go to, by which way the money went: spending categories for money out,
/// income ones for money in (one's own may be either, so they are in both; transfers in neither), then Not sorted. Nil:
/// every category the person has (a scanned receipt, as before).
@MainActor
enum CashCategories {
    static func choices(_ list: PhoneCategoryList, for direction: ReceiptDirection?, keeping selected: String? = nil) -> [ReceiptCheckModel.Choice] {
        var ids = direction.map { list.offered(for: $0, includingTransfers: false) }
            ?? list.chosen.map(\.id).filter { !list.isTransfer($0) }
        // A transfer explicitly requested by name stays selected when its receipt or entry is edited later.
        if let selected, list.isListed(selected), list.isTransfer(selected), !ids.contains(selected) { ids.append(selected) }
        return ids.compactMap { id in
            guard let name = list.name(of: id) else { return nil }
            return ReceiptCheckModel.Choice(id: id, name: name, look: list.look(of: id))
        } + [ReceiptCheckModel.Choice(id: nil, name: list.notSortedName, look: nil)]
    }
}

/// The Cash row's and the months' lines (pure, so tests pin both languages).
nonisolated enum CashRowWording {
    static func line(unaccounted: Double, currency: HomeCurrency = .current,
                     language: AppLanguage = .current) -> String {
        guard unaccounted >= currency.smallestShown else { return language.string("Withdrawals, cash received and spent") }
        return language.string("\(Money.precise(unaccounted, currency: currency, language: language)) without receipts")
    }

    /// "Withdrawn €100.00, received €50.00, spent €30.00, €120.00 without receipts": one list, its first word
    /// capitalised.
    static func monthLine(_ month: CashMonth, currency: HomeCurrency = .current,
                          language: AppLanguage = .current) -> String {
        var parts: [String] = []
        if month.withdrawn > 0 {
            let amount = Money.precise(month.withdrawn, currency: currency, language: language)
            parts.append(language.string("Withdrawn \(amount)"))
        }
        if month.received > 0 {
            let amount = Money.precise(month.received, currency: currency, language: language)
            parts.append(parts.isEmpty ? language.string("Received \(amount)") : language.string("received \(amount)"))
        }
        if month.spent > 0 {
            let amount = Money.precise(month.spent, currency: currency, language: language)
            parts.append(parts.isEmpty ? language.string("Spent \(amount)") : language.string("spent \(amount)"))
        }
        if month.unaccounted >= currency.smallestShown {
            parts.append(line(unaccounted: month.unaccounted, currency: currency, language: language))
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: - the Add cash window

/// Add cash (and Edit on an entry's page): spent or received, the amount (in the home currency; a saved entry's in its
/// own), the day, what (or from whom), the category (spending categories for spent, income ones for received, and Not
/// sorted) and, for spent, Paid from.
/// Saved as a receipt of kind manual (`PhoneBackend.addCashEntry` / `updateCashEntry`).
@MainActor @Observable
final class CashEntryModel: Identifiable {
    let id = UUID()
    /// Editing a saved entry (nil: a new one).
    let editing: LedgerReceipt?
    @ObservationIgnored let phone: PhoneBackend
    /// What the store counts in: the one shown, until `load` reads the store's own.
    private(set) var home: HomeCurrency
    var direction: ReceiptDirection {
        didSet {
            guard direction != oldValue else { return }
            if !choices.contains(where: { $0.id == category }) { category = nil }
            if direction == .in { paidFrom = nil }
        }
    }
    var amountText = ""
    var date: Date {
        didSet { clearLaterSource() }
    }
    var what = ""
    /// A category id; nil: Not sorted.
    var category: String?
    /// Spent: the source chosen in Paid from; nil: automatic.
    var paidFrom: String?
    private(set) var spendChoices: [ReceiptCheckModel.Choice] = []
    private(set) var incomeChoices: [ReceiptCheckModel.Choice] = []
    private var availableSources: [CashSource]?
    /// Paid from's sources for the day chosen (nil until loaded).
    var sources: [CashSource]? {
        let cutoff = day
        return availableSources?.filter { $0.date <= cutoff }
    }

    private func clearLaterSource() {
        // The source itself may have moved since the entry was saved. Editing only the text keeps that choice.
        guard editing?.date != day, let paidFrom, let source = availableSources?.first(where: { $0.id == paidFrom }),
              source.date > day else { return }
        self.paidFrom = nil
    }

    private(set) var isSaving = false
    private(set) var problem: String?
    let newCategory = NewCategoryModel()
    private let language: AppLanguage
    /// The values as the window opened, to tell what the person changed.
    @ObservationIgnored private var start: Values?

    init(direction: ReceiptDirection = .out, phone: PhoneBackend, home: HomeCurrency = .current, today: Date = .now,
         language: AppLanguage = .current) {
        editing = nil
        self.home = home
        self.phone = phone
        self.language = language
        self.direction = direction
        date = today
        start = values
    }

    /// The window for a saved entry, filled from it.
    init(editing entry: LedgerReceipt, phone: PhoneBackend, home: HomeCurrency = .current,
         language: AppLanguage = .current) {
        editing = entry
        self.home = home
        self.phone = phone
        self.language = language
        direction = entry.direction
        amountText = ReceiptAmount.shown(entry.totalValue, currency: .digits(of: CountedCurrency.code(entry.currency)),
                                         language: language)
        date = ReceiptDay.date(entry.date) ?? .now
        what = entry.shop ?? ""
        category = entry.category
        paidFrom = entry.paidFrom
        start = values
    }

    /// The categories offered: spending ones for spent, income ones for received, then Not sorted.
    var choices: [ReceiptCheckModel.Choice] { direction == .out ? spendChoices : incomeChoices }

    /// The amount's currency, shown beside it: a saved entry's own, else the home currency.
    var currency: String { editing.map { CountedCurrency.code($0.currency) } ?? home.code }
    /// The digits the amount is typed with: its currency's.
    var digits: HomeCurrency { .digits(of: currency) }

    var amount: Double? {
        if let editing, keepsAmount { return editing.totalValue }
        return ReceiptAmount.typed(amountText, currency: digits)
    }
    /// The person left a saved entry's amount as it was.
    private var keepsAmount: Bool { editing != nil && ReceiptAmount.meaning(amountText, currency: digits) == start?.amount }
    var day: String { ReceiptDay.day(date) }

    /// What Save still waits for, in one line; nil when it can save.
    var missing: String? {
        guard amount == nil else { return nil }
        return ReceiptAmount.read(amountText, currency: digits) == .noDecimals
            ? HomeWords.noDecimals(in: currency, language: language) : language.string("Type the amount.")
    }
    /// The line over Save: `missing` once something is typed; nothing while the amount is still empty, where the
    /// greyed Save and the sheet's own words already ask for it.
    var hint: String? { amountText.trimmingCharacters(in: .whitespaces).isEmpty ? nil : missing }
    var canSave: Bool { missing == nil && !isSaving }

    /// Spent, and counted: the withdrawals and the cash received are in the home currency, so an entry in another one is
    /// offered none and keeps the source it has.
    var offersPaidFrom: Bool { direction == .out && countsAtHome }
    private var countsAtHome: Bool { editing.map { $0.homeAmount(in: home) != nil } ?? true }

    /// Paid from's current choice in words: the source or Automatic.
    var paidFromName: String {
        CashWording.choice(sources?.first { $0.id == paidFrom }, language: language)
    }

    /// The person's categories, split by how they count; one's own may be either, so they are in both.
    func load() async {
        if let home = try? await phone.ledger.countedHome() { self.home = home }
        guard await loadChoices() else { return }
        if !self.choices.contains(where: { $0.id == category }) {
            // A saved category no longer offered is dropped by the window, not by the person.
            if start?.category == category { start?.category = nil }
            category = nil
        }
        await loadSources()
    }

    /// Both lists from the person's categories; false when they could not be read.
    private func loadChoices() async -> Bool {
        guard let list = try? await phone.categories(language: language) else { return false }
        spendChoices = CashCategories.choices(list, for: .out, keeping: category)
        incomeChoices = CashCategories.choices(list, for: .in, keeping: category)
        return true
    }

    func createCategory() async {
        await newCategory.create(in: phone, side: CategorySide(direction: direction)) { id, _ in
            guard await loadChoices(), let list = try? await phone.categories(language: language) else { return LedgerError.notFound.localizedDescription }
            if !choices.contains(where: { $0.id == id }), let name = list.name(of: id) {
                let choice = ReceiptCheckModel.Choice(id: id, name: name, look: list.look(of: id))
                if direction == .out { spendChoices.insert(choice, at: max(0, spendChoices.count - 1)) }
                else { incomeChoices.insert(choice, at: max(0, incomeChoices.count - 1)) }
            }
            category = id
            return nil
        }
    }

    // MARK: Cancel

    /// The values the person can change, compared by what they mean (the day, the amount as a number).
    private struct Values: Equatable {
        var direction: ReceiptDirection
        var amount: String
        var day: String
        var what: String
        var category: String?
        var paidFrom: String?
    }

    private var values: Values {
        Values(direction: direction, amount: ReceiptAmount.meaning(amountText, currency: digits), day: day,
               what: what, category: category, paidFrom: paidFrom)
    }

    var hasChanges: Bool { values != start }

    /// Paid from's sources on or before the day chosen (the entry itself left out).
    func loadSources() async {
        guard countsAtHome else { availableSources = []; return }
        // Keep the source dates even when the picker no longer offers them for the selected day.
        guard let cash = try? await phone.cash(), !Task.isCancelled, countsAtHome else { return }
        availableSources = CashPage(cash: cash).sources(besides: editing?.id)
        clearLaterSource()
    }

    /// The draft as typed, nil while the amount is missing. An unknown source stays until its day can be checked.
    func draft() -> CashEntryDraft? {
        guard let amount else { return nil }
        let source = direction == .out ? paidFrom : nil
        var draft = CashEntryDraft(direction: direction, amount: amount, date: day, what: what, category: category,
                                   paidFrom: source, currency: editing?.currency ?? home.code)
        if let editing, keepsAmount {
            draft.storedTotal = editing.total
            draft.storedCost = .init(text: editing.euroAmount, currency: editing.homeAmountCurrency)
        }
        return draft
    }

    /// Keeps the entry; nil when it could not be saved (`problem`).
    func save() async -> LedgerReceipt? {
        guard canSave else { return nil }
        isSaving = true
        problem = nil
        defer { isSaving = false }
        do {
            if paidFrom != nil && availableSources == nil { await loadSources() }
            clearLaterSource()
            guard let draft = draft() else { return nil }
            if let editing { return try await phone.updateCashEntry(editing.id, with: draft) }
            return try await phone.addCashEntry(draft)
        } catch {
            problem = error.ledgerFailureMessage
            return nil
        }
    }
}

extension CashMonth {
    /// Whether a month's cash page lists withdrawn, received and spent under its figure: whenever the figure is not
    /// simply what was withdrawn. That is when cash was received or spent, and also when a receipt of a later month
    /// covers part of this month's withdrawal (the engine counts the spending in its own month, the cover in the
    /// withdrawal's), so the figure is less than the withdrawn amount. Only when the figure is the withdrawn amount and
    /// nothing came in or went out would the three restate it.
    var showsBreakdown: Bool {
        let shown = HomeCurrency.current.smallestShown
        return abs(received) >= shown || abs(spent) >= shown || abs(unaccounted - withdrawn) >= shown
    }
}
