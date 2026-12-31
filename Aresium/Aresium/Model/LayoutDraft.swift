import Foundation
import Observation

/// set, and what "What is sent?" names for each column.
nonisolated enum ColumnMeaning: String, CaseIterable, Identifiable, Sendable {
    case ignore, date, valueDate, amount, debit, credit, sign, counterparty, text, kind, iban, accountIban, balance,
         currency, reference, status

    var id: String { rawValue }

    /// Text and counterparty may come from several columns; everything else from one.
    var allowsSeveral: Bool { self == .ignore || self == .counterparty || self == .text }

    func title(_ language: AppLanguage = .current) -> String {
        switch self {
        case .ignore: language.string("Not used")
        case .date: language.string("Booking date")
        case .valueDate: language.string("Value date")
        case .amount: language.string("Amount")
        case .debit: language.string("Money out")
        case .credit: language.string("Money in")
        case .sign: language.string("In or out mark")
        case .counterparty: language.string("Name")
        case .text: language.string("Payment text")
        case .kind: language.string("Booking type")
        case .iban: language.string("Their IBAN")
        case .accountIban: language.string("Your IBAN")
        case .balance: language.string("Balance")
        case .currency: language.string("Currency")
        case .reference: language.string("Reference")
        case .status: language.string("Status")
        }
    }
}

