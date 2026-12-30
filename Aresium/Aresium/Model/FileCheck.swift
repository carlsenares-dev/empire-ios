import Foundation
import Observation

/// What the window's steps share: the person's answers so far.
nonisolated struct FileCheckAnswers: Equatable, Sendable {
    /// The currency chosen for the open payments; nil: the proposed one.
    var rows: String?
    /// "Add up in"; nil: the preset.
    var home: HomeCurrency?
    /// The account; nil: the proposed one, where there is one.
    var account: AccountPick?
    /// What was said about payments that an account has already. A file that asks again asks about them again.
    var said = ImportAnswers()

    init(rows: String? = nil, home: HomeCurrency? = nil, account: AccountPick? = nil) {
        self.rows = rows
        self.home = home
        self.account = account
    }

    /// What the person picked before the file was read again stays picked.
    init(_ choice: ImportChoice) { self.init(rows: choice.rows, home: choice.home, account: choice.goesTo) }

    /// The answers as they are asked about: what nobody picked stays open.
    func picks(dates: DateOrder? = nil, layout: CsvLayout? = nil) -> ImportChoice {
        ImportChoice(rows: rows, home: home, dates: dates, layout: layout, goesTo: account, answers: said)
    }

    /// Yes to a file read like this: the currency the window shows for the open payments, what it shows to add up in, where
    /// it asks for either, and all that saving it would do. An account that was only proposed is part of that, and no pick.
    func yes(to question: FileQuestion?, dates: DateOrder? = nil, layout: CsvLayout?) -> ImportChoice {
        ImportChoice(rows: question?.openCode, home: question.flatMap(chosenHome), dates: dates, layout: layout,
                     goesTo: account, answers: said, yes: question?.content)
    }

    /// What the window shows to add up in; nil where the file leaves no choice.
    func chosenHome(_ question: FileQuestion) -> HomeCurrency? {
        guard case .ask? = question.home else { return nil }
        return question.home?.chosen(home)
    }
}

/// Asks what a file would do with a window's answers.
@MainActor
struct FileCheckReader {
    let asked: ImportQuestion
    let attempt: ImportAttempt
    let phone: PhoneBackend
    let imports: ImportStore

    /// Nil when the window's time is over: the store no longer has what the file was read with, so it is read again and asks
    /// afresh, with what the person picked.
    func answer(_ picks: ImportChoice) async -> ReadAnswer? {
        do {
            return try await phone.answer(for: attempt, with: picks)
        } catch let error as LedgerError where error.isOutdated {
            if !Task.isCancelled { imports.readAgain(asked, keeping: picks) }
            return nil
        } catch {
            return .refused(error.localizedDescription)
        }
    }
}

/// The window for a file that asks something: an unknown CSV's readings and column check, or, for a file that can be read,
/// its first payments and the lines about what is open.
@MainActor @Observable
final class FileCheckModel {
    enum Step: Equatable {
        /// One of the engine's readings (its place in `readings`).
        case reading(Int)
        /// PayPal's file with its dates read one way (its place in `dateReadings`).
        case dates(Int)
        /// The column check: no reading fitted, there was none, or another currency made the file unclear.
        case columns
        /// A table nobody knew, read as the person confirmed: what is left are the questions about stored payments.
        case agreed(CsvLayout)
        /// The file reads by itself, or by the answers given before.
        case confirm
    }

    /// How many of a file's first payments the window shows.
    nonisolated static let shownPayments = 3

    let asked: ImportQuestion
    let file: ImportFile
    let readings: [FileReading]
    let dateReadings: [DateReading]
    private(set) var step: Step
    private(set) var answers: FileCheckAnswers
    /// What the file says about its currencies as it is read now, and what saving it would do; nil when it can't be read
    /// this way.
    private(set) var question: FileQuestion?
    /// The first payments as the window shows them.
    private(set) var payments: [BankTxn] = []
    /// Why the file can't be imported as it is shown.
    private(set) var problem: String?
    /// The file is being read another way, which isn't shown yet.
    private(set) var isReading = false
    /// The column check, made when it is first shown.
    private(set) var columns: ColumnCheckModel?

