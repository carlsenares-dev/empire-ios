import Foundation
import Observation

nonisolated enum TypedBalanceAmount {
    /// The ledger's limit for a typed balance (`TypedBalance.validate`).
    static let limit = 9_007_199_254_740_991

    /// The spaces a number may group its thousands with: a plain, a no-break, a narrow no-break, a thin, a figure one.
    private static let spaces: Set<Character> = [" ", "\u{a0}", "\u{202f}", "\u{2009}", "\u{2007}"]
    private static let apostrophes: Set<Character> = ["'", "’", "′"]
    private static let signs: Set<Character> = ["-", "−", "+"]

    /// What a typed balance says (`read`).
    enum Reading: Equatable {
        /// In hundredths, also in a currency without decimals.
        case value(Int)
        case empty
        case noNumber
        /// A balance with decimals, in a currency that has none.
        case noDecimals
    }

    /// The balance typed, in hundredths; nil for anything else.
    static func cents(_ text: String, currency: HomeCurrency = .current) -> Int? {
        guard case let .value(cents) = read(text, currency: currency) else { return nil }
        return cents
    }

    /// The number with an optional sign, and the home currency before or after it (`marks`); anything else is no number.
    static func read(_ text: String, currency: HomeCurrency = .current) -> Reading {
        var rest = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !rest.isEmpty else { return .empty }
        var negative = false
        var signed = false
        if let first = rest.first, signs.contains(first) {
            negative = first != "+"
            signed = true
            rest.removeFirst()
        }
        let marks = marks(of: currency)
        if let mark = marks.first(where: { $0.lowercased() == rest.prefix($0.count).lowercased() }) {
            rest = rest.dropFirst(mark.count).drop { spaces.contains($0) }
            if !signed, let first = rest.first, signs.contains(first) {
                negative = first != "+"
                rest.removeFirst()
            }
        } else if let mark = marks.first(where: { $0.lowercased() == rest.suffix($0.count).lowercased() }) {
            rest = rest.dropLast(mark.count)
            while let last = rest.last, spaces.contains(last) { rest.removeLast() }
        }
        let number = String(rest.map { spaces.contains($0) ? " " : apostrophes.contains($0) ? "'" : $0 })
        guard !number.isEmpty,
              number.allSatisfy({ ($0.isASCII && $0.isNumber) || $0 == "," || $0 == "." || $0 == " " || $0 == "'" })
        else { return .noNumber }
        // The last "," or "." with one or two digits after it is the decimal one; any other separator groups thousands.
        var whole = Substring(number), fraction = Substring("")
        var decimal: Character?
        if let last = number.lastIndex(where: { $0 == "," || $0 == "." }) {
            let after = number[number.index(after: last)...]
            if (1...2).contains(after.count) {
                whole = number[..<last]
                fraction = after
                decimal = number[last]
            }
        }
        guard !whole.isEmpty, fraction.allSatisfy(\.isNumber), let groups = grouped(whole, decimal: decimal),
              groups.count <= 14, let units = Int(groups),
              let part = Int(fraction.padding(toLength: 2, withPad: "0", startingAt: 0))
        else { return .noNumber }
        if decimal != nil, currency.decimals == 0 { return .noDecimals }
        let cents = units * 100 + part
        guard cents <= limit else { return .noNumber }
        return .value(negative ? -cents : cents)
    }

    /// How the currency may stand beside the number, the longest first: its symbol or its code; the euro only its symbol.
    private static func marks(of currency: HomeCurrency) -> [String] {
        let symbols = [AppLanguage.english, .german].map { currency.symbol(language: $0) }
        return Set(currency == .euro ? symbols : symbols + [currency.code]).sorted {
            ($0.count, $1) > ($1.count, $0)
        }
    }

    /// The one number in a text: its digits and separators, every space as " " and every apostrophe as "'" (left out beside
    /// a "," or "."). What stands before and after it is passed over ("Fr. 12.–", "12, 50 €"); nil when anything else stands
    /// between its digits ("12 EUR 50", "31/12/26"), or without a digit.
    static func number(in text: String) -> String? {
        guard var first = text.firstIndex(where: \.isNumber), let last = text.lastIndex(where: \.isNumber) else { return nil }
        // ",5" is a half; the "." of "Fr. 12" belongs to the word.
        if let mark = text[..<first].lastIndex(where: { !spaces.contains($0) }), text[mark] == "," || text[mark] == ".",
           text[..<mark].last?.isLetter != true {
            first = mark
        }
        var kept = ""
        for character in text[first...last] {
            if character.isNumber {
                kept.append(character)
            } else if character == "," || character == "." {
                if kept.last == " " || kept.last == "'" { kept.removeLast() }
                kept.append(character)
            } else if spaces.contains(character) || apostrophes.contains(character) {
                if kept.last?.isNumber == true { kept.append(spaces.contains(character) ? " " : "'") }
            } else {
                return nil
            }
        }
        // "1,234." is a whole amount: in a currency with three decimals "1,234" alone would be 1.234.
        if let end = text[last...].dropFirst().first, end == "," || end == ".",
           let group = kept.lastIndex(where: { $0 == "," || $0 == "." }), kept[group] != end, kept[group...].count == 4 {
            kept.append(end)
        }
        return kept
    }

    /// The digits before the decimal separator: one kind of separator, not the decimal one, before every three digits.
    static func grouped(_ whole: Substring, decimal: Character?) -> String? {
        let separators = Set(whole.filter { !$0.isNumber })
        guard !separators.isEmpty else { return String(whole) }
        guard separators.count == 1, let separator = separators.first, separator != decimal else { return nil }
        let parts = whole.split(separator: separator, omittingEmptySubsequences: false)
        guard let first = parts.first, (1...3).contains(first.count), first.first != "0",
              parts.dropFirst().allSatisfy({ $0.count == 3 })
        else { return nil }
        return parts.joined()
    }

    /// One with decimals in a currency that has none keeps them in sight.
    static func field(_ cents: Int, currency: HomeCurrency = .current, language: AppLanguage = .current) -> String {
        ReceiptAmount.shown(Double(cents) / 100, currency: currency, language: language)
    }

    /// The empty field's hint: "0.00", or "0" without decimals.
    static func placeholder(currency: HomeCurrency = .current, language: AppLanguage = .current) -> String {
        field(0, currency: currency, language: language)
    }
}

