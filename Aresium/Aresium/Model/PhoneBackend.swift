import CryptoKit
import Foundation
import Observation
import os

/// After a Switch: the payment's new detail and the question about the merchant's other payments.
struct SwitchResult {
    let detail: TransactionDetail
    var followUp: MerchantFollowUp?
    var undo: BatchUndo? = nil
}

/// The shop's other payments after Switch or an extras change. Switch moves eligible non-manual rows; extras
/// change only additions/removals, regardless of their primary source. `wording` is shared with selections.
struct MerchantFollowUp: Identifiable {
    let id = UUID()
    let shop: String
    let category: String
    let count: Int
    var unsortedCount = 0
    var added: [String] = []
    var removed: [String] = []
    /// The category leaves the totals: only payments with exactly this name (`CategoryChoice.leavesTotals`).
    var exactNames = false
    let applyAnswer: (CategoryFollowUpAnswer) async throws -> Void

    func apply(_ answer: CategoryFollowUpAnswer = .all) async throws { try await applyAnswer(answer) }

    var wording: CategoryQuestionWording {
        CategoryQuestionWording(count: count, selectedCount: 1, shopCount: 1, shop: shop, category: category,
                                added: added, removed: removed, unsortedCount: unsortedCount, exactNames: exactNames)
    }
}

/// One file's import : how many payments were new, already there, sorted, and waiting for a category.
nonisolated struct PhoneImportResult: Equatable, Sendable {
    let name: String
    /// The attempt it answers (`ImportAttempt.id`).
    var attemptID: UUID?
    var added = 0
    var already = 0
    var marked = 0
    var skippedBookedCount = 0
    /// Payments this file and the store have in different currencies, days or amounts (`AddedPayments` says which).
    var keptOtherCurrency = 0
    var sameDayOtherCurrency = 0
    var changedAmount = 0
    /// New payments on days the account had already imported.
    var newOnImportedDays = 0
    /// Payments of the file that stayed out, as another account has them.
    var leftOut: [LeftOutPayments] = []
    var untoldImports: [StoredConflict.Import] = []
    var deleted = false
    var replayedAttempt = false
    var sorted = 0
    var waiting = 0
    var account: String?
    /// The stored account's id (`AccountKey`), including when the file produced only a statement break.
    var accountID: String?
    var error: EngineError?
    /// Why nothing of a file that could be read was stored.
    var refusal: ImportRefusal?
    /// An unknown CSV: the guessed layout, which the person confirms before the file is read.
    var layoutGuess: LayoutGuess?
    /// An unknown CSV: the engine's ways of reading it, best first, for "Does this look right?" (empty: the column
    /// check).
    var readings: [FileReading] = []
    /// PayPal's file, whose dates read both ways: both readings.
    var dateReadings: [DateReading] = []
    /// The file can be read, and asks something all the same: nothing is stored until the person says Yes.
    var question: FileQuestion?
    /// The account of a file that asks, as this reading names it (`ImportChoice.account`).
    var askedAccount: LedgerAccount?
    /// What a file that asks was read with.
    var basis: ReadBasis?
    /// Why a file asks again that the person said Yes to.
    var change: ImportChange?
    /// The store changed each time the file was about to be stored: nothing of it was.
    var outdated: ImportChange?
    /// The file decided what the store adds up in, but left open which currency: the preset was taken unasked.
    var homeQuestion: FirstHome?
    /// A file read with a layout the person confirmed (an unknown bank), when that layout may be sent to us: the result
    /// offers to send it (`BankOutbox`).
    var bankFormat: BankFormat?
    /// The payments this file added, so its sorted and not sorted can be counted again later (`PhoneBackend.recount`).
    var newIDs: [String] = []
    /// Waiting card receipts that joined one of this file's payments.
    var receiptsJoined = 0

    var failed: Bool { error != nil || deleted || refusal != nil || outdated != nil }
    /// The file waits for an answer: it is neither imported nor failed.
    var asks: Bool { layoutGuess != nil || question != nil || !dateReadings.isEmpty }

    mutating func record(_ counts: AddedPayments, account id: String) {
        added = counts.added
        already = counts.already
        marked = counts.marked
        skippedBookedCount = counts.skippedBookedCount
        keptOtherCurrency = counts.keptOtherCurrency
        sameDayOtherCurrency = counts.sameDayOtherCurrency
        changedAmount = counts.changedAmount
        newOnImportedDays = counts.newOnImportedDays
        leftOut = counts.leftOut
        untoldImports = counts.untoldImports
        newIDs = counts.newIDs
        account = counts.accountName
        accountID = id
    }

    var displayMessage: String { displayMessage(language: .current) }

    func displayMessage(language: AppLanguage) -> String {
        if deleted { return language.string("\(name): This import has been deleted.") }
        if let error { return "\(name): \(error.description(language: language))" }
        if let refusal { return "\(name): \(ImportWording.refused(refusal, language: language))" }
        if let outdated { return "\(name): \(ImportWording.outdated(outdated, language: language))" }
        if layoutGuess != nil { return language.string("\(name): check its columns") }
        if !dateReadings.isEmpty { return language.string("\(name): its dates can be read in two ways") }
        if let question { return "\(name): \(ImportWording.asks(question, language: language))" }
        return language.string("\(name): \(added) new, \(already) already there")
    }
}