    private let attempt: ImportAttempt
    private let reader: FileCheckReader
    private var basis: ReadBasis { attempt.basis ?? ReadBasis() }
    /// Where Back leads from a column check that another currency opened: what was shown before it.
    private var origin: (step: Step, answers: FileCheckAnswers)?
    /// The step in which the person confirmed how the file is read.
    private var agreedIn: Step?
    private var isAnswered = false
    @ObservationIgnored private let phone: PhoneBackend
    @ObservationIgnored private let imports: ImportStore
    @ObservationIgnored private var newest: Task<Void, Never>?

    init(asked: ImportQuestion, phone: PhoneBackend, imports: ImportStore) {
        self.asked = asked
        self.phone = phone
        self.imports = imports
        let attempt = switch asked {
        case let .layout(request): request.attempt ?? ImportAttempt(file: request.file)
        case let .dates(request): request.attempt
        case let .confirm(request): request.attempt
        }
        self.attempt = attempt
        file = attempt.file
        answers = FileCheckAnswers(attempt.choice)
        reader = FileCheckReader(asked: asked, attempt: attempt, phone: phone, imports: imports)
        switch asked {
        case let .layout(request):
            readings = request.readings
            dateReadings = []
            step = .reading(0)
            if readings.isEmpty { showColumns(request.guess) } else { move(to: .reading(0), answers) }
        case let .dates(request):
            readings = []
            dateReadings = request.readings
            step = .dates(0)
            move(to: .dates(0), answers)
        case let .confirm(request):
            (readings, dateReadings) = ([], [])
            step = .confirm
            show(request.question)
        }
    }

    convenience init(request: LayoutRequest, phone: PhoneBackend, imports: ImportStore) {
        self.init(asked: .layout(request), phone: phone, imports: imports)
    }

    /// The reading shown now, nil in the column check.
    var reading: FileReading? {
        guard case let .reading(index) = step, readings.indices.contains(index) else { return nil }
        return readings[index]
    }

    /// The way the dates are read now; nil for any other file.
    var dateReading: DateReading? {
        guard case let .dates(index) = step, dateReadings.indices.contains(index) else { return nil }
        return dateReadings[index]
    }

    /// The shown reading's place, counted from 1 ("Suggestion 2 of 3"), nil in the column check.
    var number: Int? {
        switch step {
        case let .reading(index), let .dates(index): index + 1
        case .columns, .agreed, .confirm: nil
        }
    }

    /// How many ways to read the file there are.
    var count: Int { max(readings.count, dateReadings.count) }

    /// What this reading changes, in one short line; none for the first one shown, and none for a change without a
    /// plain sentence.
    var change: String? {
        guard case let .reading(index) = step, index > 0, let reading else { return nil }
        return FileCheckWording.change(reading.reason)
    }

    /// Why a file the person said Yes to asks again; nil for any other.
    var whatChanged: String? { attempt.change.map { ImportWording.changed($0) } }

    /// The window is on screen. When the store adds up in something else by now than the file was read with, the file is
    /// read again and asks afresh, or not at all, so no answer is wasted. Returns whether the window can stay.
    func appeared() async -> Bool {
        guard let basis = attempt.basis, !isAnswered else { return true }
        do { if try await phone.ledger.homeCurrency() == basis.home { return true } } catch { return true }
        guard !isAnswered else { return true }
        isAnswered = true
        newest?.cancel()
        imports.readAgain(asked, keeping: answers.picks())
        return false
    }

    /// Whether what the window shows can be imported: all of it is there, and nothing speaks against it.
    var canConfirm: Bool { step != .columns && !isReading && problem == nil && question?.content != nil && !isAnswered }

    /// Why the file doesn't fit what its account has; nil: it does, or that isn't known yet.
    var stop: ImportStop? { question?.stop }

