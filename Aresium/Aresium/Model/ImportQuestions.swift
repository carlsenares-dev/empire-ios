import Foundation

// What an import asks before a file is saved, and what the person answered. A file that leaves a currency open is not
// stored until its currency is confirmed, whoever wrote the file.

/// The person's answers for one file. They stay with its attempt through Retry, an interruption and every further
/// question, until the person gives others.
nonisolated struct ImportChoice: Equatable, Sendable {
    /// The currency of the payments whose currency the file leaves open; nil: not asked yet.
    var rows: String?
    /// "Add up in", for the file that decides what a new store adds up in.
    var home: HomeCurrency?
    /// How the dates of PayPal's file read, where they don't say it.
    var dates: DateOrder?
    /// Exactly the layout the person confirmed: the file is read with this one only.
    var layout: CsvLayout?
    /// The account the file's first reading named, a hint and no answer. Read with a confirmed layout, the engine no longer names the bank.
    var account: LedgerAccount?
    /// The account the person picked for the file, or named for it.
    var goesTo: AccountPick?
    /// What the person said about payments that an account has already.
    var answers: ImportAnswers?
    /// What the window showed when the person said Yes: only exactly that is saved. Nil: not confirmed.
    var yes: ImportContent?

    /// An answer adds to the ones given before: what it leaves out stays as it was. A Yes is only ever its own.
    func adding(to earlier: ImportChoice) -> ImportChoice {
        ImportChoice(rows: rows ?? earlier.rows, home: home ?? earlier.home, dates: dates ?? earlier.dates, layout: layout ?? earlier.layout,
                     account: account ?? earlier.account, goesTo: goesTo ?? earlier.goesTo, answers: answers ?? earlier.answers, yes: yes)
    }

    /// The Yes doesn't hold any more, and neither does what was said about stored payments: both are asked again.
    mutating func withdrawYes() { (yes, answers) = (nil, nil) }

    /// The account a file read with the confirmed layout belongs to: the first reading's bank. An account that is only named
    /// after the table's columns gives way to the one the layout finds, and any gives way to an account number.
    func account(for read: LedgerAccount) -> LedgerAccount {
        guard layout != nil, let account, !account.id.hasPrefix(AccountKey.layoutPrefix) else { return read }
        return LedgerAccount(id: account.iban == nil && read.iban != nil ? read.id : account.id, name: account.name, iban: account.iban ?? read.iban,
                             bank: account.bank ?? read.bank, currency: read.currency)
    }
}