/// The layout the person builds from the engine's guess: one meaning per column, the date format and the number format.
/// `layout` is the `CsvLayout` to save, once a date and an amount (or money out and money in) are picked. The column
/// check asks one question per meaning ("Which column is the date?", `choose`); the guess's other meanings stay.
nonisolated struct LayoutDraft: Equatable, Sendable {
    static let dateFormats = ["DD.MM.YYYY", "DD.MM.YY", "YYYY-MM-DD", "DD/MM/YYYY", "MM/DD/YYYY", "DD-MM-YYYY", "YYYYMMDD",
                              "DD MMM YYYY"]
    static let numberFormats = ["de", "en"]
    /// The last day of 2026 as the file writes it, so a month's name is English in every language.
    static func example(of dateFormat: String) -> String {
        dateFormat.replacingOccurrences(of: "YYYY", with: "2026").replacingOccurrences(of: "YY", with: "26")
            .replacingOccurrences(of: "MMM", with: "Dec")
            .replacingOccurrences(of: "MM", with: "12").replacingOccurrences(of: "DD", with: "31")
    }
    static func example(ofNumberFormat format: String) -> String { format == "en" ? "1,234.56" : "1.234,56" }
    /// Rows not booked yet, when a status column is picked (the guesser's own list).
    static let pendingStatus = ["vorgemerkt", "pending", "offen", "reverted", "declined", "failed", "storniert"]

    let guess: LayoutGuess
    private(set) var meanings: [ColumnMeaning]
    /// The guess's own, to tell what the person changed.
    private let guessedMeanings: [ColumnMeaning]
    var dateFormat: String
    var numberFormat: String
    /// Money out and money in come from two columns (the amount question's last choice), not from one amount column.
    private(set) var amountInTwoColumns: Bool

    init(guess: LayoutGuess) {
        self.guess = guess
        let width = max(guess.header.count, (guess.columns.map(\.index).max() ?? -1) + 1)
        var meanings = Array(repeating: ColumnMeaning.ignore, count: width)
        if let columns = guess.layout?.columns {
            func put(_ meaning: ColumnMeaning, _ index: Int?) {
                if let index, meanings.indices.contains(index) { meanings[index] = meaning }
            }
            put(.date, columns.date)
            put(.valueDate, columns.valueDate)
            put(.amount, columns.amount)
            put(.debit, columns.debit)
            put(.credit, columns.credit)
            put(.sign, columns.sign)
            columns.counterparty?.forEach { put(.counterparty, $0) }
            columns.text?.forEach { put(.text, $0) }
            put(.kind, columns.kind)
            put(.iban, columns.iban)
            put(.accountIban, columns.accountIban)
            put(.balance, columns.balance)
            put(.currency, columns.currency)
            put(.reference, columns.reference)
            put(.status, columns.status)
        }
        self.meanings = meanings
        guessedMeanings = meanings
        amountInTwoColumns = !meanings.contains(.amount) && (meanings.contains(.debit) || meanings.contains(.credit))
        dateFormat = guess.layout?.dateFormat
            ?? guess.columns.first { $0.kind == "date" }?.dateFormat ?? Self.dateFormats[0]
        numberFormat = Self.numberFormat(of: guess)
    }

    private static func numberFormat(of guess: LayoutGuess) -> String { guess.layout?.numberFormat ?? guess.numberFormat ?? "de" }

    func meaning(of column: Int) -> ColumnMeaning { meanings.indices.contains(column) ? meanings[column] : .ignore }

    /// The columns that hold a meaning, left to right.
    func columns(of meaning: ColumnMeaning) -> [Int] { meanings.indices.filter { meanings[$0] == meaning } }

    /// A question's answer: this one column holds the meaning (nil: none does). The meaning leaves every other column,
    /// so a payment text read from two columns becomes one. Picking one amount column ends "two columns".
    mutating func choose(_ meaning: ColumnMeaning, column: Int?) {
        guard meaning != .ignore else { return }
        for index in meanings.indices where meanings[index] == meaning { meanings[index] = .ignore }
        if meaning == .amount { amountInTwoColumns = false }
        if let column { set(meaning, for: column) }
    }

    /// The amount question's "two columns": money out and money in, each asked for; the amount column picked so far
    /// becomes the money out column.
    mutating func useTwoAmountColumns() {
        amountInTwoColumns = true
        if let amount = meanings.firstIndex(of: .amount) { set(.debit, for: amount) }
    }

    /// Gives a column a meaning. A meaning of one column moves there from the column that had it; one amount column
    /// and money out/in exclude each other. The in or out mark stays for when one amount column comes back; `layout` uses it
    /// only then. Picking the date column takes its date format.
    mutating func set(_ meaning: ColumnMeaning, for column: Int) {
        guard meanings.indices.contains(column) else { return }
        func clear(_ meaning: ColumnMeaning) {
            for index in meanings.indices where meanings[index] == meaning { meanings[index] = .ignore }
        }
        if !meaning.allowsSeveral { clear(meaning) }
        if meaning == .amount { clear(.debit); clear(.credit); amountInTwoColumns = false }
        if meaning == .debit || meaning == .credit { clear(.amount); amountInTwoColumns = true }
        meanings[column] = meaning
        if meaning == .date, let format = guess.columns.first(where: { $0.index == column })?.dateFormat {
            dateFormat = format
        }
    }

    /// The payments' currency column: the picked one, or the one the engine found for their amount; nil for none.
    var currencyColumn: Int? {
        columns(of: .currency).first ?? layout?.paymentsCurrencyColumn
    }

    /// What the layout still needs: a date, and an amount (one column, or money out and money in).
    var missing: [ColumnMeaning] {
        var missing: [ColumnMeaning] = []
        if !meanings.contains(.date) { missing.append(.date) }
        if !meanings.contains(.amount) && !(meanings.contains(.debit) && meanings.contains(.credit)) {
            missing.append(.amount)
        }
        return missing
    }

    /// The layout to save and read with, or nil while something is missing: the guess's with what the person changed.
    /// What the check doesn't ask about (fees, payer and payee, status words, a balance's currency) and what wasn't
    /// touched stays exactly as the engine gave it.
    var layout: CsvLayout? {
        guard missing.isEmpty, let date = meanings.firstIndex(of: .date) else { return nil }
        let guessed = guess.layout?.columns
        // Columns that got another meaning by hand no longer have the one the guess gave them.
        let taken = Set(meanings.indices.filter { meanings[$0] != guessedMeanings[$0] && meanings[$0] != .ignore })
        func isTouched(_ meaning: ColumnMeaning) -> Bool {
            self.columns(of: meaning) != guessedMeanings.indices.filter { guessedMeanings[$0] == meaning }
        }
        func free(_ column: Int?) -> Int? { column.flatMap { taken.contains($0) ? nil : $0 } }
        func free(_ columns: [Int]?) -> [Int]? {
            let left = (columns ?? []).filter { !taken.contains($0) }
            return left.isEmpty ? nil : left
        }
        func one(_ meaning: ColumnMeaning, _ guessed: Int?) -> Int? {
            isTouched(meaning) ? self.columns(of: meaning).first : free(guessed)
        }
        func all(_ meaning: ColumnMeaning, _ guessed: [Int]?) -> [Int]? {
            guard isTouched(meaning) else { return free(guessed) }
            let picked = self.columns(of: meaning)
            return picked.isEmpty ? nil : picked
        }
        let amount = meanings.firstIndex(of: .amount)
        // A picked name is the other party both ways; payer and payee would win over it.
        let isNamePicked = isTouched(.counterparty)
        let columns = CsvLayout.Columns(
            date: date, valueDate: one(.valueDate, guessed?.valueDate), amount: amount,
            debit: amount == nil ? one(.debit, guessed?.debit) : nil,
            credit: amount == nil ? one(.credit, guessed?.credit) : nil,
            sign: amount == nil ? nil : one(.sign, guessed?.sign),
            counterparty: all(.counterparty, guessed?.counterparty),
            payer: isNamePicked ? nil : free(guessed?.payer), payee: isNamePicked ? nil : free(guessed?.payee),
            text: all(.text, guessed?.text), kind: one(.kind, guessed?.kind), iban: one(.iban, guessed?.iban),
            accountIban: one(.accountIban, guessed?.accountIban), balance: one(.balance, guessed?.balance),
            currency: one(.currency, guessed?.currency), reference: one(.reference, guessed?.reference),
            status: one(.status, guessed?.status), fees: free(guessed?.fees), addAmounts: free(guessed?.addAmounts))
        var layout = guess.layout ?? CsvLayout(separator: guess.separator, header: guess.header, dateFormat: dateFormat,
                                               numberFormat: numberFormat, columns: columns)
        layout.separator = guess.separator
        layout.header = guess.header
        layout.columnCount = guess.headerRow < 0 ? meanings.count : nil
        layout.dateFormat = dateFormat
        // Money out and money in say the direction themselves.
        if amount == nil { layout.invertSign = nil }
        if numberFormat != LayoutDraft.numberFormat(of: guess) {
            // Said by hand, whatever the payments show, so the file isn't asked about it again.
            layout.numberFormat = numberFormat
            layout.commaGrouping = "currency"
            // The payments keep the ids of the guess's format.
            if let guessed = guess.layout { layout.idNumberFormat = guessed.idNumberFormat ?? guessed.numberFormat }
        }
        layout.columns = columns
        // The labels are those in the bank's own text column.
        if isTouched(.text) { layout.labelledText = nil }
        if isTouched(.currency) {
            layout.currencyColumnConfirmed = columns.currency == nil ? nil : true
            // It is the payments' currency; the ones of balances and fees stay.
            let amounts = Set([columns.amount, columns.debit, columns.credit].compactMap(\.self).map(String.init))
            layout.currencyByAmount = layout.currencyByAmount?.filter { !amounts.contains($0.key) }
            if layout.currencyByAmount?.isEmpty == true { layout.currencyByAmount = nil }
        }
        if isTouched(.status) {
            layout.skipStatus = columns.status == nil ? nil : (guess.layout?.skipStatus ?? Self.pendingStatus)
            if columns.status == nil { layout.keepStatus = nil }
        }
        return layout
    }
}