    /// Another account has payments of the file: nil also while a reading waits for its Yes, which comes first.
    var overlap: ImportOverlap? { question.flatMap { isUnconfirmed ? nil : $0.overlap } }

    /// What is asked now, and about which other account: another question begins at the top of the window.
    struct Asks: Equatable {
        let step: Step
        let otherAccount: String?
    }
    var asks: Asks { Asks(step: step, otherAccount: overlap?.account) }

    /// One of the engine's readings is shown, which nobody has confirmed yet.
    private var isUnconfirmed: Bool { if case .reading = step { true } else { false } }

    /// The reading would count more payments as money in than as money out.
    var mostlyIncoming: MostlyIncoming? { isUnconfirmed ? question?.mostlyIncoming : nil }

    /// The reading looks right, and a question about stored payments comes next.
    var canContinue: Bool { isUnconfirmed && !isReading && problem == nil && question?.overlap != nil && !isAnswered }

    /// The payments look right as they are read: on to what is asked about them.
    func goOn() {
        guard canContinue, let layout = reading?.layout else { return }
        (agreedIn, step) = (step, .agreed(layout))
    }

    /// The same from the column check.
    func goOn(from columns: ColumnCheckModel) {
        guard step == .columns, let layout = columns.confirmedLayout, let question = columns.question else { return }
        newest?.cancel()
        (agreedIn, step, answers) = (.columns, .agreed(layout), columns.answers)
        show(question)
        // "These are different payments" was the way here: said there, not asked twice.
        if question.overlap == nil { newest = Task { _ = await importAnyway() } }
    }

    /// What the person says about payments another account has. Where nothing else is open that they haven't seen, the file is
    /// stored. Returns whether the window can close.
    func say(_ answer: ImportAnswers.Overlap.Answer) async -> Bool {
        guard let overlap, !isReading, !isAnswered else { return false }
        var next = answers
        next.said.overlaps.append(.init(account: overlap.account, payments: overlap.payments, answer: answer))
        move(to: step, next, keepsShowing: false)
        await newest?.value
        // The line about the account is new, unless the answer itself said where the file goes. So is that a known payment keeps
        // its day and amount: nothing said before the answer what the file does to those.
        guard canConfirm, stop == nil, account == nil || answer == .sameAccount, question?.content?.changedAmount == 0 else { return false }
        return await yes()
    }

    /// The columns of a file that doesn't fit can be changed.
    var canChangeColumns: Bool { step != .columns && !isReading && question?.columns != nil && !isAnswered }

    /// The column check for a file that doesn't fit, with the columns it was read with. Back leads here again.
    func changeColumns() {
        guard canChangeColumns, let guess = question?.columns else { return }
        newest?.cancel()
        origin = (step, answers)
        columns = nil
        showColumns(guess)
    }

    /// The currency line and what goes with it.
    var currency: CurrencyLines { CurrencyLines(question, answers) }

    /// Yes, or Import on the short sheet: the file is read again as it is shown, and stored if that still does what is shown.
    /// A reading's layout is saved with its payments. Returns whether the window can close.
    func yes() async -> Bool {
        guard canConfirm else { return false }
        isAnswered = true
        imports.confirmed(asked, choice: answers.yes(to: question, dates: dateReading?.order, layout: layout))
        return true
    }

    /// Import all the same, though the file doesn't fit: the rows that look like stored ones are other payments. With another
    /// question behind that one, the file isn't stored yet. Returns whether the window can close.
    func importAnyway() async -> Bool {
        guard question?.content == nil else { return await yes() }
        guard let stop, stop.allowsImport, !isReading, !isAnswered else { return false }
        var next = answers
        next.said.differentPayments = stop.readDifferently
        move(to: step, next, keepsShowing: false)
        await newest?.value
        return false
    }

    /// The layout the file is read with as the window shows it; nil: it is known.
    private var layout: CsvLayout? { if case let .agreed(layout) = step { layout } else { reading?.layout } }