/// The words for imports (English here, German in the catalog).
nonisolated enum ImportWording {

    /// Why a file was refused: by what in the file it was, when the engine says so, else by its code. Never the engine's
    /// own text, a booking's id or a cell's value; a heading, a row's number and a file's name in a ZIP show where to look.
    static func bankFileProblem(_ code: String, details: RefusalDetails? = nil, language: AppLanguage = .current) -> String {
        if let details, let words = refusal(details, code: code, language: language) { return words }
        return switch code {
        case "zip": language.string("This ZIP file is damaged or packed in a way Aresium can’t read.")
        case "zipLimit": language.string("This ZIP file is too big: over 50 MB unpacked or 2,000 files.")
        case "zipEncrypted": language.string("This ZIP file is protected with a password. Export the bank file without one.")
        case "zipAccounts": language.string("This ZIP file holds more than one account. Export one account at a time.")
        case "zipNoBankFile": language.string("There is no bank file in this ZIP file.")
        case "zipLayout": language.string("A file in this ZIP needs its columns checked. Unzip it and import that file on its own.")
        case "xlsx": language.string("This Excel file could not be read. Export it as CSV, or save it again as .xlsx.")
        case "xls": language.string("Old Excel files (.xls) can’t be read. Export as CSV, or save it as .xlsx.")
        case "empty": language.string("The file is empty.")
        case "noTable": language.string("No table of payments was found in this file.")
        case "headerMismatch": language.string("The columns of this file don’t match its saved layout.")
        case "camt": language.string("This XML file is not a bank statement Aresium can read.")
        case "mt940": language.string("This MT940 file could not be read.")
        case "amountLimit": language.string("An amount in this file is too large to count. Nothing was imported.")
        case "amountDecimals": language.string("An amount in this file has more than three decimals. Nothing was imported.")
        default: language.string("This file could not be read.")
        }
    }

    /// The line on top of a file that asks again: what changed since the person said Yes.
    static func changed(_ change: ImportChange, language: AppLanguage = .current) -> String {
        switch change {
        case let .home(home): language.string("Aresium now adds up in \(home.code). Please check this file again.")
        case .restored: language.string("A backup was restored in the meantime. Please check this file again.")
        case .columns: language.string("The saved columns of this bank have changed. Please check this file again.")
        case .account: language.string("This file’s payments would go to another account now. Please check it again.")
        case .payments: language.string("Your stored payments have changed. Please check this file again.")
        case .reading: language.string("This file reads differently now. Please check it again.")
        }
    }

    /// Why a file that no window waits for was set aside: the store changed while it was read. Nil: in something without a
    /// word of its own.
    static func outdated(_ change: ImportChange? = nil, language: AppLanguage = .current) -> String {
        if case .home? = change, let change { return changed(change, language: language) }
        return language.string("Aresium’s data changed while this file was read. Please try again.")
    }

    /// Why nothing of a file is imported, though it could be read, and what to do.
    static func refused(_ refusal: ImportRefusal, language: AppLanguage = .current) -> String {
        switch refusal {
        case .currenciesDisagree:
            language.string("This file and an earlier import give a payment different currencies. Nothing was imported.")
        case let .unreadBookings(count):
            language.string("\(count) bookings in this file can’t be read, so its sums would be wrong. Nothing was imported. Download the file again.")
        case let .withoutTransactionID(count):
            language.string("\(count) rows of this PayPal file have no transaction ID. Nothing was imported. Download it from PayPal again.")
        case let .notCompleted(statuses):
            language.string("PayPal hasn’t completed every payment in this file (\(statuses.map { "\($0.status.isEmpty ? "?" : $0.status): \($0.count)" }.joined(separator: ", "))). Nothing was imported. Download it again once they are completed.")
        case let .transactionIDTwice(count):
            language.string("\(count) transaction IDs in this PayPal file stand for payments with different days or amounts. Nothing was imported. Download it from PayPal again.")
        case let .storedOtherwise(count, conflict):
            language.string("\(count) payments in this PayPal file are stored with another day or amount. Nothing was imported.")
                + " " + instead(conflict, language: language)
        case let .shortFileStored(conflict):
            language.string("PayPal payments from these days are stored already, from PayPal’s short file. They would count twice, so nothing was imported.")
                + " " + instead(conflict, language: language)
        }
    }

    /// What to delete before the file can be imported, what goes with it, and which days to download again.
    private static func instead(_ conflict: StoredConflict, language: AppLanguage) -> String {
        let imports = names(of: conflict, language: language)
        let delete = conflict.imports.count == 1 ? language.string("Delete this import first: \(imports).")
            : language.string("Delete these imports first: \(imports).")
        let days = period(conflict.firstDay, conflict.lastDay, language: language)
        let download = conflict.swappedDays.map { swapped in
            language.string("Then import PayPal’s full file for \(days) and, if day and month were swapped, for \(period(swapped.lowerBound, swapped.upperBound, language: language)).")
        } ?? language.string("Then import PayPal’s full file for \(days).")
        return [delete, download, loss(of: conflict, language: language)].compactMap(\.self).joined(separator: " ")
    }

    /// The imports in a file's way, each with its days: "“october.csv” (1 – 31 Oct 2026)".
    private static func names(of conflict: StoredConflict, language: AppLanguage) -> String {
        conflict.imports.map { item in
            let days = period(item.firstDay, item.lastDay, language: language)
            return item.name.map { language.string("“\($0)” (\(days))") } ?? days
        }.formatted(.list(type: .and).locale(language.locale))
    }

    /// What deleting them takes along; nil: nothing that a new import doesn't bring back.
    private static func loss(of conflict: StoredConflict, language: AppLanguage) -> String? {
        let loss = conflict.loss
        guard !loss.isNothing else { return nil }
        let lost = [(loss.categories, language.string("\(loss.categories) categories you chose")),
                    (loss.names, language.string("\(loss.names) names you gave")),
                    (loss.receipts, language.string("\(loss.receipts) joined receipts")),
                    (loss.paybacks, language.string("\(loss.paybacks) linked paybacks")),
                    (loss.fixedCosts, language.string("\(loss.fixedCosts) choices on fixed costs or regular income"))]
            .filter { $0.0 > 0 }.map(\.1).formatted(.list(type: .and).locale(language.locale))
        return language.string("Deleting loses \(lost).")
    }

    /// Days the account has already, which the file fills with other payments.
    static func knownDays(_ days: ImportStop.KnownDays, language: AppLanguage = .current) -> String {
        if days.missing == days.rows { return language.string("This account already has other payments from this period.") }
        return language.string("This account already has payments from these days, but \(days.missing) of these \(days.rows) aren’t among them.")
    }

    /// Rows that are stored already with another day or amount: how many they are, each of the first ones both ways, and
    /// what to do when the file has them right.
    static func readDifferently(_ stop: ImportStop.ReadDifferently, home: HomeCurrency = .current, language: AppLanguage = .current)
        -> (title: String, rows: [String], remedy: String) {
        func value(_ value: ImportStop.Reread.Value) -> String {
            ReceiptPageWording.shortDate(value.day, language: language) + ", "
                + ForeignMoney.payment(Double(value.amount) ?? 0, currency: value.currency, home: home, language: language)
        }
        let imports = names(of: stop.earlier, language: language)
        let delete = stop.earlier.imports.count == 1 ? language.string("If this file is right, delete this import first: \(imports).")
            : language.string("If this file is right, delete these imports first: \(imports).")
        // The imports can hold far more than this file, which then has to come back from other ones.
        let again = language.string("That deletes \(stop.earlier.loss.payments) payments. Then import your files for all of these days again, this one first.")
        return (language.string("\(stop.rows.count) payments in this file are stored already, but were read differently."),
                stop.rows.prefix(FileCheckModel.shownPayments).map { row in
                    language.string("\(row.title): \(value(row.file)) in this file, stored as \(value(row.stored))")
                },
                [delete, again, loss(of: stop.earlier, language: language)].compactMap(\.self).joined(separator: " "))
    }

    /// "1 Sep – 31 Oct 2026"; one day alone as itself.
    static func period(_ first: String, _ last: String, language: AppLanguage = .current) -> String {
        guard first != last, let start = ReceiptDay.date(first), let end = ReceiptDay.date(last), start < end
        else { return ReceiptPageWording.shortDate(last, language: language) }
        let calendar = ReceiptDay.calendar
        return DayWording.unbroken((start..<end).formatted(Date.IntervalFormatStyle(locale: language.locale, calendar: calendar,
                                                                                    timeZone: calendar.timeZone)
            .day().month(.abbreviated).year()))
    }

    /// Why a file that can be read waits for the person.
    static func asks(_ question: FileQuestion, language: AppLanguage = .current) -> String {
        question.openCode == nil ? language.string("Please check this file before it is imported.")
            : language.string("This file doesn’t say the currency of every payment.")
    }

    private static func refusal(_ details: RefusalDetails, code: String, language: AppLanguage) -> String? {
        // The row as a spreadsheet counts it.
        let cell = details.row.flatMap { row in details.column.map { (row: row + 1, column: $0) } }
        // In a ZIP: which of its files.
        let named = { (words: String) in details.member.map { "\($0): \(words)" } ?? words }
        return switch details.reason {
        case .mixedHeader, .conflictingUnit:
            language.string("This file names two currencies for one amount. Nothing was imported.")
        case .componentCurrency, .componentAmount:
            language.string("A fee in this file can’t be added to its payment. Nothing was imported.")
        // Another account number, none at all or another currency: the engine doesn't say which.
        case .accountCurrency where code == "zipAccounts":
            language.string("Aresium can’t tell that all files in this ZIP are from one account in one currency. Nothing was imported. Unzip it and import them one by one.")
        case .accountCurrency:
            language.string("This file has payments from several accounts. Nothing was imported. Export one account at a time.")
        case .duplicateBooking:
            language.string("Two files in this archive disagree about the same payment. Import them one by one.")
        case .paypalShortLayout:
            named(language.string("This is PayPal’s short file, without transaction IDs or net amounts. Get the full one as CSV: “How do I get my file?” → PayPal."))
        case .paypalDate:
            cell.map { named(language.string("The date in row \($0.row) (“\($0.column)”) can’t be read or doesn’t fit the others. Nothing was imported. Download the file from PayPal again.")) }
        case .paypalAmount:
            cell.map { named(language.string("The amount in row \($0.row) (“\($0.column)”) can’t be read. Nothing was imported. Download the file from PayPal again.")) }
        case .mixedArchive:
            language.string("This ZIP file holds PayPal’s file and a bank’s. Unzip it and import them one by one.")
        case .severalFormats:
            language.string("This ZIP file has files in different formats. Nothing was imported. Unzip it and import the files one by one.")
        case .paypalDateInArchive:
            details.member.map { language.string("The dates in “\($0)” can be read in two ways. Unzip this file and import that one on its own.") }
        case .severalSheets:
            language.string("This Excel file has payments on several sheets. Save each sheet as its own file and import them one by one.")
        case .unknown: nil
        }
    }

    /// "12 new, 3 already there, 10 sorted, 2 not sorted" (and how many files failed); "not sorted" is the name the
    /// dashboard shows for payments without a category (`CategoryName`).
    static func summary(_ results: [PhoneImportResult], language: AppLanguage = .current) -> String {
        let added = results.reduce(0) { $0 + $1.added }, already = results.reduce(0) { $0 + $1.already }
        let sorted = results.reduce(0) { $0 + $1.sorted }, waiting = results.reduce(0) { $0 + $1.waiting }
        let failed = results.filter(\.failed).count
        var line = language.string("\(added) new, \(already) already there, \(sorted) sorted, \(waiting) not sorted")
        let joined = results.reduce(0) { $0 + $1.receiptsJoined }
        if joined > 0 { line += ", " + language.string("\(joined) receipts joined") }
        if failed > 0 { line += ", " + language.string("\(failed) files failed") }
        return line
    }

    static func differences(_ results: [PhoneImportResult], language: AppLanguage = .current) -> [String] {
        let kept = results.reduce(0) { $0 + $1.keptOtherCurrency }
        let twins = results.reduce(0) { $0 + $1.sameDayOtherCurrency }
        let changed = results.reduce(0) { $0 + $1.changedAmount }
        let late = results.reduce(0) { $0 + $1.newOnImportedDays }
        var lines: [String] = []
        if kept > 0 { lines.append(language.string("\(kept) already there in another currency")) }
        if twins > 0 {
            lines.append(twins == 1 ? language.string("1 has a twin in another currency on the same day")
                : language.string("\(twins) have a twin in another currency on the same day"))
        }
        if changed > 0 { lines.append(changedAmount(changed, language: language)) }
        if late > 0 { lines.append(language.string("\(late) new on days you had already imported")) }
        return lines + leftOut(results.flatMap(\.leftOut), language: language)
    }

    /// Payments that weren't added because another account has them: a line for each such account.
    static func leftOut(_ payments: [LeftOutPayments], language: AppLanguage = .current) -> [String] {
        Dictionary(grouping: payments, by: \.account).values.sorted { $0[0].name < $1[0].name }.map { payments in
            let count = payments.reduce(0) { $0 + $1.count }
            return language.string("\(count) left out: they are in “\(payments[0].name)”.")
        }
    }

    /// Known payments the file has with another day or amount: said before a Yes and in the result.
    static func changedAmount(_ count: Int, language: AppLanguage = .current) -> String {
        language.string("\(count) already there with another day or amount")
    }

    /// PayPal's file beside imports of the same days of which nobody can tell whether they hold the same payments.
    static func untold(_ results: [PhoneImportResult], language: AppLanguage = .current) -> String? {
        let names = results.flatMap(\.untoldImports).map { $0.name ?? period($0.firstDay, $0.lastDay, language: language) }
        guard !names.isEmpty else { return nil }
        return language.string("If one of these earlier imports came from PayPal, its payments count twice: \(Set(names).sorted().formatted(.list(type: .and).locale(language.locale))).")
    }

    static func unread(_ results: [PhoneImportResult], language: AppLanguage = .current) -> String? {
        let skipped = results.reduce(0) { $0 + $1.skippedBookedCount }
        guard skipped > 0 else { return nil }
        return language.string("\(skipped) bookings couldn’t be read.")
    }
}