extension LayoutGuess {
    /// The columns of a table that was read without asking about them, for a person who wants to change them. Nil for a
    /// statement, for several tables in one file, and for a table that is read without a layout.
    nonisolated init?(asRead file: BankFile) {
        guard file.format == "csv", var layout = file.layout, let tables = file.tables, tables.count == 1 else { return nil }
        // Columns a person picks are theirs, no longer the ones the engine knows for the bank.
        layout.profile = nil
        // An original row's cells stand under the table's own headings, made unique.
        var seen: [String: Int] = [:]
        let own = tables[0].header.isEmpty ? Array(repeating: "", count: tables[0].columns ?? layout.columnCount ?? 0) : tables[0].header
        let headings = own.enumerated().map { index, heading in
            let trimmed = heading.trimmingCharacters(in: .whitespacesAndNewlines)
            let base = trimmed.isEmpty ? "Column \(index + 1)" : trimmed
            seen[base, default: 0] += 1
            return seen[base] == 1 ? base : "\(base) (\(seen[base]!))"
        }
        let rows = file.transactions.compactMap { row -> [String: JSONValue]? in
            if case let .object(cells)? = row.raw { cells } else { nil }
        }
        let used = layout.columns
        let columns = headings.enumerated().map { index, heading in
            let samples = rows.lazy.compactMap { row -> String? in
                if case let .string(text)? = row[heading], !text.isEmpty { text } else { nil }
            }.prefix(3)
            let kind = index == used.date || index == used.valueDate ? "date"
                : [used.amount, used.debit, used.credit, used.balance].contains(index) ? "amount" : index == used.currency ? "currency" : "text"
            return ColumnInfo(index: index, header: layout.header.isEmpty ? "" : tables[0].header[index], kind: kind, samples: Array(samples),
                              dateFormat: index == used.date ? layout.dateFormat : nil)
        }
        self.init(layout: layout, confidence: 1, unsure: [], missing: [], separator: layout.separator, header: layout.header,
                  headerRow: layout.header.isEmpty ? -1 : 0, columns: columns, preview: Array(file.transactions.prefix(FileQuestion.shownPayments)),
                  currencyCheck: file.currencyCheck)
    }
}