    /// No leads somewhere: behind the second way to read PayPal's dates there is nothing.
    var canSayNo: Bool {
        switch step {
        case .reading: true
        case let .dates(index): dateReadings.indices.contains(index + 1)
        case .columns, .agreed, .confirm: false
        }
    }

    /// No leads to another way to read the file, not to the column check.
    var hasNextSuggestion: Bool {
        if case let .reading(index) = step { readings.indices.contains(index + 1) } else { canSayNo }
    }

    /// No: the next reading, or after the last one the column check.
    func no() {
        guard canSayNo, !isReading else { return }
        switch step {
        case let .reading(index):
            if readings.indices.contains(index + 1) { move(to: .reading(index + 1), answers) } else { showColumns() }
        case let .dates(index): move(to: .dates(index + 1), answers)
        case .columns, .agreed, .confirm: break
        }
    }

    /// Another currency for the open payments: the file is read again with it, the same way. What the window shows stays
    /// until the answer is there, so no payment ever stands under another currency's line.
    func changeRows(to code: String) {
        guard step != .columns, code != currency.rows else { return }
        var next = answers
        next.rows = code
        move(to: step, next)
    }

    /// Another currency for the new store to add up in: the payments stay as they are shown, what importing them does can be
    /// something else.
    func changeHome(to home: HomeCurrency) {
        guard step != .columns, !isReading, home != currency.home else { return }
        var next = answers
        next.home = home
        move(to: step, next)
    }

    /// Another account for the payments: what importing them does can be something else.
    func changeAccount(to pick: AccountPick) {
        guard step != .columns, !isReading, pick != question?.account?.chosen else { return }
        var next = answers
        next.account = pick
        next.said.overlaps.removeAll { $0.answer == .sameAccount }
        // A question about stored payments can be another one then.
        move(to: step, next, keepsShowing: overlap == nil)
    }

    /// There is a step to go back to: a reading after the first, or what came before the column check (nothing when it
    /// came at once because there were no readings).
    var canGoBack: Bool {
        switch step {
        case .reading(let index), .dates(let index): index > 0
        case .columns: origin != nil || !readings.isEmpty
        case .agreed: agreedIn != .columns || columns != nil
        case .confirm: false
        }
    }

    /// Back: the reading before this one, with its line; from the column check the last reading, or, when another
    /// currency led there, what was shown before with its own currency. The column check keeps its answers for when No
    /// leads there again.
    func back() {
        guard canGoBack, !isReading else { return }
        switch step {
        case .reading(let index): move(to: .reading(index - 1), answers)
        case .dates(let index): move(to: .dates(index - 1), answers)
        case .columns:
            if let origin {
                self.origin = nil
                columns = nil
                move(to: origin.step, origin.answers)
            } else {
                move(to: .reading(readings.count - 1), columns?.answers ?? answers)
            }
        case .agreed:
            answers.said = ImportAnswers()
            if agreedIn == .columns { showColumns() } else if let agreedIn { move(to: agreedIn, answers) }
        case .confirm: break
        }
    }

    /// Cancel: the file is not imported.
    func cancel() {
        newest?.cancel()
        imports.skipped(asked)
    }

    /// Waits until the newest answer is there (tests).
    func settled() async {
        await newest?.value
        await columns?.settled()
    }

    /// The line about the account, and what goes with it. It comes after the question whether the file is another one's.
    var account: AccountLine? { isUnconfirmed && question?.overlap != nil ? nil : AccountLine(question) }

    // MARK: reading again

