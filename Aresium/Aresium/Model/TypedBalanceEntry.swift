import Foundation
import Observation

nonisolated enum TypedBalanceAmount {
    /// The ledger's limit for a typed balance (`TypedBalance.validate`).
    static let limit = 9_007_199_254_740_991

    /// The spaces a number may group its thousands with: a plain one, a no-break one, a narrow no-break one.
    private static let spaces: Set<Character> = [" ", "\u{a0}", "\u{202f}"]
    private static let signs: Set<Character> = ["-", "−", "+"]

    static func cents(_ text: String) -> Int? {
        var rest = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        var negative = false
        var signed = false
        if let first = rest.first, signs.contains(first) {
            negative = first != "+"
            signed = true
            rest.removeFirst()
        }
        if rest.first == "€" {
            rest = rest.dropFirst().drop { spaces.contains($0) }
            if !signed, let first = rest.first, signs.contains(first) {
                negative = first != "+"
                rest.removeFirst()
            }
        } else if rest.last == "€" {
            rest = rest.dropLast()
            while let last = rest.last, spaces.contains(last) { rest.removeLast() }
        }
        let number = String(rest.map { spaces.contains($0) ? " " : $0 })
        guard !number.isEmpty, number.allSatisfy({ ($0.isASCII && $0.isNumber) || $0 == "," || $0 == "." || $0 == " " })
        else { return nil }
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
        guard !whole.isEmpty, fraction.allSatisfy(\.isNumber), let groups = grouped(whole, decimal: decimal) else { return nil }
        guard groups.count <= 14, let euros = Int(groups), let part = Int(fraction.padding(toLength: 2, withPad: "0",
                                                                                            startingAt: 0))
        else { return nil }
        let cents = euros * 100 + part
        guard cents <= limit else { return nil }
        return negative ? -cents : cents
    }

    private static func grouped(_ whole: Substring, decimal: Character?) -> String? {
        let separators = Set(whole.filter { !$0.isNumber })
        guard !separators.isEmpty else { return String(whole) }
        guard separators.count == 1, let separator = separators.first, separator != decimal else { return nil }
        let parts = whole.split(separator: separator, omittingEmptySubsequences: false)
        guard let first = parts.first, (1...3).contains(first.count), first.first != "0",
              parts.dropFirst().allSatisfy({ $0.count == 3 })
        else { return nil }
        return parts.joined()
    }

    static func field(_ cents: Int, language: AppLanguage = .current) -> String {
        ReceiptAmount.field(Double(cents) / 100, language: language)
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
        /// The sheet opens on that day with an empty amount; a saved balance of another day is replaced only once the
        /// person confirms it (`replaces`, `save(replacing:)`).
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

    var cents: Int? { TypedBalanceAmount.cents(amountText) }
    var day: String { ReceiptDay.day(date) }

    /// The saved typed balance a balance entered for another day replaces (`Purpose.enter`): Save asks first, and only
    /// `save(replacing:)` with it writes. nil while the sheet edits the saved balance, enters one on its own day, or the
    /// account has none.
    var replaces: TypedBalance? {
        guard case .enter = purpose, let existing, existing.day != ReceiptDay.day(opening) else { return nil }
        return existing
    }

    /// The sheet changes the saved typed balance (its title says so, it offers Remove); false while it types a new one,
    /// also one that replaces the saved balance of another day.
    var editsSaved: Bool { existing != nil && replaces == nil }
    /// The last day the date picker offers: today.
    var latestDate: Date { max(now(), date) }

    /// What Save still waits for, in one line; nil when the amount reads.
    var missing: String? {
        if amountText.trimmingCharacters(in: .whitespaces).isEmpty { return language.string("Type the balance.") }
        return cents == nil ? language.string("Type the balance as a number.") : nil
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
        let balance = TypedBalance(day: day, cents: cents)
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

    /// Reads the saved typed balance at the ledger's revision now. The revision and the balance change together once
    /// the read is done, so a write never pairs a newer revision with a balance read before it: where the ledger moves
    /// during the read, the write is refused and reads again.
    private func readSaved() async {
        let revision = store.currentLedgerRevision
        do {
            let saved = try await read(accountID)
            (token, existing, unread) = (revision, saved, false)
        } catch {
            (token, existing, unread) = (revision, nil, true)
            problem = error.ledgerFailureMessage
        }
    }

    /// The fields as the sheet opens: the saved balance where it edits that one, else an empty amount on the opening day.
    private func fill() {
        guard editsSaved, let existing else {
            amountText = ""
            date = opening
            return
        }
        amountText = TypedBalanceAmount.field(existing.cents, language: language)
        date = ReceiptDay.date(existing.day) ?? now()
    }

    /// The question before a balance replaces the saved one of another day: "Replace the balance of 1 October 2025
    /// (€50.00)?".
    static func replaceQuestion(_ balance: TypedBalance, language: AppLanguage = .current) -> String {
        let date = ReceiptDay.date(balance.day)
            .map { DayWording.unbroken($0.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: language.locale))) }
            ?? balance.day
        let amount = AccountsPage.preciseBalance(balance.cents, language: language)
        return language.string("Replace the balance of \(date) (\(amount))?")
    }

    #if DEBUG
    /// Screenshots (`-typedBalanceStale`): the revision as if the data changed after the sheet opened, so Save shows the
    /// store's refusal.
    func debugStale() { token = LedgerRevision(ledger: UUID(), revision: 0) }
    #endif
}