/// One column as the column check's menus offer it: its name (the file's header, or "Column 3") and its first value, so
/// the person can tell the columns apart without knowing the file.
nonisolated struct ColumnChoice: Equatable, Identifiable, Sendable {
    let index: Int
    let name: String
    let samples: String

    var id: Int { index }

    init(_ column: ColumnInfo, language: AppLanguage = .current) {
        index = column.index
        let header = column.header.trimmingCharacters(in: .whitespaces)
        name = header.isEmpty ? language.string("Column \(column.index + 1)") : header
        samples = column.samples.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.prefix(3)
            .joined(separator: " · ")
    }

    var label: String {
        guard let first = samples.split(separator: " · ").first else { return name }
        return "\(name) · \(first)"
    }
}

/// The column check, the last resort when no reading of an unknown CSV looks right: plain questions ("Which column is
/// the date?") over the draft, how dates and amounts are written, the first payments read that way (by the engine),
/// and Import (the layout is saved and the file read again) or Cancel (the file is not imported).
@MainActor @Observable
final class ColumnCheckModel {
    let file: ImportFile
    /// Other columns can turn the payments: nothing is said about them until the file is read again.
    private(set) var draft: LayoutDraft { didSet { question?.mostlyIncoming = nil } }
    private(set) var answers: FileCheckAnswers
    private(set) var preview: [BankTxn]
    private(set) var previewProblem: String?
    /// What the file says about its currencies, read with the draft, and what saving it would do; nil while it can't be read
    /// with it.
    private(set) var question: FileQuestion?
    /// The file is being read again: Import waits for the newest answer.
    private(set) var isReading = false
    /// "Which column is the currency?" is asked: several columns could be it, or one the engine isn't sure of.
    private(set) var asksCurrencyColumn: Bool
    private let guess: LayoutGuess
    /// The draft with what the engine noted about it, so the file reads through with it; nil: the draft itself.
    private var readable: CsvLayout?
    private var isRefused = false
    private var isAnswered = false
    private let reader: FileCheckReader
    @ObservationIgnored private var newest: Task<Void, Never>?
    static let previewRows = FileCheckModel.shownPayments