    /// `keepsShowing`: false where the answer decides what comes next, so nothing else can be tapped until it is there.
    private func move(to step: Step, _ answers: FileCheckAnswers, keepsShowing: Bool = true) {
        newest?.cancel()
        var answers = answers
        // Read another way they are other payments.
        let readsAlike = step == self.step && answers.rows == self.answers.rows
        if !readsAlike { answers.said = ImportAnswers() }
        let reading: FileReading? = if case let .reading(index) = step { readings[index] } else { nil }
        let dated: DateReading? = if case let .dates(index) = step { dateReadings[index] } else { nil }
        let agreed: CsvLayout? = if case let .agreed(layout) = step { layout } else { nil }
        // The payments of this step in this currency are known already: shown at once, while the ledger is asked what they do.
        let isShown: Bool
        if !keepsShowing {
            isShown = false
        } else if let reading {
            isShown = answers.rows == nil || reading.currencyCheck.map { $0.proposedRows == 0 || $0.proposed == answers.rows } ?? true
        } else if let dated {
            isShown = answers.rows == nil || dated.question.openCode.map { $0 == answers.rows } ?? true
        } else {
            isShown = step == self.step && answers.rows == self.answers.rows && question != nil
        }
        if isShown {
            self.step = step
            self.answers = answers
            let account = question?.account, mostlyIncoming = readsAlike ? question?.mostlyIncoming : nil
            if let reading { show(reading) } else if let dated { show(dated.question) }
            // The line stays while the ledger is asked again, and so does the question under the same payments.
            question?.account = account
            question?.mostlyIncoming = mostlyIncoming
            question?.content = nil
        }
        isReading = !isShown
        newest = Task {
            let answer = await reader.answer(answers.picks(dates: dated?.order, layout: agreed ?? reading?.layout))
            guard !Task.isCancelled, let answer else { return }
            isReading = false
            if case let .layout(guess, _) = answer {
                guard !isShown else { return show(problem: Self.nothingRead) }
                origin = (self.step, self.answers)
                self.answers = answers
                columns = nil
                showColumns(guess)
                return
            }
            self.step = step
            self.answers = answers
            switch answer {
            case let .question(question):
                let payments = payments
                show(question)
                // The reading's own first payments begin with the one it reads differently.
                if isShown, !payments.isEmpty { self.payments = payments }
            case let .refused(words): show(problem: words)
            case .layout, .dates: break
            }
        }
    }

    static var nothingRead: String { String(localized: "No payments could be read with these columns.") }

    private func show(_ reading: FileReading) {
        question = reading.currencyCheck.map { FileQuestion(table: $0, preview: reading.preview, basis: basis) }
        payments = Array(reading.preview.prefix(Self.shownPayments))
        problem = nil
    }

    private func show(_ question: FileQuestion) {
        self.question = question
        payments = Array(question.preview.prefix(Self.shownPayments))
        problem = question.refusal.map { ImportWording.refused($0) }
    }

    private func show(problem: String) {
        question = nil
        payments = []
        self.problem = problem
    }

    private func showColumns(_ guess: LayoutGuess? = nil) {
        if let columns {
            columns.take(answers)
        } else if case let .layout(request) = asked {
            columns = ColumnCheckModel(reader: reader, guess: guess ?? request.guess, answers: answers)
        } else if let guess {
            columns = ColumnCheckModel(reader: reader, guess: guess, answers: answers)
        }
        step = .columns
    }
}