@MainActor @Observable
final class TypedBalanceModel: Identifiable {
    enum Work: Equatable { case save, remove }

    /// What the sheet was opened for. An account keeps one typed balance, so typing one for another day replaces it.
    enum Purpose: Equatable {
        /// The saved typed balance (Edit, the pens): the sheet opens on its day and amount.
        case edit
        /// A balance for `day` (`YYYY-MM-DD`, never after today; nil: today), as "Enter balance" and "Add balance" ask.
        /// The sheet opens on that day with an empty amount; a saved balance of another day, or in another currency than the
        /// home one, is replaced only once the person confirms it (`replaces`, `save(replacing:)`).
        case enter(day: String?)
    }

    let id = UUID()
    let accountID: String
    /// The account's name, as the page shows it.
    let name: String
    let purpose: Purpose
    /// The typed balance saved for the account (nil: none, so no Remove).
    private(set) var existing: TypedBalance?
    private(set) var loaded = false
    /// The saved typed balance could not be read (`problem` says why). What a save would replace is then unknown, so
    /// the sheet keeps no saved balance and offers neither Save nor Remove until a read succeeds, as it opens again.
    private(set) var unread = false
    /// What the shown page adds up in; a new balance is in it.
    private(set) var home: HomeCurrency = .current
    var amountText = ""
    var date: Date
    private(set) var working: Work?
    private(set) var problem: String?
    @ObservationIgnored private let store: DashboardStore
    @ObservationIgnored private let now: () -> Date
    /// Reads the account's saved typed balance.
    @ObservationIgnored private let read: @MainActor (String) async throws -> TypedBalance?
    private let language: AppLanguage
    /// The ledger revision the page showed as the sheet opened (or after a refusal): the one a write must match.
    @ObservationIgnored private var token: LedgerRevision?
    /// The values once loaded, to tell what the person changed.
    @ObservationIgnored private var start: Values?
    /// The saved balance the fields were filled from, and the text it gave.
    @ObservationIgnored private var filled: (balance: TypedBalance, text: String)?
    /// `load()` ran: the sheet keeps what it loaded and what was typed since.
    @ObservationIgnored private var loadStarted = false
    /// The day the date starts on unless the sheet edits the saved typed balance: the day entered for (`Purpose.enter`,
    /// a month's end chosen on a page), else today.
    @ObservationIgnored private let opening: Date