    /// `guess`: the engine's for `asked`, or the one that came once another currency made its file unclear.
    init(reader: FileCheckReader, guess: LayoutGuess, answers: FileCheckAnswers = FileCheckAnswers()) {
        self.reader = reader
        file = reader.attempt.file
        self.guess = guess
        self.answers = answers
        draft = LayoutDraft(guess: guess)
        preview = Array(guess.preview.prefix(Self.previewRows))
        let basis = reader.attempt.basis ?? ReadBasis()
        question = guess.currencyCheck.map { FileQuestion(table: $0, preview: guess.preview, basis: basis) }
        asksCurrencyColumn = guess.unsure.contains(Self.currencyRole) || Self.mayHoldTheCurrency(guess.columns, guess.layout)
        read()
    }

    convenience init(request: LayoutRequest, phone: PhoneBackend, imports: ImportStore) {
        self.init(reader: FileCheckReader(asked: .layout(request), attempt: request.attempt ?? ImportAttempt(file: request.file),
                                          phone: phone, imports: imports), guess: request.guess)
    }

    /// The engine's word for the currency, among what it is unsure of and as a column's kind.
    private static let currencyRole = "currency"

    /// The file read with this layout has no currency column, but one that could be it: only currency codes, under a heading
    /// the engine doesn't know.
    private static func mayHoldTheCurrency(_ columns: [ColumnInfo], _ layout: CsvLayout?) -> Bool {
        guard let layout, layout.columns.currency == nil else { return false }
        let bound = Set((layout.currencyByAmount ?? [:]).values)
        return columns.contains { column in
            guard !bound.contains(column.index), !namesAnotherCurrency(column.header) else { return false }
            return column.kind == currencyRole || (!column.samples.isEmpty && column.samples.allSatisfy {
                ReadableCurrency.codes.contains($0.trimmingCharacters(in: .whitespaces).uppercased())
            })
        }
    }

    /// Headings of a column that never holds the payment's currency. The engine takes no such column, even picked by
    /// hand, so asking about one would change nothing.
    private static func namesAnotherCurrency(_ header: String) -> Bool {
        // The engine passes over a code after it: "Balance currency (EUR)".
        let heading = header.replacing(/\s*[(\[]\s*[A-Za-z]{3}\s*[)\]]\s*$/, with: "").lowercased().filter(\.isLetter)
        if ["originalcurrency", "accountcurrency", "channel"].contains(heading) { return true }
        return ["currency", "currencycode", "ccy", "währung", "waehrung"].contains { unit in
            heading.hasSuffix(unit) && ["balance", "runningbalance", "saldo", "kontostand", "saldonachbuchung", "fee", "gebühr",
                                        "gebuehr", "tax", "addamount"].contains(String(heading.dropLast(unit.count)))
        }
    }

    var columns: [ColumnInfo] { guess.columns }
    var choices: [ColumnChoice] { columns.map { ColumnChoice($0) } }
    /// The columns to pick from for a meaning: not those of a currency the engine never takes for the payments.
    func choices(for meaning: ColumnMeaning) -> [ColumnChoice] {
        meaning == .currency ? columns.filter { !Self.namesAnotherCurrency($0.header) }.map { ColumnChoice($0) } : choices
    }
    /// Every question that needs an answer has one.
    var canConfirm: Bool { draft.layout != nil && !isAnswered }
    /// Why the file doesn't fit what its account has, read with the answers.
    var stop: ImportStop? { question?.stop }

    /// Import can be tapped: the payments shown are read with the answers.
    var canImport: Bool { canConfirm && !isReading && !isRefused && question?.content != nil }