/// The dashboard, a payment's detail, Switch, Add and imports from the phone's own store (`PhoneLedger`)
/// and the shared engine (`AresiumEngine`), nothing over the network. Also the phone-only work the new screens use:
/// categories, the merchant question, layouts, export and restore.
@MainActor @Observable
final class PhoneBackend {
    @ObservationIgnored let ledger: PhoneLedger
    @ObservationIgnored let engine: AresiumEngine
    /// What the store holds, for the first screen and Settings; refreshed after every change.
    private(set) var summary = LedgerSummary()
    private(set) var catalog: CategoryCatalog?
    /// Published preference; all stored names survive switching it off.
    private(set) var ownNames: Bool

    func setOwnNames(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.ownNamesKey)
        ownNames = enabled
    }
    /// Published preference; the links themselves stay whichever way it is set.
    private(set) var subtractPaybacks: Bool

    func setSubtractPaybacks(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.subtractPaybacksKey)
        subtractPaybacks = enabled
    }

    private(set) var cardPurchaseAnswer: CardPurchaseAnswer?

    private func saveCardPurchaseAnswer(_ answer: CardPurchaseAnswer?) {
        guard cardPurchaseAnswer != answer else { return }
        CardPurchaseAnswer.write(answer, to: defaults)
        cardPurchaseAnswer = answer
    }

    private func recheckCardPurchaseAnswer() async {
        guard cardPurchaseAnswer?.accountID != nil, let accounts = try? await ledger.cardPurchaseAccounts(), !isEnded else { return }
        saveCardPurchaseAnswer(cardPurchaseAnswer?.kept(with: accounts))
    }

    /// Answer against the accounts that were on screen. If the ledger changed while the question
    /// was open, refresh it before taking an answer.
    func answerCardPurchases(paidFrom id: String?, matching token: LedgerRevision) async throws {
        let observer = await ledger.batchObserver()
        let accounts = try await ledger.cardPurchaseAccounts()
        try checkActive()
        guard let answer = CardPurchaseAnswer.given(for: id, among: accounts),
              observer.publish(at: token, { saveCardPurchaseAnswer(answer) }) else { throw BatchChangeError.changed }
    }

    var dashboardPreferences: DashboardPreferences {
        DashboardPreferences(ownNames: ownNames, subtractPaybacks: subtractPaybacks,
                             cardPurchaseAnswer: cardPurchaseAnswer)
    }
    /// Today as `YYYY-MM-DD` for the dashboard (tests pin it).
    @ObservationIgnored var today: () -> String = { LedgerExport.day(.now) }
    /// "Is this the same payment?" for waiting card receipts, found after a bank import (`matchWaitingReceipts`): asked
    /// once each, after the category picker when both are due (ContentView presents them).
    var receiptQuestions: [ReceiptQuestion] = []
    /// A write that invalidates questions can finish while an offer is being assembled.
    @ObservationIgnored var receiptQuestionRevision = 0
    @ObservationIgnored var answeringReceiptQuestions: Set<UUID> = []
    @ObservationIgnored private var runningImportWork: Set<UUID> = []
    private(set) var importEdit: ImportEdit?
    private(set) var restoreRefreshProblem: String?
    private(set) var restoredPaymentCountAwaitingRefresh: Int?
    @ObservationIgnored var admissionDidChange: (() async -> Void)?

    static let learnedVersionKey = "aresium.phone.learnedEngineVersion"
    static let sortingRevision = 1
    static let sortingRevisionKey = "aresium.phone.sortingRevision"
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private(set) var isEnded = false
    @ObservationIgnored private let engineVersion: () throws -> String
    @ObservationIgnored let countedTwice: CountedTwice
    private static let storageLog = Logger(subsystem: "de.ares-empire.aresium", category: "storage")

    init(ledger: PhoneLedger, engine: AresiumEngine, defaults: UserDefaults = .standard,
         engineVersion: @escaping () throws -> String = PhoneBackend.bundledEngineVersion) {
        self.ledger = ledger
        self.engine = engine
        self.defaults = defaults
        self.ownNames = defaults.object(forKey: Self.ownNamesKey) as? Bool ?? true
        self.subtractPaybacks = defaults.object(forKey: Self.subtractPaybacksKey) as? Bool ?? true
        self.cardPurchaseAnswer = CardPurchaseAnswer.read(from: defaults)
        self.engineVersion = engineVersion
        countedTwice = CountedTwice(defaults: defaults)
    }

    /// Stop main-actor writes before the holder waits for the ledger's executor.
    func end() { isEnded = true }

    /// Reads the engine's categories and the store's numbers; call once after opening.
    func load() async throws {
        let catalog = try await engine.catalog()
        self.catalog = catalog
        await ledger.configurePaybacks(catalog: catalog)
        countedTwice.storeOpened(countedBefore: defaults.string(forKey: Self.learnedVersionKey) != nil)
        try await refreshAfterSortingIfNeeded()
        _ = try await runImportWork { _ in true }
        // The app can have ended between an account's deletion and the answer's own save.
        try await refresh(revalidatingCardPurchaseAnswer: true)
    }

    private func refreshAfterSortingIfNeeded() async throws {
        try checkActive()
        do {
            try await sortIfNeeded()
        } catch {
            if error is CancellationError || error as? LedgerError == .ended { throw error }
            try checkActive()
            Self.storageLog.error("the store sort stays due: \(String(describing: type(of: error)), privacy: .public) \(String(describing: error), privacy: .private)")
        }
        try await refresh()
        try checkActive()
    }

    private func sortIfNeeded() async throws {
        let version = try engineVersion()
        let rebuild = defaults.string(forKey: Self.learnedVersionKey) != version
        let due = defaults.integer(forKey: Self.sortingRevisionKey) < Self.sortingRevision
        guard rebuild || due else { return }
        // Keep old rules and add current keys from manual corrections for shops without a saved rule.
        if rebuild { try await ledger.rebuildMerchantRules(engine: engine) }
        try await sort()
        // A launch or restore cut short leaves the unfinished sort due at the next launch.
        try checkActive()
        if rebuild { defaults.set(version, forKey: Self.learnedVersionKey) }
        if due { defaults.set(Self.sortingRevision, forKey: Self.sortingRevisionKey) }
    }

    private func checkActive() throws {
        guard !isEnded else { throw LedgerError.ended }
        try Task.checkCancellation()
    }

    /// Rebuild learned keys when the bundled sorting code changes. The source pin is for attribution.
    nonisolated static func bundledEngineVersion() throws -> String {
        guard let url = AresiumEngine.bundledScriptURL() else { throw EngineError.missingBundle }
        let script = try Data(contentsOf: url, options: .mappedIfSafe)
        return SHA256.hash(data: script).map { String(format: "%02x", $0) }.joined()
    }

    func refresh(revalidatingCardPurchaseAnswer: Bool = false) async throws {
        let interval = PickerTiming.begin("refresh")
        defer { interval.end() }
        #if DEBUG
        try await beforeRefresh?()
        #endif
        let observer = await ledger.batchObserver()
        for _ in 0..<3 {
            let token = observer.token
            let value = try await ledger.summary()
            let accounts = revalidatingCardPurchaseAnswer && cardPurchaseAnswer?.accountID != nil
                ? try await ledger.cardPurchaseAccounts() : nil
            guard !isEnded else { throw LedgerError.ended }
            let published = observer.publish(at: token) {
                PickerTiming.measure("summary.publish") { if summary != value { summary = value } }
                if let accounts { saveCardPurchaseAnswer(cardPurchaseAnswer?.kept(with: accounts)) }
                restoredPaymentCountAwaitingRefresh = nil
            }
            if published { return }
        }
        throw BatchChangeError.changed
    }

    /// The numbers after a change that is saved already. When they can't be read now (the store kept changing), the change
    /// still counts and keeps its undo; the next refresh brings the numbers. Only a store that has ended ends the work.
    func refreshAfterSave() async throws {
        do { try await refresh() } catch {
            if error as? LedgerError == .ended { throw error }
            Self.storageLog.error("could not refresh after a saved change: \(String(describing: error), privacy: .private)")
        }
    }

    /// The person's categories as the screens and the dashboard name them, in the app's language.
    func categories(language: AppLanguage = .current) async throws -> PhoneCategoryList {
        let catalog = try await catalogValue()
        return PhoneCategoryList(catalog: catalog, chosen: try await ledger.chosen(), language: language)
    }

    var hasChosenCategories: Bool { summary.tickedCategories > 0 }

    // MARK: AresiumBackend

    #if DEBUG
    enum Work: Equatable { case dashboard, suggestions, detail, change, importFiles, restore, restoreRefresh, saveReceipt, updateReceipt, answerReceipt, refreshReceiptAnswer, joinReceipt }
    @ObservationIgnored var beforeWork: ((Work) async throws -> Void)?
    @ObservationIgnored var beforeReceiptJoin: ((LedgerReceipt, String) async throws -> Void)?
    @ObservationIgnored var beforeSort: (() async throws -> Void)?
    @ObservationIgnored var beforeRefresh: (() async throws -> Void)?
    /// Between a file's reading and its storing.
    @ObservationIgnored var beforeStore: (() async throws -> Void)?
    @ObservationIgnored var accountsFailure: AccountsProjection?
    #endif

    func dashboard(language: AppLanguage = .current) async throws -> Dashboard {
        #if DEBUG
        try await beforeWork?(.dashboard)
        if let accountsFailure {
            var dashboard = try await buildDashboard(language: language)
            dashboard.accounts = accountsFailure
            return dashboard
        }
        #endif
        return try await buildDashboard(language: language)
    }

    private func buildDashboard(language: AppLanguage = .current) async throws -> Dashboard {
        let catalog = try await catalogValue()
        for _ in 0..<3 {
            do {
                return try await ledger.dashboard(engine: engine, catalog: catalog, language: language, today: today(),
                                                  preferences: dashboardPreferences)
            } catch BatchChangeError.changed { try checkActive() }
        }
        throw BatchChangeError.changed
    }

    func transactionDetail(id: String) async throws -> TransactionDetail {
        #if DEBUG
        try await beforeWork?(.detail)
        #endif
        return try await buildDetail(id: id)
    }

    private func buildDetail(id: String) async throws -> TransactionDetail {
        let observer = await ledger.batchObserver()
        let catalog = try await catalogValue()
        for _ in 0..<3 {
            let token = observer.token
            var detail = try await ledger.namedDetail(id: id, engine: engine, catalog: catalog, language: .current, enabled: ownNames)
            let dashboard = try await buildDashboard()
            guard token == dashboard.ledgerRevision, token == observer.token else { continue }
            detail.applyDashboard(from: dashboard, catalog: catalog)
            let links = try await ledger.storedPaybackLinks(for: id, matching: dashboard)
            guard token == observer.token else { continue }
            if detail.amount < 0 {
                let active = detail.paidBackBy ?? []
                let dormant = links.filter { link in !active.contains { $0.payment == link.payment } }
                if !dormant.isEmpty { detail.paidBackBy = active + dormant }
            } else {
                let active = detail.paysBack ?? []
                let dormant = links.filter { link in !active.contains { $0.payment == link.payment } }
                if !dormant.isEmpty { detail.paysBack = active + dormant }
            }
            detail.ledgerRevision = token
            return detail
        }
        throw BatchChangeError.changed
    }

    /// Moves the payment by hand and asks before changing what its shop teaches when there is a conflict.
    func switchCategory(id: String, to category: String, expectedRevision: LedgerRevision? = nil,
                        offerOnOtherSide: Set<String> = []) async throws -> SwitchResult {
        #if DEBUG
        try await beforeWork?(.change)
        #endif
        return try await changeCategory(id: id, to: category, extras: nil,
                                        expectedRevision: expectedRevision, offerOnOtherSide: offerOnOtherSide)
    }

    private func changeCategory(id: String, to category: String, extras: [String]?,
                                expectedRevision: LedgerRevision?, offerOnOtherSide: Set<String>) async throws -> SwitchResult {
        let result: BatchChangeResult
        if let extras {
            let list = try await categories()
            guard let payment = try await ledger.countedPayment(id) else { throw LedgerError.notFound }
            let kept = extras.compactMap { list.name(of: $0) }
            let removed = payment.extraCategories.filter { !extras.contains($0) }.compactMap { list.name(of: $0) }
            result = try await batch(ids: [id], action: .editCategories(added: [category] + kept, removed: removed,
                                        dropCurrent: payment.category.flatMap { list.name(of: $0) }),
                                     expectedRevision: expectedRevision, offerOnOtherSide: offerOnOtherSide)
        } else {
            result = try await batch(ids: [id], action: .switchCategory(category),
                                     expectedRevision: expectedRevision, offerOnOtherSide: offerOnOtherSide)
        }
        let detail = try await buildDetail(id: id)
        let followUp = result.followUp.map { question in
            MerchantFollowUp(shop: question.shop ?? detail.place, category: question.category, count: question.count,
                             unsortedCount: question.unsortedCount, exactNames: question.exactNames) {
                _ = try await question.apply($0)
            }
        }
        return SwitchResult(detail: detail, followUp: followUp, undo: result.undo)
    }

    /// Add's saved answer. Promoting an extra shares Switch's mutation, learning and follow-up code above.
    func saveTags(id: String, categories names: [String], dropCurrent: Bool, expectedRevision: LedgerRevision,
                  offerOnOtherSide: Set<String> = []) async throws -> SwitchResult {
        #if DEBUG
        try await beforeWork?(.change)
        #endif
        let observer = await ledger.batchObserver()
        guard observer.token == expectedRevision else { throw BatchChangeError.changed }
        let list = try await categories()
        let stored = try await ledger.countedPayment(id)
        let dashboard = try await buildDashboard()
        guard dashboard.ledgerRevision == expectedRevision else { throw BatchChangeError.changed }
        guard let payment = stored else { throw LedgerError.notFound }
        let becameUncategorised = dashboard.effectivelyUncategorisedPayments.contains(id)
        // Own transfers and Savings & investing are never added as an extra; one a payment has from before may stay.
        let ids = try names.map { name in
            guard let id = list.id(named: name),
                  !CategoryCatalog.alwaysThere.contains(id) || payment.extraCategories.contains(id)
            else { throw LedgerError.notFound }
            return id
        }
        // The first one picked becomes its category; an extra that is always there came from before and stays an extra.
        if dropCurrent || payment.category == nil || becameUncategorised,
           let first = ids.firstIndex(where: { !CategoryCatalog.alwaysThere.contains($0) }) {
            var extras = ids
            extras.remove(at: first)
            return try await changeCategory(id: id, to: names[first], extras: extras,
                                            expectedRevision: expectedRevision, offerOnOtherSide: offerOnOtherSide)
        }
        let added = zip(names, ids).filter { !payment.extraCategories.contains($0.1) && payment.category != $0.1 }.map(\.0)
        let removed = payment.extraCategories.filter { !ids.contains($0) }.compactMap { list.name(of: $0) }
        let result = try await batch(ids: [id], action: .editCategories(added: added, removed: removed, dropCurrent: nil),
                                     expectedRevision: expectedRevision, offerOnOtherSide: offerOnOtherSide)
        let detail = try await buildDetail(id: id)
        let followUp = result.followUp.map { question in
            MerchantFollowUp(shop: question.shop ?? detail.place, category: question.category, count: question.count,
                             added: added, removed: removed) { _ = try await question.apply($0) }
        }
        return SwitchResult(detail: detail, followUp: followUp)
    }

    /// Reads each file with the engine (and the layouts the person confirmed), stores the payments that are new, then
    /// sorts: all payments in one `sortPayments` call (the own-transfer rules look across them), applied to the new
    /// ones and to the ones it affects (`PhoneLedger.applySort`).
    func importFiles(_ files: [ImportFile]) async throws -> [PhoneImportResult] {
        try await importFiles(attempts: files.map { ImportAttempt(file: $0) })
    }

    /// Imports made-up files, for the tour and the samples: nobody is there to answer, so what one asks is taken as its
    /// window would propose it.
    @discardableResult
    func importMadeUp(_ files: [ImportFile]) async throws -> [PhoneImportResult] {
        var attempts = files.map { ImportAttempt(file: $0) }
        var results: [PhoneImportResult] = []
        while !attempts.isEmpty {
            var taken = try await importFiles(attempts: attempts)
            var asked = attempts[taken.count - 1]
            attempts.removeFirst(taken.count)
            if let result = taken.last, let choice = Self.proposed(by: result, after: asked.choice) {
                (asked.choice, asked.basis) = (choice, taken.last?.basis)
                attempts.insert(asked, at: 0)
                taken.removeLast()
            }
            results += taken
        }
        return results
    }

    /// The answer a made-up file gets to its question; nil: there is none left to give.
    private static func proposed(by result: PhoneImportResult, after choice: ImportChoice) -> ImportChoice? {
        var choice = choice
        guard choice.yes == nil, let question = result.question else { return nil }
        if let content = question.content {
            choice.yes = content
        } else if let overlap = question.overlap {
            // The samples of one person: payments that look the same are.
            var answers = choice.answers ?? ImportAnswers()
            answers.overlaps.append(.init(account: overlap.account, payments: overlap.payments, answer: overlap.beginsAccount ? .sameAccount : .leaveOut))
            choice.answers = answers
        } else if choice.goesTo == nil, let account = question.account {
            // Nothing is proposed: it belongs to the account the earlier ones of its kind made.
            let made = account.choices.first { $0.id == result.askedAccount?.id }
            choice.goesTo = made.map { AccountPick.stored($0.id) } ?? .new(account.newName)
        } else { return nil }
        return choice
    }

    /// The results of the files it took, in their order. It stops after the first one that asks: its answer can decide what
    /// the store adds up in and what the later ones are read with, so they wait for it.
    func importFiles(attempts: [ImportAttempt]) async throws -> [PhoneImportResult] {
        #if DEBUG
        try await beforeWork?(.importFiles)
        #endif
        var results: [PhoneImportResult] = []
        for attempt in attempts {
            try checkActive()
            var result = PhoneImportResult(name: attempt.file.name, attemptID: attempt.id)
            do {
                if let (record, added) = try await ledger.recordedImport(attempt.id) {
                    result.record(added, account: record.account)
                    result.replayedAttempt = true
                    // Only while the store still adds up in what was taken unasked.
                    if let question = attempt.saved.homeQuestion, try await ledger.homeCurrency() == question.preset {
                        result.homeQuestion = question
                    }
                } else {
                    try await read(attempt, into: &result)
                }
            } catch LedgerError.importDeleted {
                result.deleted = true
            } catch let error as EngineError {
                result.error = error
            } catch let LedgerError.homeChanged(home) {
                result.outdated = .home(home)
            } catch LedgerError.readingOutdated {
                result.outdated = .reading
            } catch {
                guard let refusal = ImportRefusal(error) else { throw error }
                result.refusal = refusal
            }
            results.append(result)
            if result.asks { break }
        }
        let attempts = Set(attempts.map(\.id))
        let round = try await runImportWork { $0.importID.map(attempts.contains) ?? false }
        results = try await recount(results)
        for payment in round.joined.values {
            if let index = results.firstIndex(where: { $0.newIDs.contains(payment) }) { results[index].receiptsJoined += 1 }
        }
        try await refresh(revalidatingCardPurchaseAnswer: true)
        return results
    }

    /// One file: stored, or left alone with what it asks. When the store no longer has what it was read with, it is read once
    /// more with what the store has now; the answers given before are proposals then.
    private func read(_ attempt: ImportAttempt, into result: inout PhoneImportResult) async throws {
        do {
            try await take(attempt, basis: try await basis(for: attempt), into: &result)
        } catch let error as LedgerError where error.isOutdated {
            try await take(attempt, basis: try await ledger.readBasis(), into: &result)
        }
    }

    /// What its question was read with; else what the store has now.
    private func basis(for attempt: ImportAttempt) async throws -> ReadBasis {
        if let basis = attempt.basis { basis } else { try await ledger.readBasis() }
    }

    private func take(_ attempt: ImportAttempt, basis: ReadBasis, into result: inout PhoneImportResult) async throws {
        let choice = attempt.choice
        let read: ReadFile
        switch try await fileAnswer(attempt, basis: basis, choice: choice) {
        case let .layout(guess, readings):
            result.layoutGuess = guess
            result.readings = readings
            result.askedAccount = await bankAccount(of: attempt.file, guess: guess, basis: basis, choice: choice)
            result.basis = basis
            result.change = choice.yes.map { $0.home == basis.counted ? .reading : .home(basis.counted) }
            return
        case let .dates(reads):
            // The same refusal either way isn't worth a question.
            var refusals: [ImportRefusal?] = []
            for read in reads.map(\.read) { refusals.append(try await refusal(of: read)) }
            if let refusal = refusals.first ?? nil, refusals.allSatisfy({ $0 == refusal }), !reads[0].read.mayStillHelp(with: refusal) { throw refusal }
            result.dateReadings = reads.map { DateReading($0.read, order: $0.order) }
            result.basis = basis
            return
        case let .read(file): read = file
        }
        try checkActive()
        #if DEBUG
        try await beforeStore?()
        #endif
        func ask(_ question: FileQuestion) async throws {
            if choice.dates == nil { result.question = question } else {
                // Both ways again: the answer is the one shown first.
                result.dateReadings = try await dateReadings(of: attempt, basis: basis, choice: choice).map { DateReading($0.read, order: $0.order) }
            }
            result.askedAccount = read.account
            result.basis = basis
        }
        do {
            switch try await ledger.add(read) {
            case let .asks(proposal):
                result.change = choice.yes.flatMap { proposal.change(of: read, since: $0) }
                try await ask(FileQuestion(read, proposal: proposal))
            case let .saved(added, account):
                guard let account else { return }
                // Before the work can be stopped: the file is stored, and its account can end the answer.
                await recheckCardPurchaseAnswer()
                try checkActive()
                result.record(added, account: account)
                if added.firstHome != nil, choice.home == nil, case .ask = read.firstHome { result.homeQuestion = read.firstHome }
                attempt.saved.homeQuestion = result.homeQuestion
                // A file read with a layout the person confirmed may offer to send its format.
                if read.file.format == "csv", read.file.bank == nil, let used = read.file.layout, !read.isBanksOwn {
                    result.bankFormat = await bankFormat(of: used, read: read.file)
                }
            }
        } catch {
            // Another answer may still help: the window shows it with the refusal.
            guard let refusal = ImportRefusal(error), choice.yes == nil, choice.dates != nil || read.mayStillHelp(with: refusal)
            else { throw error }
            try await ask(FileQuestion(read, refusal: refusal))
        }
    }

    /// What the engine makes of a file with these answers.
    private enum FileAnswer {
        case read(ReadFile)
        case dates([(order: DateOrder, read: ReadFile)])
        case layout(LayoutGuess, [FileReading])
    }

    /// The one way a file of an attempt is read, first and again. The answers' layout is the only one it is read with; without
    /// one, those of its basis. A file they can't read is read as if none were saved, so the person can say how it looks. Not
    /// where only the currency they picked can't be used, and a ZIP of several accounts stays one however its tables are read.
    private func fileAnswer(_ attempt: ImportAttempt, basis: ReadBasis, choice: ImportChoice) async throws -> FileAnswer {
        var saved = basis.layouts, layouts = choice.layout.map { [$0] } ?? saved
        let options = basis.options(rows: choice.rows, dateOrder: choice.dates)
        let file: BankFile
        do {
            file = try await engine.readBankFile(attempt.file.data, layouts: layouts, options: options)
        } catch let EngineError.bankFile(code, _, _) where code != "zipAccounts" && choice.layout == nil && choice.rows == nil && !saved.isEmpty {
            (saved, layouts) = ([], [])
            file = try await engine.readBankFile(attempt.file.data, layouts: [], options: options)
        }
        if let guess = file.needsLayout {
            return .layout(guess, await readings(of: attempt.file, layouts: layouts, options: options))
        }
        if choice.dates == nil, file.dateOrderFrom == .default { return .dates(try await dateReadings(of: attempt, basis: basis, choice: choice)) }
        let check = try file.checkedCurrencies()
        let isBanksOwn = file.layout?.isBanksOwn(saved: saved) == true
        let named = AccountKey.account(for: file, bankProfile: isBanksOwn ? file.layout?.profile : nil)
        var read = ReadFile(file: file, name: attempt.file.name, attemptID: attempt.id, basis: basis, choice: choice, check: check,
                            account: choice.account(for: named),
                            firstHome: .of(check, codes: file.currencyCodes, region: basis.counted), isBanksOwn: isBanksOwn)
        if file.source == "paypal" {
            // The ledger can't ask the engine: it compares only the headings it finds here.
            for headings in try await ledger.storedHeadings() {
                read.shortHeadings[headings] = try await engine.isPaypalShortLayout(headings)
            }
        }
        return .read(read)
    }

    /// PayPal's file in both orders of its dates, the answered one first, else the region's.
    private func dateReadings(of attempt: ImportAttempt, basis: ReadBasis, choice: ImportChoice) async throws
        -> [(order: DateOrder, read: ReadFile)] {
        let first = choice.dates ?? (basis.hints?.dateOrder == .dmy ? .dmy : .mdy)
        var readings: [(DateOrder, ReadFile)] = []
        for order in [first, first == .dmy ? .mdy : .dmy] {
            var answered = choice
            answered.dates = order
            if case let .read(read) = try await fileAnswer(attempt, basis: basis, choice: answered) { readings.append((order, read)) }
        }
        return readings
    }

    private func refusal(of read: ReadFile) async throws -> ImportRefusal? {
        do { _ = try await ledger.admit(read) } catch {
            guard let refusal = ImportRefusal(error) else { throw error }
            return refusal
        }
        return nil
    }

    /// Reads a file that asks again with the window's answers, which add to those its attempt has, and says what it would do
    /// then. Nothing is stored. The newest answer is the one that counts: another currency can make a clear file unclear or
    /// unreadable. Throws an error that `isOutdated` when the store no longer has what the file was read with.
    func answer(for attempt: ImportAttempt, with choice: ImportChoice) async throws -> ReadAnswer {
        let read: ReadFile
        do {
            switch try await fileAnswer(attempt, basis: try await basis(for: attempt), choice: choice.adding(to: attempt.choice)) {
            case let .layout(guess, readings): return .layout(guess, readings)
            case let .dates(reads): return .dates(reads.map { DateReading($0.read, order: $0.order) })
            case let .read(file): read = file
            }
        } catch let error as EngineError {
            return .refused(error.localizedDescription)
        }
        do {
            return .question(FileQuestion(read, proposal: try await ledger.admit(read).proposal))
        } catch {
            guard let refusal = ImportRefusal(error) else { throw error }
            return .question(FileQuestion(read, refusal: refusal))
        }
    }

    /// The account of a recognised bank's file that needs an answer about its columns: once it is read with a layout,
    /// the engine no longer names the bank. Nil for a file whose bank isn't known.
    private func bankAccount(of file: ImportFile, guess: LayoutGuess, basis: ReadBasis, choice: ImportChoice) async -> LedgerAccount? {
        guard let layout = guess.layout, layout.isBanksOwn(saved: basis.layouts),
              let read = try? await engine.readBankFile(file.data, layouts: [layout], options: basis.options(rows: choice.rows)),
              read.needsLayout == nil
        else { return nil }
        return AccountKey.account(for: read, bankProfile: layout.profile)
    }

    /// The work is removed only after its sort and receipt round finish. Failure leaves it due across a launch.
    private func runImportWork(_ includes: (ImportFollowUp) -> Bool) async throws -> ReceiptMatchRound {
        let due = try await ledger.pendingImportWork().filter { includes($0) && !runningImportWork.contains($0.id) }
        guard !due.isEmpty else { return ReceiptMatchRound() }
        let ids = Set(due.map(\.id))
        runningImportWork.formUnion(ids)
        defer { runningImportWork.subtract(ids) }
        do {
            try checkActive()
            let fresh = Set(due.filter { $0.kind == .sortAndMatch }.flatMap(\.paymentIDs))
            try await sort(fresh: fresh)
            let round = fresh.isEmpty ? ReceiptMatchRound() : try await matchWaitingReceipts(among: fresh)
            if !round.joined.isEmpty { await handOverCategories() }
            try checkActive()
            try await ledger.finishImportWork(ids)
            return round
        } catch {
            if error is CancellationError || error as? LedgerError == .ended { throw error }
            Self.storageLog.error("import follow-up stays due: \(String(describing: error), privacy: .private)")
            return ReceiptMatchRound()
        }
    }

    /// Leaving an import out takes the payments that leave the dashboard with it (none another import keeps) out of
    /// every tab's selection, as deleting does; they keep their ids, so a tick would come back with them otherwise.
    func setImportLeftOut(_ id: UUID, to leftOut: Bool, token: LedgerRevision? = nil) async throws {
        try checkActive()
        let before = leftOut ? try await ledger.countedPayments().ids : []
        guard try await ledger.setImportLeftOut(id, to: leftOut, token: token) else { return }
        let removed = leftOut ? before.subtracting(try await ledger.countedPayments().ids) : []
        // Only for payments that come back. One that goes can leave a single pair of two that were in doubt, which decides
        // nothing.
        if !leftOut { await handOverCategories() }
        await finishImportEdit(removing: removed)
    }

    /// What the store adds up in from now on; false when it is that already. Nothing is sorted again.
    func setHomeCurrency(_ currency: HomeCurrency) async throws -> Bool { try await ledger.setHomeCurrency(currency) }

    func setTypedBalance(_ balance: TypedBalance?, accountID: String, matching token: LedgerRevision) async throws -> Bool {
        try checkActive()
        return try await ledger.setTypedBalance(balance, accountID: accountID, today: today(), matching: token)
    }

    func deletionPlan(_ id: UUID) async throws -> ImportDeletionPlan {
        try await ledger.deletionPlan(id, engine: engine, catalog: catalogValue(), today: today())
    }

    func deleteImport(_ id: UUID, plan: ImportDeletionPlan) async throws {
        try checkActive()
        let removed = try await ledger.deleteImport(id, plan: plan)
        await finishImportEdit(removing: removed)
    }

    func mergePlan(_ id: String, keeping candidate: String) async throws -> ImportMergePlan {
        try await ledger.mergePlan(id, keeping: candidate, engine: engine, catalog: catalogValue(), today: today())
    }

    func answerImportMark(_ id: String, keeping candidate: String?, plan: ImportMergePlan? = nil) async throws {
        try checkActive()
        let confirmed: ImportMergePlan?
        if let plan { confirmed = plan }
        else if let candidate { confirmed = try await mergePlan(id, keeping: candidate) }
        else { confirmed = nil }
        let removed = try await ledger.answerImportMark(id, keeping: candidate, plan: confirmed)
        await handOverCategories()
        await finishImportEdit(removing: removed)
    }

    private func finishImportEdit(removing removed: Set<String>) async {
        receiptQuestionRevision &+= 1
        importEdit = ImportEdit(removed: removed)
        await admissionDidChange?()
        if !receiptQuestions.isEmpty, let counted = try? await ledger.countedPayments() {
            receiptQuestions = receiptQuestions.compactMap { question in
                var question = question
                question.options.removeAll { !counted.ids.contains($0.id) }
                return question.options.isEmpty ? nil : question
            }
        }
        do { try await refresh(revalidatingCardPurchaseAnswer: true) } catch {
            Self.storageLog.error("could not refresh after import edit: \(String(describing: error), privacy: .private)")
        }
    }

    /// No category chosen yet: what an import adds waits as Not sorted, so the category picker follows it.
    var waitsForCategories: Bool { !hasChosenCategories }

    /// Each file's new payments counted as sorted or not as the store holds them now.
    func recount(_ results: [PhoneImportResult]) async throws -> [PhoneImportResult] {
        let sorted = try await ledger.sortedImportPaymentIDs()
        return PickerTiming.measure("import.recount") {
            return results.map { result in
                var file = result
                file.sorted = file.newIDs.filter(sorted.contains).count
                file.waiting = file.newIDs.count - file.sorted
                return file
            }
        }
    }

    // MARK: sorting

    /// Sorts with the engine and applies it: every payment in `fresh`, the unsorted ones, and those whose own-transfer
    /// status changed. Returns the new categories of `fresh`.
    @discardableResult
    func sort(fresh: Set<String> = []) async throws -> [String: String?] {
        #if DEBUG
        try await beforeSort?()
        #endif
        let interval = PickerTiming.begin("sort")
        defer { interval.end() }
        return try await ledger.sort(engine: engine, catalog: catalogValue(), fresh: fresh, today: today(),
                                     preferences: dashboardPreferences)
    }

    /// After a change that gave a bank payment its category or its pair. The change is saved: when this can't be done now, the
    /// next sort does it.
    func handOverCategories() async {
        do {
            try await ledger.handOverCategories(engine: engine, catalog: catalogValue(), today: today(), preferences: dashboardPreferences)
        } catch {
            Self.storageLog.error("purchases keep their category for now: \(String(describing: error), privacy: .private)")
        }
    }

    // MARK: categories (the picker)

    /// Ticks a default category; payments not sorted yet are sorted again with it.
    func choose(_ id: String, sorting: Bool = true) async throws {
        try await ledger.choose(id)
        if sorting { try await sort() }
        try await refresh()
    }

    /// Adds one's own category (ticked).
    @discardableResult
    func addCustom(named typed: String, side: CategorySide) async throws -> String {
        let name = try await categories().checkedName(typed)
        let id = "custom-" + UUID().uuidString.lowercased()
        try await ledger.choose(id, name: name, side: side.rawValue)
        try await refresh()
        return id
    }

    /// One path for every New category field: make, reuse, offer on this side, or tick a default and sort its waiting payments.
    /// Only quick sort ticks a default with the card's own save instead (`QuickSortCard.createAndSort`).
    func useCategory(named typed: String, side: CategorySide, sorting: Bool = true) async throws -> CategoryUse {
        let list = try await categories()
        guard let id = try list.reusableID(named: typed) else {
            return CategoryUse(id: try await addCustom(named: typed, side: side), outcome: .made, alsoOffered: nil)
        }
        if !list.isListed(id) {
            try await choose(id, sorting: sorting)
            if let home = list.side(of: id), home != side { try await setOtherSide(true, for: id) }
            let updated = try await categories()
            let also = updated.hasOtherSide(id) ? updated.side(of: id).map { $0 == .spend ? CategorySide.income : .spend } : nil
            return CategoryUse(id: id, outcome: .ticked, alsoOffered: also)
        }
        if let home = list.side(of: id), home != side, !list.hasOtherSide(id) {
            try await setOtherSide(true, for: id)
            return CategoryUse(id: id, outcome: .offered, alsoOffered: side)
        }
        return CategoryUse(id: id, outcome: .existing, alsoOffered: nil)
    }

    /// Defaults keep an optional personal name in their existing chosen entry; nil restores the catalog's name.
    func rename(_ id: String, to typed: String?) async throws {
        let list = try await categories()
        guard list.isListed(id) else { throw LedgerError.notFound }
        if let typed {
            try await ledger.rename(id, to: list.checkedName(typed, excluding: id))
        } else {
            guard !ChosenCategory.isCustom(id) else { throw LedgerError.emptyName }
            try await ledger.rename(id, to: nil)
        }
        try await refresh()
    }

    /// Changes one's own home side, keeping the old direction offered while it still holds payments.
    func setSide(_ side: CategorySide, of id: String) async throws {
        try await ledger.setSide(side, of: id)
        try await refresh()
    }

    /// Widens or narrows a chosen category's menu. Transfers already belong to both directions.
    func setOtherSide(_ on: Bool, for id: String) async throws {
        let list = try await categories()
        guard list.isChosen(id), !list.isTransfer(id) else { throw LedgerError.notFound }
        try await ledger.setOtherSide(on, for: id)
        try await refresh()
    }

    func paymentCount(in id: String) async throws -> Int { try await ledger.paymentCount(in: id) }
    func extraPaymentCount(in id: String) async throws -> Int { try await ledger.extraPaymentCount(in: id) }

    /// The picker's numbers, category id → payments (no entry for none): a ticked category, or one's own, the payments in
    /// it now; a default category not ticked, how many of the payments waiting as Not sorted the engine would sort into
    /// it if it were ticked. That is one dry run of the sorting with every default category besides the chosen ones;
    /// nothing is stored. An estimate: ticked alone, a category can get a few more (a learned shop whose own category
    /// stays unticked then falls back to the shop list).
    func categoryCounts() async throws -> [String: Int] {
        let interval = PickerTiming.begin("categoryCounts")
        defer { interval.end() }
        return try await ledger.categoryCounts(engine: engine, catalog: catalogValue(), today: today())
    }

    /// The quick sort's dry run. Something saved while it runs makes it run again, a few times at most.
    func sortingSuggestions() async throws -> (fits: [String: String], linked: Set<String>) {
        let catalog = try await catalogValue()
        for _ in 0..<4 {
            do {
                #if DEBUG
                try await beforeWork?(.suggestions)
                #endif
                return try await ledger.sortingSuggestions(engine: engine, catalog: catalog, today: today())
            } catch BatchChangeError.changed { try checkActive() }
        }
        throw BatchChangeError.changed
    }

    /// Unticks a category (never one that is always there); its payments go to `target` (or Not sorted, then sorted again with the rest of the list).
    @discardableResult
    func unchoose(_ id: String, moveTo target: String?, sorting: Bool = true) async throws -> BatchUndo {
        guard !CategoryCatalog.alwaysThere.contains(id), try await categories().isChosen(id)
        else { throw LedgerError.notFound }
        let token = try await ledger.unchooseWithUndo(id, moveTo: target, sorting: sorting, engine: engine,
                                                       catalog: catalogValue(), today: today())
        try await refresh()
        return BatchUndo(token: token, phone: self)
    }

    // MARK: layouts

    /// The engine's readings of an unknown CSV; none when the engine could not offer any (the column check then).
    private func readings(of file: ImportFile, layouts: [CsvLayout], options: ReaderOptions) async -> [FileReading] {
        do { return try await engine.readings(file.data, layouts: layouts, options: options) }
        catch {
            Self.log.error("no readings for an unknown file: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    /// A confirmed layout as it may be sent to us (`shareableLayout`), or nil when it may not: then the result offers
    /// nothing, and only the engine's reason is logged (never a value from the file). The currency the person chose for
    /// it stays on the phone.
    private func bankFormat(of layout: CsvLayout, read: BankFile) async -> BankFormat? {
        do {
            switch try await engine.shareableLayout(layout.withoutChosenCurrency) {
            case let .shareable(shared):
                return BankFormat(layout: shared, key: BankFormat.key(of: layout), suggestion: read.bank?.name ?? layout.name)
            case let .notShareable(reason):
                Self.log.notice("a confirmed layout is not offered for sending: \(reason, privacy: .public)")
                return nil
            }
        } catch {
            Self.log.error("shareableLayout failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private static let log = Logger(subsystem: "de.ares-empire.aresium", category: "formats")

    /// Saves a layout the person confirmed from a guess (never a known bank's: that would freeze it).
    func saveLayout(_ layout: CsvLayout) async throws {
        try await ledger.saveLayout(layout)
        try await refresh()
    }

    // MARK: export and restore

    func export() async throws -> LedgerExport { try await ledger.export() }

    /// Restores an export's file into the empty store (checked first, all or nothing).
    func restore(_ data: Data) async throws {
        #if DEBUG
        try await beforeWork?(.restore)
        #endif
        let export = try LedgerExport.decode(data)
        let catalog = try await catalogValue()
        try export.validate(catalog: catalog)
        try checkActive()
        defaults.removeObject(forKey: Self.learnedVersionKey)
        defaults.removeObject(forKey: Self.sortingRevisionKey)
        try await ledger.restore(export, catalog: catalog)
        countedTwice.settle()
        restoredPaymentCountAwaitingRefresh = export.payments.count
        restoreRefreshProblem = nil
        // The backup is restored as soon as the ledger saves. Keep follow-up failures separate.
        do { try await sortIfNeeded() }
        catch { restoreRefreshProblem = String(localized: "Restored. Sorting will be retried.") }
        for _ in 0..<2 {
            do {
                #if DEBUG
                try await beforeWork?(.restoreRefresh)
                #endif
                try await refresh()
                return
            } catch {
                // A retry can recover the display. Keep any unrelated sorting warning.
            }
        }
        restoreRefreshProblem = String(localized: "Restored. The display could not refresh.")
    }

    private func catalogValue() async throws -> CategoryCatalog {
        if let catalog { return catalog }
        let catalog = try await engine.catalog()
        self.catalog = catalog
        return catalog
    }
}

/// Stored payments → the engine's input, and a payment → its detail. Pure, so tests pin them.
nonisolated enum PhoneDashboard {
    static func input(payments: [LedgerPayment], list: PhoneCategoryList, today: String, home: HomeCurrency,
                      receipts: [LedgerReceipt] = [], subtractPaybacks: Bool = true,
                      phoneLedger: EnginePhoneLedger? = nil, cardPurchasesPaidFrom: String? = nil) -> DashboardSourceInput {
        let named = Dictionary(list.sortingIDs.compactMap { id in list.name(of: id).map { (id, $0) } },
                               uniquingKeysWith: { first, _ in first })
        let transactions = payments.map { payment in
            SourcePayment(id: payment.id, externalId: payment.externalId, accountId: payment.account,
                          date: payment.bookingDate,
                          amount: payment.amountValue, currency: payment.countedCurrency,
                          balance: payment.balance.flatMap(Double.init), description: payment.text,
                          counterparty: payment.counterparty, city: nil, raw: payment.raw,
                          category: payment.category.flatMap { named[$0] },
                          tags: payment.extraCategories.compactMap { named[$0] },
                          paysBack: home.counts(payment.currency) ? payment.sourcePaybacks : nil,
                          categorySource: payment.categorySource)
        }
        return DashboardSourceInput(transactions: transactions, categories: list.sourceCategories, today: today,
                                    receipts: receipts.map { source($0, named: named, home: home) },
                                    subtractPaybacks: subtractPaybacks ? nil : false, phoneLedger: phoneLedger,
                                    homeCurrency: home.code, cardPurchasesPaidFrom: cardPurchasesPaidFrom)
    }

    /// A receipt or cash entry as the engine counts it: in the home currency (a cash receipt in another one with the
    /// home amount typed for it); any other keeps its own total and currency, and the engine leaves it out (a card
    /// receipt until it is joined). A hand entry never carries a payment (the engine would drop it as joined).
    static func source(_ receipt: LedgerReceipt, named: [String: String], home: HomeCurrency) -> SourceReceipt {
        let amount = receipt.homeAmount(in: home)
        let manual = receipt.kind == .manual
        return SourceReceipt(id: receipt.id, date: receipt.date, total: amount ?? receipt.totalValue,
                             currency: amount == nil ? CountedCurrency.code(receipt.currency) : home.code, method: receipt.method,
                             category: receipt.category.flatMap { named[$0] }, shop: receipt.shop,
                             paymentId: manual ? nil : receipt.paymentID, direction: receipt.direction,
                             kind: receipt.kind,
                             paidFrom: receipt.method == .cash && receipt.direction == .out ? receipt.paidFrom : nil)
    }

    static func addBankDetails(to dashboard: inout Dashboard, payments: [LedgerPayment], accounts: [LedgerAccount]) {
        let names = Dictionary(accounts.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        dashboard.accountNames = names
        let stored = Dictionary(payments.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for index in dashboard.transactions.indices where dashboard.transactions[index].receiptId == nil {
            guard let payment = stored[dashboard.transactions[index].id] else { continue }
            dashboard.transactions[index].purpose = payment.text
            dashboard.transactions[index].accountName = names[payment.account]
        }
    }

    /// Marks the rows the person left unsorted, where they show as Not sorted. The row for a withdrawal's cash that
    /// receipts account for goes with its withdrawal.
    static func markLeftUnsorted(in dashboard: inout Dashboard, payments: [LedgerPayment], receipts: [LedgerReceipt]) {
        var left = Set(payments.lazy.filter { $0.categorySource == .left }.map(\.id))
        left.formUnion(receipts.lazy.filter { $0.categorySource == .left }.map(\.id))
        guard !left.isEmpty else { return }
        for index in dashboard.transactions.indices {
            let row = dashboard.transactions[index]
            guard row.categoryName == CategoryName.uncategorised else { continue }
            let id = row.coveredBy == nil ? row.id : String(row.id.dropLast(":covered".count))
            if left.contains(id) { dashboard.transactions[index].leftUnsorted = true }
        }
    }

    /// What the rows say of `Dashboard.pairs`, and which payments the person lets count all the same.
    static func markPaypal(in dashboard: inout Dashboard, payments: [LedgerPayment]) {
        var marks: [String: PaypalMark] = [:]
        for payment in payments where payment.categorySource == .apart { marks[payment.id] = .apart }
        for pair in dashboard.pairs ?? [] {
            marks[pair.bank] = pair.purchase == nil ? .ownTransfer : .purchaseCounts
            if let withdrawal = pair.withdrawal { marks[withdrawal] = .ownTransfer }
        }
        guard !marks.isEmpty else { return }
        for index in dashboard.transactions.indices {
            if let mark = marks[dashboard.transactions[index].id] { dashboard.transactions[index].paypalMark = mark }
        }
    }

    static func detail(_ payment: LedgerPayment, account: LedgerAccount?, list: PhoneCategoryList) -> TransactionDetail {
        let category = payment.category.flatMap { list.name(of: $0) }
        return TransactionDetail(
            id: payment.id, place: payment.place, amount: payment.amountValue, currency: payment.currency,
            bookingDate: payment.bookingDate, valueDate: payment.valueDate, balance: payment.balance.flatMap(Double.init),
            category: category ?? CategoryName.uncategorised,
            categoryColor: payment.category.map { list.look(of: $0).color } ?? list.catalog.look(CategoryCatalog.notSorted).color,
            tags: payment.extraCategories.compactMap { list.name(of: $0) },
            categorySource: category == nil ? nil : payment.categorySource.rawValue, categorized: category != nil,
            description: payment.text, counterparty: payment.counterparty, account: account?.name, iban: account?.iban,
            source: payment.source,
            externalId: payment.externalId, raw: payment.raw ?? .null)
    }
}