    /// `read`: how the saved typed balance is read; nil reads it from the store's ledger.
    init(accountID: String, name: String, store: DashboardStore, purpose: Purpose,
         now: @escaping () -> Date = { .now }, language: AppLanguage = .current,
         read: (@MainActor (String) async throws -> TypedBalance?)? = nil) {
        self.accountID = accountID
        self.name = name
        self.purpose = purpose
        self.store = store
        self.now = now
        self.read = read ?? { [store] id in try await store.phone?.ledger.account(id)?.typedBalance }
        self.language = language
        let today = now()
        var opening = today
        if case let .enter(day?) = purpose, let date = ReceiptDay.date(day) { opening = min(date, today) }
        self.opening = opening
        date = opening
    }

    /// The balance's currency, shown beside it: the saved one's own while the sheet edits it, else the home currency.
    var currency: String { editsSaved ? existing?.currency ?? home.code : home.code }
    /// The digits and marks the balance is typed with.
    var digits: HomeCurrency { HomeCurrency(currency) ?? .euro }

    /// A saved balance whose text wasn't touched keeps its cents: the text isn't read back, as it can't show every one.
    var cents: Int? {
        if let filled, filled.text == amountText, filled.balance.currency == currency { return filled.balance.cents }
        return TypedBalanceAmount.cents(amountText, currency: digits)
    }
    var day: String { ReceiptDay.day(date) }

    /// The saved typed balance a balance entered for another day, or in another currency, replaces (`Purpose.enter`): Save
    /// asks first, and only `save(replacing:)` with it writes. nil while the sheet edits the saved balance, enters one on
    /// its own day, or the account has none.
    var replaces: TypedBalance? {
        guard case .enter = purpose, let existing,
              existing.day != ReceiptDay.day(opening) || !home.counts(existing.currency) else { return nil }
        return existing
    }

    /// The sheet changes the saved typed balance (its title says so, it offers Remove); false while it types a new one,
    /// also one that replaces the saved balance.
    var editsSaved: Bool { existing != nil && replaces == nil }
    /// The last day the date picker offers: today.
    var latestDate: Date { max(now(), date) }

    /// What Save still waits for, in one line; nil when the amount reads.
    var missing: String? {
        if amountText.trimmingCharacters(in: .whitespaces).isEmpty { return language.string("Type the balance.") }
        guard cents == nil else { return nil }
        return TypedBalanceAmount.read(amountText, currency: digits) == .noDecimals
            ? HomeWords.noDecimals(in: currency, language: language) : language.string("Type the balance as a number.")
    }

    /// The line under the fields: `missing` once something is typed; nothing while the amount is still empty, where
    /// the greyed Save and the sheet's own words already ask for it.
    var hint: String? { amountText.trimmingCharacters(in: .whitespaces).isEmpty ? nil : missing }

    var canSave: Bool { loaded && !unread && token != nil && missing == nil && working == nil && hasChanges }

    /// The amount and the day take edits: once loaded, and not while a save or a remove runs (what is written is what
    /// the fields held at the tap; an edit meanwhile would vanish as the sheet closes).
    var editable: Bool { loaded && working == nil }

    /// Something was typed or changed since the sheet loaded: Cancel asks first, a swipe down is held back.
    var hasChanges: Bool { loaded && values != start }

    private struct Values: Equatable {
        var cents: Int?
        var amount: String
        var day: String
    }

    private var values: Values {
        let cents = cents
        return Values(cents: cents, amount: cents == nil ? amountText : "", day: day)
    }

    /// The revision shown now and the account's saved typed balance, which fills the fields. Once per sheet.
    func load() async {
        guard !loadStarted else { return }
        loadStarted = true
        await readSaved()
        fill()
        start = values
        loaded = true
    }