    /// The columns are right as far as the payments show, and a question about stored payments comes next.
    var canContinue: Bool { canConfirm && !isReading && !isRefused && asksNext }
    private var asksNext: Bool { question?.overlap != nil || question?.content == nil && stop?.allowsImport == true }

    /// The layout the payments shown were read with.
    var confirmedLayout: CsvLayout? { canImport || canContinue ? readable ?? draft.layout : nil }

    /// The currency line and what goes with it.
    var currency: CurrencyLines { draft.layout == nil ? CurrencyLines(nil, FileCheckAnswers()) : CurrencyLines(question, answers) }

    /// "None" is an answer about the currency only where the engine found none: it would take its own again.
    var allowsNoCurrency: Bool { LayoutDraft(guess: guess).currencyColumn == nil }

    /// The column chosen for a meaning (the first, if the guess read it from several).
    func chosen(_ meaning: ColumnMeaning) -> ColumnChoice? {
        guard let index = meaning == .currency ? currencyColumn : draft.columns(of: meaning).first else { return nil }
        return choices.first { $0.index == index }
    }

    /// The column the payments shown were read with; until they are there, the chosen one.
    private var currencyColumn: Int? {
        guard !isReading, let used = readable ?? question?.layout else { return draft.currencyColumn }
        return used.paymentsCurrencyColumn
    }

    func choose(_ meaning: ColumnMeaning, column: Int?) {
        draft.choose(meaning, column: column)
        read()
    }

    func useTwoAmountColumns() {
        draft.useTwoAmountColumns()
        read()
    }

    func setDateFormat(_ format: String) {
        draft.dateFormat = format
        read()
    }

    func setNumberFormat(_ format: String) {
        draft.numberFormat = format
        read()
    }

    /// Another currency for the open payments. The line and the payments change together, once the file is read with it.
    func changeRows(to code: String) {
        guard code != currency.rows else { return }
        answers.rows = code
        read()
    }

    /// Another currency for the new store to add up in.
    func changeHome(to home: HomeCurrency) {
        guard home != currency.home else { return }
        answers.home = home
        read()
    }

    /// The line about the account, and what goes with it.
    var account: AccountLine? { question?.overlap == nil ? AccountLine(question) : nil }

    /// Another account for the payments.
    func changeAccount(to pick: AccountPick) {
        guard pick != question?.account?.chosen else { return }
        answers.account = pick
        read()
    }

    /// The answers the window's other steps gave meanwhile.
    func take(_ answers: FileCheckAnswers) {
        guard answers != self.answers else { return }
        self.answers = answers
        read()
    }

    /// Reads the file again with the draft (the newest change wins).
    private func read() {
        newest?.cancel()
        readable = nil
        isRefused = false
        guard let layout = draft.layout else {
            isReading = false
            show(nil, [])
            return
        }
        isReading = true
        newest = Task {
            var answer = await reader.answer(answers.picks(layout: layout))
            if case let .layout(guess, _)? = answer, !Task.isCancelled {
                // Still unclear: the engine notes what makes the file read through so, and it is read once more with that.
                if guess.unsure.contains(Self.currencyRole) { asksCurrencyColumn = true }
                if let noted = guess.layout, noted.readsLike(layout) {
                    readable = noted
                    answer = await reader.answer(answers.picks(layout: noted))
                }
            }
            guard !Task.isCancelled, let answer else { return }
            isReading = false
            switch answer {
            case let .question(question):
                // Without a first layout this is the first time the columns can be judged.
                if Self.mayHoldTheCurrency(guess.columns, question.layout ?? layout) { asksCurrencyColumn = true }
                show(question, question.preview, problem: question.refusal.map { ImportWording.refused($0) })
            case .layout, .dates:
                isRefused = true
                show(nil, [])
            case let .refused(words):
                isRefused = true
                show(nil, [], problem: words)
            }
        }
    }