/// The lines a window shows about currencies: which one the open payments get, and what a new store adds up in, each
/// with Change; a currency is named by its code. Empty for a file that states every payment's currency.
nonisolated struct CurrencyLines: Sendable {
    /// The open payments' currency; nil: no line.
    let rows: String?
    /// How many payments that is about, and how many no total counts; each only when it says something.
    let open: (count: Int, of: Int)?
    let outside: (count: Int, home: String)?
    /// What the new store adds up in; nil: nothing to ask.
    let home: HomeCurrency?
    let homeChoices: [HomeCurrency]
    /// What totals are in, as far as the window knows: every other payment is written with its code.
    let total: HomeCurrency
    /// The currencies the list suggests for the open payments: the shown one, the one totals are in, the file's own.
    let suggested: [String]

    init(_ question: FileQuestion?, _ answers: FileCheckAnswers) {
        guard let question else {
            // Not readable in the chosen currency: that one, so another can be chosen.
            rows = answers.rows
            (open, outside, home, homeChoices) = (nil, nil, nil, [])
            suggested = [answers.rows].compactMap(\.self)
            total = .current
            return
        }
        rows = question.openCode
        home = answers.chosenHome(question)
        homeChoices = question.homeChoices
        total = home ?? question.counted
        let openRows = question.check.proposedRows, payments = question.payments
        open = openRows > 0 && openRows < payments ? (openRows, payments) : nil
        let others = question.outside(total)
        outside = openRows > 0 && others > 0 ? (others, total.code) : nil
        let own = question.check.votes.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
        suggested = [question.openCode, total.code].compactMap(\.self) + own
    }

    var isEmpty: Bool { rows == nil && home == nil }

    /// The small lines under the open payments' currency.
    func details(language: AppLanguage = .current) -> [String] {
        [open.map { FileCheckWording.open($0.count, of: $0.of, language: language) },
         outside.map { FileCheckWording.outside($0.count, home: $0.home, language: language) }].compactMap(\.self)
    }
}

/// The window's line about the account: "Account: Monzo · 12 new, 3 already there", with Change.
nonisolated struct AccountLine: Equatable, Sendable {
    struct Counts: Equatable, Sendable {
        let new: Int
        let known: Int
        let leftOut: Int
    }

    let question: AccountQuestion
    /// How many of the file's payments the account doesn't have yet, how many it has, and how many stay out; nil: not known now.
    let counts: Counts?

    init?(_ question: FileQuestion?) {
        guard let question, let account = question.account else { return nil }
        self.question = account
        counts = question.content.map { Counts(new: $0.newCount, known: $0.alreadyCount, leftOut: $0.leftOutCount) }
    }

    func text(language: AppLanguage = .current) -> String {
        guard let name = question.name, !name.isEmpty else { return language.string("Which account is this file from?") }
        guard let counts else { return Self.text(name, language: language) }
        guard counts.leftOut > 0 else {
            return language.string("Account: \(name) · \(counts.new) new, \(counts.known) already there")
        }
        return language.string("Account: \(name) · \(counts.new) new, \(counts.known) already there, \(counts.leftOut) left out")
    }

    /// The line without its counts.
    static func text(_ name: String, language: AppLanguage = .current) -> String { language.string("Account: \(name)") }

    /// What Change's list writes under an account.
    static func detail(_ choice: AccountQuestion.Choice, language: AppLanguage = .current) -> String {
        guard let day = choice.lastDay else { return language.string("No payments yet") }
        return language.string("Last payment \(ReceiptPageWording.shortDate(day, language: language))")
    }

    func problem(language: AppLanguage = .current) -> String? {
        switch question.problem {
        case .noName: language.string("Type a name for the account.")
        case .nameTaken: language.string("There is already an account with this name.")
        case nil: nil
        }
    }
}

/// What a person can do with a file that doesn't fit its account's payments.
nonisolated struct FileCheckChoices: Equatable, Sendable {
    let canChangeAccount: Bool
    let canChangeColumns: Bool
    let canImportAnyway: Bool
    /// How many payments that adds; nil: it can't be, or another question comes first.
    let newPayments: Int?
    /// All that speaks against it is that a few rows look like stored ones.
    private let onlyLooksAlike: Bool

    init(_ question: FileQuestion?, canChangeColumns: Bool) {
        let stop = question?.stop
        canChangeAccount = stop?.knownDays != nil && question?.account != nil
        self.canChangeColumns = canChangeColumns
        canImportAnyway = stop?.allowsImport == true
        newPayments = canImportAnyway ? question?.content?.newCount : nil
        onlyLooksAlike = stop?.knownDays == nil
    }

    func importLabel(language: AppLanguage = .current) -> String {
        onlyLooksAlike ? language.string("These are different payments") : language.string("Import anyway")
    }

    /// What each choice does, in a line of its own.
    func lines(language: AppLanguage = .current) -> [String] {
        var lines: [String] = []
        if canChangeAccount { lines.append(language.string("Change account: if the file is from another account.")) }
        if canChangeColumns { lines.append(language.string("Change columns: if a date or an amount is wrong here.")) }
        if let newPayments {
            let label = importLabel(language: language)
            lines.append(newPayments == 1 ? language.string("\(label): adds 1 new payment.")
                : language.string("\(label): adds \(newPayments) new payments."))
        }
        return lines
    }
}