    /// Keeps the balance; false when it was not saved (`problem` says why). `replacing`: the saved balance the person
    /// agreed to replace, which must be `replaces` (nil when nothing is replaced): a balance of another day is never
    /// overwritten unasked, nor after a refusal showed another one than the person was asked about.
    func save(replacing: TypedBalance? = nil) async -> Bool {
        guard canSave, replacing == replaces, let cents else { return false }
        let balance = TypedBalance(day: day, cents: cents, currency: currency)
        guard (try? balance.validate(today: store.phone?.today() ?? ReceiptDay.day(now()))) != nil else {
            problem = language.string("Pick a day up to today.")
            return false
        }
        return await write(balance, .save)
    }

    /// Removes the account's typed balance; false when it was not removed.
    func remove() async -> Bool {
        guard loaded, !unread, editsSaved, working == nil else { return false }
        return await write(nil, .remove)
    }

    private func write(_ balance: TypedBalance?, _ work: Work) async -> Bool {
        guard let token else {
            problem = BatchChangeError.unavailable.errorDescription
            return false
        }
        working = work
        problem = nil
        defer { working = nil }
        #if DEBUG
        await DebugLaunch.holdWork()
        #endif
        do {
            try await store.setTypedBalance(balance, accountID: accountID, matching: token)
            return true
        } catch BatchChangeError.changed {
            // The store refused: the data changed after the sheet opened. Nothing was written; the page loads again and
            // the sheet takes the new revision, keeping what was typed.
            problem = language.string("Your data changed meanwhile, so nothing was saved. Check the balance and save again.")
            await store.reloadAfterImport()
            await reloadAfterRefusal()
        } catch LedgerError.notFound {
            problem = language.string("This account is no longer on this iPhone.")
        } catch {
            problem = error.ledgerFailureMessage
        }
        return false
    }

    private func reloadAfterRefusal() async {
        let untouched = !hasChanges
        await readSaved()
        if untouched {
            fill()
            start = values
        }
    }

    /// Reads the saved typed balance at the ledger's revision now. The revision, its home currency and the balance change
    /// together once the read is done, so a write never pairs a newer revision with a balance read before it: where the
    /// ledger moves during the read, the write is refused and reads again.
    private func readSaved() async {
        let revision = store.currentLedgerRevision, shown = store.dashboard?.homeCurrency ?? .current
        do {
            let saved = try await read(accountID)
            (token, home, existing, unread) = (revision, shown, saved, false)
        } catch {
            (token, home, existing, unread) = (revision, shown, nil, true)
            problem = error.ledgerFailureMessage
        }
    }

    /// The fields as the sheet opens: the saved balance where it edits that one, else an empty amount on the opening day.
    private func fill() {
        guard editsSaved, let existing else {
            amountText = ""
            date = opening
            filled = nil
            return
        }
        amountText = TypedBalanceAmount.field(existing.cents, currency: digits, language: language)
        filled = (existing, amountText)
        date = ReceiptDay.date(existing.day) ?? now()
    }

    /// The question before a balance replaces the saved one: "Replace the balance of 1 October 2025 (€50.00)?", with the
    /// code of a currency that isn't the home one ("EUR 50.00").
    static func replaceQuestion(_ balance: TypedBalance, home: HomeCurrency = .current,
                                language: AppLanguage = .current) -> String {
        let date = ReceiptDay.date(balance.day)
            .map { DayWording.unbroken($0.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: language.locale))) }
            ?? balance.day
        let amount = home.counts(balance.currency)
            ? AccountsPage.preciseBalance(balance.cents, currency: home, language: language)
            : (balance.cents < 0 ? "−" : "")
                + ForeignMoney.amount(Decimal(abs(balance.cents)) / 100, code: balance.currency, language: language)
        return language.string("Replace the balance of \(date) (\(amount))?")
    }

    #if DEBUG
    /// Screenshots (`-typedBalanceStale`): the revision as if the data changed after the sheet opened, so Save shows the
    /// store's refusal.
    func debugStale() { token = LedgerRevision(ledger: UUID(), revision: 0) }
    #endif
}