    private func show(_ question: FileQuestion?, _ payments: [BankTxn], problem: String? = nil) {
        self.question = question
        preview = Array(payments.prefix(Self.previewRows))
        previewProblem = problem ?? (payments.isEmpty && draft.layout != nil ? FileCheckModel.nothingRead : nil)
    }

    /// Waits until the newest answer is there (tests).
    func settled() async { await newest?.value }

    /// The file is read again with the layout, which is saved with its payments. Returns whether the sheet can close.
    func confirm() async -> Bool {
        guard canImport, let layout = confirmedLayout else { return false }
        isAnswered = true
        reader.imports.confirmed(reader.asked, choice: answers.yes(to: question, layout: layout))
        return true
    }

    func cancel() {
        newest?.cancel()
        reader.imports.skipped(reader.asked)
    }
}

private extension CsvLayout {
    /// The payments' currency column: the one for all of them, or for their amount; nil for none.
    nonisolated var paymentsCurrencyColumn: Int? {
        columns.currency ?? [columns.amount, columns.debit, columns.credit].compactMap(\.self)
            .compactMap { currencyByAmount?[String($0)] }.first
    }

    /// It reads the same payments, whatever it says about their currency and the groups in their amounts.
    nonisolated func readsLike(_ other: CsvLayout) -> Bool {
        dateFormat == other.dateFormat && numberFormat == other.numberFormat && columns.date == other.columns.date
            && columns.amount == other.columns.amount && columns.debit == other.columns.debit
            && columns.credit == other.columns.credit
    }
}

/// One payment of the file check's first payments as its row shows it: the day of the month for the tile, the whole date in
/// the app's language (so the person sees the date column read right), who and what, and the amount with its sign.
nonisolated struct PreviewPayment: Equatable, Sendable {
    /// The day of the month, nil when the booking date is not `YYYY-MM-DD`.
    let day: Int?
    let date: String
    let title: String
    /// The payment text when the title is the counterparty.
    var detail: String?
    let amount: Double
    let currency: String

    /// `written`: the date as the file has it, shown before what was read.
    init(_ payment: BankTxn, written: String? = nil, language: AppLanguage = .current) {
        let parsed = Self.parse(payment.day)
        day = parsed.map { Self.calendar.component(.day, from: $0) }
        let read = parsed.map {
            DayWording.unbroken($0.formatted(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale,
                                                              calendar: Self.calendar, timeZone: Self.calendar.timeZone)
                .day().month(.abbreviated).year()))
        } ?? payment.day
        date = written.map { "\($0) → \(read)" } ?? read
        let text = payment.description.trimmingCharacters(in: .whitespaces)
        title = payment.name
        detail = text.isEmpty || text == title ? nil : text
        amount = Double(payment.amount) ?? 0
        currency = payment.currency
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private static func parse(_ day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

extension BankTxn {
    /// Who it is with, or its text where nobody is named.
    nonisolated var name: String { Self.name(counterparty, description) }

    nonisolated static func name(_ counterparty: String?, _ text: String) -> String {
        let counterparty = counterparty?.trimmingCharacters(in: .whitespaces) ?? ""
        return counterparty.isEmpty ? text.trimmingCharacters(in: .whitespaces) : counterparty
    }

    /// Its date as PayPal's file writes it.
    nonisolated var writtenDate: String? {
        guard case let .object(fields)? = raw, case let .string(date)? = fields["Date"] ?? fields["Datum"] else { return nil }
        return date
    }
}

extension PreviewPayment {
    /// A stored payment, drawn as the file check window draws a file's payments (the receipt's question, its page).
    init(_ payment: LedgerPayment, language: AppLanguage = .current) {
        self.init(BankTxn(externalId: payment.externalId, bookingDate: payment.bookingDate, amount: payment.amount,
                          currency: payment.currency, description: payment.text, counterparty: payment.counterparty),
                  language: language)
    }
}