/// The words of the question about payments that another account has.
nonisolated struct OverlapWords: Equatable, Sendable {
    /// "For 60 of these 240, “VR Bank” has a payment with the same day and amount."
    let found: String
    /// The account number the file shows; nil: none.
    let number: String?
    /// Some of them, as the file calls them; under each, where it has another one, the name it is stored with.
    let payments: [PreviewPayment]
    let question: String
    let yes: String
    let no: String
    /// What each answer does; nil: its button says it.
    let yesDoes: String?
    let noDoes: String?

    init(_ overlap: ImportOverlap, language: AppLanguage = .current) {
        let shared = overlap.rows.count, name = overlap.name
        found = overlap.isAnother
            ? language.string("For \(shared) of these \(overlap.count), “\(name)” also has a payment with the same day and amount.")
            : language.string("For \(shared) of these \(overlap.count), “\(name)” has a payment with the same day and amount.")
        number = overlap.number.map { language.string("The file’s account number: \($0)") }
        payments = overlap.pairs.map { pair in
            var row = PreviewPayment(pair.payment, language: language)
            row.detail = pair.hasTwoNames ? language.string("“\(pair.stored)” in “\(name)”") : nil
            return row
        }
        if overlap.beginsAccount {
            question = language.string("Is this file from the same account? Not only the same bank.")
            yes = language.string("Yes")
            no = language.string("No")
            yesDoes = language.string("Adds \(overlap.adds) to “\(name)”. Later files like this go there too.")
            noDoes = language.string("Imports \(overlap.count) into another account. If it is the same one after all, \(shared) count twice.")
        } else {
            question = language.string("Are they the same payments?")
            yes = language.string("Yes, leave these \(shared) out")
            no = language.string("No, import them too")
            (yesDoes, noDoes) = (nil, nil)
        }
    }
}

