import Foundation
import Observation

/// What the window's steps share: the person's answers so far.
nonisolated struct FileCheckAnswers: Equatable, Sendable {
    /// The currency chosen for the open payments; nil: the proposed one.
    var rows: String?
    /// "Add up in"; nil: the preset.
    var home: HomeCurrency?

    /// What confirming a file read like this says: the currency the window shows for the open payments, and what it
    /// shows to add up in, where it asks for either.
    func choice(_ question: CurrencyQuestion?, layout: CsvLayout?) -> ImportChoice {
        ImportChoice(rows: question?.openCode, home: question.flatMap(chosenHome), layout: layout)
    }

    /// What the window shows to add up in; nil where the file leaves no choice.
    func chosenHome(_ question: CurrencyQuestion) -> HomeCurrency? {
        guard case let .ask(among, preset)? = question.home else { return nil }
        return home.flatMap { among.contains($0) ? $0 : nil } ?? preset
    }
}

/// The window for a file that asks something: an unknown CSV's readings and column check, or, for a file that only
/// leaves its currency open, its first payments with that currency.
@MainActor @Observable
final class FileCheckModel {
    enum Step: Equatable {
        /// One of the engine's readings (its place in `readings`).
        case reading(Int)
        /// The column check: no reading fitted, there was none, or another currency made the file unclear.
        case columns
        /// The file reads by itself, but leaves its currency open.
        case currency
    }

    /// How many of a file's first payments the window shows.
    static let shownPayments = 3

    let asked: ImportQuestion
    let file: ImportFile
    let readings: [FileReading]
    private(set) var step: Step
    private(set) var answers = FileCheckAnswers()
    /// What the file says about its currencies as it is read now; nil when it can't be read this way.
    private(set) var question: CurrencyQuestion?
    /// The first payments as the window shows them.
    private(set) var payments: [BankTxn] = []
    /// Why the file can't be read in the chosen currency.
    private(set) var problem: String?
    /// The file is being read again: nothing can be confirmed until the newest answer is there.
    private(set) var isReading = false
    /// The column check, made when it is first shown.
    private(set) var columns: ColumnCheckModel?

    private let attempt: ImportAttempt
    private var basis: ReadBasis { attempt.basis ?? ReadBasis() }
    /// Where Back leads from a column check that another currency opened: what was shown before it.
    private var origin: (step: Step, answers: FileCheckAnswers)?
    private var isAnswered = false
    @ObservationIgnored private let phone: PhoneBackend
    @ObservationIgnored private let imports: ImportStore
    @ObservationIgnored private var newest: Task<Void, Never>?