/// What a window shows of a file read one way: what it says about its currencies, for the person to confirm the open ones,
/// and, in a new store, what to add up in; and what saving it would do.
nonisolated struct FileQuestion: Equatable, Sendable {
    /// How many of its first payments a window can show.
    static let shownPayments = 5

    let check: CurrencyCheck
    /// All the file's payments per currency, the open ones in the proposed or chosen one.
    let codes: [String: Int]
    let preview: [BankTxn]
    /// What a store without a home currency would take from this file; nil when the store has one.
    let home: FirstHome?
    /// What the store adds up in, or would with this file.
    let counted: HomeCurrency
    /// The layout the file was read with; nil for a bank's own and a file without one.
    let layout: CsvLayout?
    /// What a Yes to it says; nil: it can't be confirmed, as it is refused or not judged yet.
    var content: ImportContent?
    /// The line about its account; nil: nothing to ask, or not judged yet.
    var account: AccountQuestion?
    /// The account that has payments of the file already, asked about before the line about its account; nil: none.
    var overlap: ImportOverlap?
    /// The kinds of payment nobody knows, for the person to say Yes to.
    var unknownTypes: [PaypalRowReport.UnknownType] = []
    /// Why it can't be imported with these answers.
    var refusal: ImportRefusal?
    /// Why it doesn't fit what its account has; nil: it does, or it isn't judged yet.
    var stop: ImportStop?
    /// Its columns as it was read, to change them where it doesn't fit; nil: it has none that can be changed.
    var columns: LayoutGuess?
    /// What earlier files of its table were read with, where that was something else.
    var earlier: EarlierReading?
    /// How many of its bookings can't be read, so that they would be missing. 0 where the file is refused: that says why.
    var unread = 0
    /// More of its payments come in than go out; nil: they don't, it is refused, or only its first payments are known.
    var mostlyIncoming: MostlyIncoming?

    /// `basis`: what the file was read with.
    init(check: CurrencyCheck, codes: [String: Int], preview: [BankTxn], basis: ReadBasis, layout: CsvLayout? = nil) {
        self.layout = layout
        self.check = check
        self.codes = codes
        self.preview = Array(preview.prefix(Self.shownPayments))
        let first = basis.home == nil ? FirstHome.of(check, codes: codes, region: basis.counted) : nil
        home = first
        counted = first?.preset ?? basis.counted
    }

    /// A table's reading comes with its first payments only. All its stated payments vote, so the check counts the rest.
    init(table check: CurrencyCheck, preview: [BankTxn], basis: ReadBasis) {
        var codes = check.votes
        if check.proposedRows > 0 { codes[check.proposed, default: 0] += check.proposedRows }
        self.init(check: check, codes: codes, preview: preview, basis: basis)
    }

    /// The whole file as it was read and judged.
    init(_ read: ReadFile, proposal: ImportProposal? = nil, refusal: ImportRefusal? = nil) {
        self.init(check: read.check, codes: read.file.currencyCodes, preview: read.file.transactions, basis: read.basis,
                  layout: read.isBanksOwn ? nil : read.file.layout)
        content = proposal?.content
        account = proposal?.account
        overlap = proposal?.overlap
        unknownTypes = read.unknownTypes
        self.refusal = refusal
        stop = proposal?.stop
        earlier = proposal?.earlier
        unread = refusal == nil ? read.file.skippedBookedCount ?? 0 : 0
        columns = stop == nil ? nil : LayoutGuess(asRead: read.file)
        mostlyIncoming = refusal == nil ? MostlyIncoming(read.file.transactions) : nil
    }

    var payments: Int { codes.values.reduce(0, +) }

    /// The currency its open payments get; nil when every payment says its own.
    var openCode: String? { check.proposedRows > 0 ? check.proposed : nil }

    /// How many of its payments no total of this currency would count.
    func outside(_ home: HomeCurrency) -> Int { payments - (codes[home.code] ?? 0) }

    /// What the person chooses among when the file can't say what a new store adds up in.
    var homeChoices: [HomeCurrency] { if case let .ask(among, _)? = home { among } else { [] } }
}

/// More of a file's payments come in than go out. A card whose purchases have no minus reads like this.
nonisolated struct MostlyIncoming: Equatable, Sendable {
    /// The largest that comes in and has a name; nil: none has one.
    let example: BankTxn?

    /// nil: as many go out, or there are too few payments to tell.
    init?(_ payments: [BankTxn]) {
        func value(_ payment: BankTxn) -> Double { Double(payment.amount) ?? 0 }
        let incoming = payments.filter { value($0) > 0 }
        guard payments.count >= 3, incoming.count > payments.count(where: { value($0) < 0 }) else { return nil }
        // The engine writes "(no description)" where a row has no words.
        example = incoming.filter { !["", "(no description)"].contains($0.name) }.max { value($0) < value($1) }
    }
}

/// PayPal's file read in one of the two orders its dates allow.
nonisolated struct DateReading: Equatable, Sendable {
    let order: DateOrder
    let question: FileQuestion
    let firstDay: String
    let lastDay: String

    init(_ read: ReadFile, order: DateOrder) {
        self.order = order
        question = FileQuestion(read)
        let days = read.file.transactions.map(\.day)
        (firstDay, lastDay) = (days.min() ?? "", days.max() ?? "")
    }
}

/// What a file that asks says when it is read again (`PhoneBackend.answer`).
nonisolated enum ReadAnswer: Equatable, Sendable {
    /// It can be confirmed as it reads now.
    case question(FileQuestion)
    /// Its dates read both ways.
    case dates([DateReading])
    /// Read this way its columns or amounts are unclear.
    case layout(LayoutGuess, [FileReading])
    /// Read this way it can't be imported, for this reason in words.
    case refused(String)
}