/// The window's words that depend on the engine's answer (English here, German in the catalog).
nonisolated enum FileCheckWording {
    /// Under the payments of PayPal's file read one way: the days it has then.
    static func days(_ reading: DateReading, language: AppLanguage = .current) -> String {
        language.string("Read this way the file is from \(ImportWording.period(reading.firstDay, reading.lastDay, language: language)).")
    }

    /// A kind of payment nobody knows: "Quarz Bonus: 2 payments, £28.50".
    static func unknownType(_ type: PaypalRowReport.UnknownType, home: HomeCurrency, language: AppLanguage = .current) -> String {
        let total = ForeignMoney.payment(Double(type.total) ?? 0, currency: type.currency, home: home, language: language)
        let name = type.type.isEmpty ? language.string("Without a type") : type.type
        return type.count == 1 ? language.string("\(name): 1 payment, \(total)")
            : language.string("\(name): \(type.count) payments, \(total)")
    }

    /// Said before the person decides: bookings that can't be read, known ones that keep the day and amount they are stored
    /// with, and what earlier files of the same table were read with.
    static func notes(_ question: FileQuestion, language: AppLanguage = .current) -> [String] {
        let changed = question.content?.changedAmount ?? 0
        return [question.unread > 0 ? unread(question.unread, language: language) : nil,
                changed > 0 ? ImportWording.changedAmount(changed, language: language) : nil,
                question.earlier.map { earlier($0, language: language) }].compactMap(\.self)
    }

    /// Bookings that wouldn't be imported.
    static func unread(_ count: Int, language: AppLanguage = .current) -> String {
        language.string("\(count) bookings in this file can’t be read and would be missing.")
    }

    /// What earlier files of the same table were read with.
    static func earlier(_ reading: EarlierReading, language: AppLanguage = .current) -> String {
        switch reading {
        case let .date(column): language.string("Earlier files used “\(column)” as the date.")
        case let .amount(column): language.string("Earlier files used “\(column)” as the amount.")
        case let .amounts(out, `in`): language.string("Earlier files used “\(out)” as money out and “\(`in`)” as money in.")
        case let .name(column): language.string("Earlier files used “\(column)” as the name.")
        case let .text(column): language.string("Earlier files used “\(column)” as the payment text.")
        case let .currency(column): language.string("Earlier files used “\(column)” as the currency.")
        case let .dateFormat(format): language.string("Earlier files were read with dates like \(LayoutDraft.example(of: format)).")
        case let .numberFormat(format): language.string("Earlier files were read with amounts like \(LayoutDraft.example(ofNumberFormat: format)).")
        case .direction: language.string("Earlier files were read with money in and out another way.")
        case .otherwise: language.string("Earlier files were read with other columns.")
        }
    }

    /// The question under a reading's payments. Where most of them would be money in, that is said before it.
    static func asks(_ incoming: MostlyIncoming?, home: HomeCurrency, language: AppLanguage = .current) -> String {
        [incoming.map { mostlyIncoming($0, home: home, language: language) }, language.string("Does this look right?")]
            .compactMap(\.self).joined(separator: " ")
    }

    /// Said of a file that would bring in more payments than go out, with the largest as the example.
    static func mostlyIncoming(_ incoming: MostlyIncoming, home: HomeCurrency, language: AppLanguage = .current) -> String {
        guard let example = incoming.example else {
            return language.string("Most payments in this file would count as money coming in.")
        }
        let value = Double(example.amount) ?? 0
        let amount = home.counts(example.currency) ? Money.precise(value, currency: home, language: language)
            : ForeignMoney.amount(value, code: example.currency, language: language)
        // A payment text can be hundreds of characters long: the payments and the buttons keep their room.
        let name = example.name.count > 40 ? example.name.prefix(40).trimmingCharacters(in: .whitespaces) + "…" : example.name
        return language.string("Most payments in this file would count as money coming in, for example \(amount) (\(name)).")
    }

    /// "Amounts in GBP", with Change beside it.
    static func amounts(in code: String, language: AppLanguage = .current) -> String { language.string("Amounts in \(code)") }

    /// "Add up in GBP", with Change beside it.
    static func addUp(in code: String, language: AppLanguage = .current) -> String { language.string("Add up in \(code)") }

    /// Change's name for VoiceOver.
    static func changeLabel(_ code: String, language: AppLanguage = .current) -> String {
        language.string("Change the currency, \(code)")
    }

    static func open(_ count: Int, of all: Int, language: AppLanguage = .current) -> String {
        count == 1 ? language.string("1 of \(all) payments doesn’t say its currency")
            : language.string("\(count) of \(all) payments don’t say their currency")
    }

    static func outside(_ count: Int, home: String, language: AppLanguage = .current) -> String {
        language.string("\(count) not in \(home), so in no total")
    }

    /// What a reading changes, as one short line under "Does this look right?"'s payments; nil when there is no plain
    /// sentence for it.
    static func change(_ reason: ReadingReason?, language: AppLanguage = .current) -> String? {
        switch reason {
        case .dateFormat: language.string("Day and month swapped")
        case .debitCredit, .invertSign: language.string("Money in and out swapped")
        case .counterpartyText: language.string("Name and payment text swapped")
        case .sign: language.string("Money in and out read another way")
        case .amount: language.string("Other amounts")
        case .counterparty: language.string("Other names")
        case .valueDate: language.string("The file’s other date")
        case .currency: language.string("Another currency column")
        case .numberFormat: language.string("Decimal point and comma swapped")
        case .other, nil: nil
        }
    }
}