    init(asked: ImportQuestion, phone: PhoneBackend, imports: ImportStore) {
        self.asked = asked
        self.phone = phone
        self.imports = imports
        switch asked {
        case let .layout(request):
            file = request.file
            attempt = request.attempt ?? ImportAttempt(file: request.file)
            readings = request.readings
            step = .reading(0)
            if readings.isEmpty { showColumns(request.guess) } else { showReading(0) }
        case let .currency(request):
            file = request.attempt.file
            attempt = request.attempt
            readings = []
            step = .currency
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

    /// The shown reading's place, counted from 1 ("Suggestion 2 of 3"), nil in the column check.
    var number: Int? { if case let .reading(index) = step { index + 1 } else { nil } }

    /// What this reading changes, in one short line; none for the first one shown, and none for a change without a
    /// plain sentence.
    var change: String? {
        guard case let .reading(index) = step, index > 0, let reading else { return nil }
        return FileCheckWording.change(reading.reason)
    }

    /// Why a file the person has answered for asks again; nil for any other.
    var homeChange: String? { attempt.changed ? ImportWording.homeChanged(to: basis.counted) : nil }

    /// The window is on screen. When the store adds up in something else by now than the file was read with, the file is
    /// read again and asks afresh, or not at all, so no answer is wasted. Returns whether the window can stay.
    func appeared() async -> Bool {
        guard let basis = attempt.basis, !isAnswered else { return true }
        do { if try await phone.ledger.homeCurrency() == basis.home { return true } } catch { return true }
        guard !isAnswered else { return true }
        isAnswered = true
        newest?.cancel()
        imports.readAgain(asked)
        return false
    }

    /// Whether what the window shows can be imported.
    var canConfirm: Bool { step != .columns && !isReading && problem == nil && !isAnswered }

    /// The currency line and what goes with it.
    var currency: CurrencyLines { CurrencyLines(question, answers) }

    /// Yes, or Import on the short sheet: the file is read again as it is shown, and stored. A reading's layout is saved
    /// with its payments. Returns whether the window can close.
    func yes() async -> Bool {
        guard canConfirm else { return false }
        isAnswered = true
        imports.confirmed(asked, choice: answers.choice(question, layout: reading?.layout))
        return true
    }

    /// No: the next reading, or after the last one the column check.
    func no() {
        guard case let .reading(index) = step, !isReading else { return }
        if readings.indices.contains(index + 1) { move(to: .reading(index + 1), answers) } else { showColumns() }
    }

    /// Another currency for the open payments: the file is read again with it, the same way. What the window shows stays
    /// until the answer is there, so no payment ever stands under another currency's line.
    func changeRows(to code: String) {
        guard step != .columns, code != currency.rows else { return }
        var next = answers
        next.rows = code
        move(to: step, next)
    }

    /// Another currency for the new store to add up in.
    func changeHome(to home: HomeCurrency) { answers.home = home }

    /// There is a step to go back to: a reading after the first, or what came before the column check (nothing when it
    /// came at once because there were no readings).
    var canGoBack: Bool {
        switch step {
        case .reading(let index): index > 0
        case .columns: origin != nil || !readings.isEmpty
        case .currency: false
        }
    }

    /// Back: the reading before this one, with its line; from the column check the last reading, or, when another
    /// currency led there, what was shown before with its own currency. The column check keeps its answers for when No
    /// leads there again.
    func back() {
        guard canGoBack, !isReading else { return }
        switch step {
        case .reading(let index): move(to: .reading(index - 1), answers)
        case .columns:
            if let origin {
                self.origin = nil
                columns = nil
                move(to: origin.step, origin.answers)
            } else {
                move(to: .reading(readings.count - 1), columns?.answers ?? answers)
            }
        case .currency: break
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

    // MARK: reading again

    private func move(to step: Step, _ answers: FileCheckAnswers) {
        newest?.cancel()
        // As the engine read it at first, or with nothing open in it that a choice could change.
        if case let .reading(index) = step, answers.rows == nil || readings[index].currencyCheck?.proposedRows == 0 {
            isReading = false
            self.step = step
            self.answers = answers
            showReading(index)
            return
        }
        let layout: CsvLayout? = if case let .reading(index) = step { readings[index].layout } else { nil }
        isReading = true
        newest = Task {
            let answer: ReadAnswer?, failure: String?
            do { (answer, failure) = (try await phone.answer(for: attempt, assuming: answers.rows, layout: layout), nil) }
            catch { (answer, failure) = (nil, error.localizedDescription) }
            guard !Task.isCancelled else { return }
            isReading = false
            if case let .layout(guess, _)? = answer {
                origin = (self.step, self.answers)
                self.answers = answers
                columns = nil
                showColumns(guess)
                return
            }
            self.step = step
            self.answers = answers
            switch answer {
            case let .question(question)?: show(question)
            case let .refused(error)?: show(problem: error.localizedDescription)
            default: show(problem: failure ?? "")
            }
        }
    }

    private func showReading(_ index: Int) {
        let reading = readings[index]
        question = reading.currencyCheck.map { CurrencyQuestion(table: $0, preview: reading.preview, basis: basis) }
        payments = Array(reading.preview.prefix(Self.shownPayments))
        problem = nil
    }

    private func show(_ question: CurrencyQuestion) {
        self.question = question
        payments = Array(question.preview.prefix(Self.shownPayments))
        problem = nil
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
            columns = ColumnCheckModel(asked: asked, attempt: attempt, guess: guess ?? request.guess, answers: answers,
                                       phone: phone, imports: imports)
        } else if let guess {
            columns = ColumnCheckModel(asked: asked, attempt: attempt, guess: guess, answers: answers,
                                       phone: phone, imports: imports)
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

    init(_ question: CurrencyQuestion?, _ answers: FileCheckAnswers) {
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

/// The window's words that depend on the engine's answer (English here, German in the catalog).
nonisolated enum FileCheckWording {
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
        case .numberFormat: language.string("Amounts read another way")
        case .other, nil: nil
        }
    }
}