/// What a new store's first file says about the currency to add up in.
nonisolated enum FirstHome: Equatable, Sendable {
    case decided(HomeCurrency)
    /// The file can't say: one of these, `preset` unless the person picks another.
    case ask(among: [HomeCurrency], preset: HomeCurrency)

    /// What to take when nobody answers.
    var preset: HomeCurrency {
        switch self {
        case let .decided(home): home
        case let .ask(_, preset): preset
        }
    }

    /// The person's pick, where the file leaves the choice and it is among it; else what nobody has to answer.
    func chosen(_ pick: HomeCurrency?) -> HomeCurrency {
        guard case let .ask(among, preset) = self else { return preset }
        return pick.flatMap { among.contains($0) ? $0 : nil } ?? preset
    }

    /// The first that applies: the file's own currency; the one its open payments get; the one most of its payments are
    /// in. One that can't be a home currency decides nothing: the person chooses among all, the region's is preset.
    /// `codes`: the file's payments per currency.
    static func of(_ check: CurrencyCheck, codes: [String: Int], region: HomeCurrency) -> FirstHome {
        let anyOfAll = FirstHome.ask(among: HomeCurrency.all, preset: region)
        if let code = check.fileCurrency ?? (check.proposedRows > 0 ? check.proposed : nil) {
            return HomeCurrency(code).map(FirstHome.decided) ?? anyOfAll
        }
        // Without a vote (PayPal's converted purchases have none) the payments themselves are counted.
        let counted = check.votes.isEmpty ? codes : check.votes
        let most = counted.values.max()
        let tied = counted.filter { $0.value == most }.keys.compactMap { HomeCurrency($0) }.sorted { $0.code < $1.code }
        guard let first = tied.first else { return anyOfAll }
        guard tied.count > 1 else { return .decided(first) }
        if tied.contains(region) { return .ask(among: tied, preset: region) }
        let payments = { (home: HomeCurrency) in codes[home.code] ?? 0 }
        return .ask(among: tied, preset: tied.dropFirst().reduce(first) { payments($1) > payments($0) ? $1 : $0 })
    }
}

/// A file of the import queue that waits for the person.
enum ImportQuestion: Identifiable {
    /// Its columns are unclear.
    case layout(LayoutRequest)
    /// PayPal's file, whose dates read both ways.
    case dates(DatesRequest)
    /// It can be read; what is left are lines on one short window.
    case confirm(ConfirmRequest)

    var id: UUID {
        switch self {
        case let .layout(request): request.id
        case let .dates(request): request.id
        case let .confirm(request): request.id
        }
    }
}

struct DatesRequest: Identifiable {
    let id = UUID()
    let attempt: ImportAttempt
    /// The one the region writes first.
    let readings: [DateReading]
}

struct ConfirmRequest: Identifiable {
    let id = UUID()
    let attempt: ImportAttempt
    let question: FileQuestion
}

extension BankFile {
    /// All its payments per currency.
    nonisolated var currencyCodes: [String: Int] {
        transactions.reduce(into: [:]) { $0[$1.currency, default: 0] += 1 }
    }

    /// What the file says about its currencies, counted from its payments. A file read with currency options says for
    /// every payment whether it states its currency. Where that is missing the file can't be read: it must never pass
    /// for a file that states them all.
    nonisolated func checkedCurrencies() throws -> CurrencyCheck {
        let open = transactions.count { $0.currencyEvidence == .proposed }
        guard transactions.allSatisfy({ $0.currencyEvidence != nil }), currencyCheck != nil || open == 0 else {
            throw EngineError.bankFile(code: "unknown", message: "A payment without currency evidence")
        }
        return CurrencyCheck(votes: currencyCheck?.votes ?? [:], fileCurrency: currencyCheck?.fileCurrency,
                             proposed: currencyCheck?.proposed ?? HomeCurrency.euro.code,
                             proposedFrom: currencyCheck?.proposedFrom ?? .unknown,
                             proposedRows: max(open, currencyCheck?.proposedRows ?? 0))
    }
}

extension CsvLayout {
    /// As it may leave the phone: the currency a person chose for its files stays here.
    nonisolated var withoutChosenCurrency: CsvLayout {
        var layout = self
        layout.currency = nil
        return layout
    }

    /// Whether both read the same table the same way, however its headings are spelled: their currency only proposes. Two
    /// missing ones do.
    nonisolated static func readAlike(_ one: CsvLayout?, _ other: CsvLayout?) -> Bool {
        let readings = [one, other].map { layout in
            layout.map {
                var reading = $0.withoutChosenCurrency
                reading.header = [PhoneLedger.tableKey($0)]
                return reading
            }
        }
        return readings[0] == readings[1]
    }

    /// Whether the engine itself knows this layout, a recognised bank's: it serves the file that asked, and is neither
    /// saved, which would freeze it, nor sent. One saved before (`saved`) is the person's own.
    nonisolated func isBanksOwn(saved: [CsvLayout]) -> Bool {
        guard let profile else { return false }
        return !saved.contains { $0.profile == profile && PhoneLedger.layoutID($0) == PhoneLedger.layoutID(self) }
    }
}
