import Foundation

// exports). Field names are the engine's; optional fields the engine leaves out stay out when encoded, so a value passed
// back (a saved layout, say) reaches the engine exactly as it came.

nonisolated struct EngineCategory: Codable, Equatable, Sendable {
    struct Names: Codable, Equatable, Sendable {
        let en: String
        let de: String
    }
    let id: String
    let name: Names
    /// The group in the picker ("Everyday", "Home", …): the engine's English word, worded by the app (`CategoryGroup`).
    let group: String
    /// "spend", "income" or "transfer": how it counts.
    let kind: String

    func name(in language: AppLanguage) -> String { language == .german ? name.de : name.en }
}

/// A category's icon (a Lucide name, mapped by `CategorySymbol`) and colour (`#RRGGBB`).
nonisolated struct CategoryLook: Codable, Equatable, Sendable {
    let icon: String
    let color: String
}

/// Everything the engine says about categories, read once per engine: the default list, the two built-ins, their looks
/// and the look of a person's own category.
nonisolated struct CategoryCatalog: Codable, Equatable, Sendable {
    let defaults: [EngineCategory]
    let builtIns: [EngineCategory]
    let looks: [String: CategoryLook]
    let custom: CategoryLook

    /// The built-in category for money between one's own accounts (`OWN_TRANSFERS`).
    static let ownTransfers = "own-transfers"
    /// The default category for money put aside: a fund purchase is no spending, so it is always there, ticked or not.
    static let savings = "savings-investing"
    static let alwaysThere: Set<String> = [savings, ownTransfers]
    /// The built-in "Not sorted"; the app keeps such payments without a category (see `PhoneCategoryList`).
    static let notSorted = "not-sorted"

    func category(_ id: String) -> EngineCategory? {
        defaults.first { $0.id == id } ?? builtIns.first { $0.id == id }
    }

    /// Stored payback links use the catalog's transfer categories even when they are outside the picker's list.
    var transferIDs: Set<String> {
        Set((defaults + builtIns).map(\.id).filter { category($0)?.kind == "transfer" })
    }

    func look(_ id: String) -> CategoryLook { looks[id] ?? custom }

    /// An unresolved category, including Not sorted when no phone catalog has been loaded.
    static func fallbackLook(named name: String?, in catalog: Self?) -> CategoryLook {
        if name == CategoryName.uncategorised {
            return catalog?.look(notSorted) ?? CategoryLook(icon: "CircleHelp", color: "#767B80") // Engine's Not sorted.
        }
        return catalog?.custom ?? CategoryLook(icon: "Tag", color: "#9A9FA6") // Engine's custom look.
    }
}

// MARK: - what a file says about its currencies (aresium/src/engine/readers/currency.ts)

/// Which way round slash dates are: 03/04 is 3 April (`dmy`) or 4 March (`mdy`).
nonisolated enum DateOrder: String, Codable, Equatable, Sendable { case dmy, mdy }

/// The readers' options (`ReadBasis.options`). An option that is nil is left out.
nonisolated struct ReaderOptions: Encodable, Equatable, Sendable {
    /// The code for payments whose currency the file leaves open, when nothing else gives one.
    var defaultCurrency: String?
    /// The person's choice for this file's open payments; it never changes a payment whose currency the file states.
    var assumedCurrency: String?
    /// Only for the first guess of an unknown bank CSV, and only where the file itself leaves it open. PayPal's file never
    /// follows them.
    var hints: ReaderHints?
    /// The person's answer for a PayPal file whose dates read both ways; it never overrules the file.
    var answeredDateOrder: DateOrder?
}

/// A part of an answer that only adds to it. One the app cannot read, from a newer engine say, counts as missing instead
/// of failing the whole file: the overload below is the one the compiler uses for such optional properties.
nonisolated protocol ReadLeniently: Decodable {}

nonisolated extension KeyedDecodingContainer {
    func decodeIfPresent<Value: ReadLeniently>(_ type: Value.Type, forKey key: Key) throws -> Value? {
        try? decode(type, forKey: key)
    }
}

/// Whether the file states a payment's currency, or the reader proposed it.
nonisolated enum CurrencyEvidence: String, Codable, Equatable, Sendable, ReadLeniently { case stated, proposed }

/// What a file says about its currencies as a whole.
nonisolated struct CurrencyCheck: Codable, Equatable, Sendable, ReadLeniently {
    /// Where the proposed code came from. `unknown` stands for a word a newer engine might add.
    enum Source: String, Codable, Equatable, Sendable {
        case choice, file, layout, `default`, unknown

        init(from decoder: Decoder) throws {
            self = Source(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
        }
    }

    /// How many payments with a stated currency vote for each code.
    let votes: [String: Int]
    /// The code with the most votes; nil when none votes or two codes tie.
    let fileCurrency: String?
    /// The code the payments got whose currency the file leaves open.
    let proposed: String
    let proposedFrom: Source
    let proposedRows: Int
}

extension CurrencyCheck {
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        votes = (try? container.decode([String: Int].self, forKey: .votes)) ?? [:]
        fileCurrency = try? container.decode(String.self, forKey: .fileCurrency)
        proposed = try container.decode(String.self, forKey: .proposed)
        proposedFrom = (try? container.decode(Source.self, forKey: .proposedFrom)) ?? .unknown
        proposedRows = (try? container.decode(Int.self, forKey: .proposedRows)) ?? 0
    }
}

/// What in a file made the readers refuse it (`RefusalDetails`). `booking` is for the app, never for the person.
nonisolated struct RefusalDetails: Decodable, Equatable, Sendable, ReadLeniently {
    /// `unknown` stands for a reason a newer engine might add.
    enum Reason: String, Decodable, Equatable, Sendable {
        case mixedHeader, conflictingUnit, componentCurrency, componentAmount, accountCurrency, duplicateBooking
        /// PayPal's short download, without a transaction code or without gross and net.
        case paypalShortLayout
        /// A PayPal payment's date or amount that can't be read; a date also when it contradicts the order of an earlier one.
        case paypalDate, paypalAmount
        /// A ZIP with PayPal's file beside a bank's, and one whose PayPal file (`member`) has dates that read both ways.
        case mixedArchive, paypalDateInArchive
        /// A ZIP whose files are of several formats: CAMT, MT940 or two tables, or an Excel file or a ZIP beside them. So an import has
        /// one format, and a payment that another one names differently is told by it (`importsOfOtherFormats`).
        case severalFormats
        /// An Excel file with payment tables on several sheets.
        case severalSheets
        case unknown

        init(from decoder: Decoder) throws {
            self = Reason(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
        }
    }

    let reason: Reason
    var column: String?
    /// Among all rows of the table, counted from 0.
    var row: Int?
    var component: String?
    var booking: String?
    /// The name of the file in a ZIP.
    var member: String?
}

nonisolated struct BankTxn: Codable, Equatable, Sendable {
    let externalId: String
    let bookingDate: String
    var valueDate: String?
    let amount: String
    var balance: String?
    let currency: String
    let description: String
    var counterparty: String?
    /// The other party's IBAN (checked, no spaces, upper case), where the file has one: the own-transfer proof.
    var counterpartyIban: String?
    var raw: JSONValue?
    var balanceChecked: Bool? = nil
    /// Only with `ReaderOptions`.
    var currencyEvidence: CurrencyEvidence? = nil

    /// The booking day, `YYYY-MM-DD`.
    var day: String { String(bookingDate.prefix(10)) }
}

nonisolated struct BankAccount: Codable, Equatable, Sendable {
    var iban: String?
    var name: String?
    var currency: String?
}

nonisolated struct BankName: Codable, Equatable, Sendable {
    let id: String
    let name: String
}

nonisolated struct StatementProblem: Codable, Equatable, Sendable {
    let reason: String
    let firstDay: String?
    let lastDay: String?
    /// The currencies of the balances it breaks; only with `ReaderOptions`.
    var currencies: [String]? = nil
}

/// What `readBankFile` returns. An unknown CSV comes back without payments and with `needsLayout`: the person confirms
/// a layout, which is saved, and the file is read again with it.
nonisolated struct BankFile: Codable, Equatable, Sendable {
    /// "camt", "mt940", "paypal" or "csv".
    let format: String
    var bank: BankName?
    var account: BankAccount?
    let transactions: [BankTxn]
    var skipped: Int?
    /// Bookings left out because they can't be read; for a CSV or Excel file only with `ReaderOptions`. nil: none.
    var skippedBookedCount: Int?
    var statementProblems: [StatementProblem]?
    var layout: CsvLayout?
    var encoding: String?
    var needsLayout: LayoutGuess?
    /// Only with `ReaderOptions`. A file that still needs a layout has it on the guess and on each reading instead.
    var currencyCheck: CurrencyCheck? = nil
    /// Every table the payments were read from, as the engine names them; nil without any (CAMT, MT940) and without
    /// `ReaderOptions`. `layout` is no substitute: it has a saved layout's spelling and, for a ZIP, one file's table only.
    var tables: [FileTable]? = nil
    // PayPal's file, only with `ReaderOptions`. These are never read leniently: a missing one says there is nothing to ask.
    /// Which way round its slash dates were read, and why; nil where every date has its year first. A ZIP whose files differ
    /// has no order.
    var dateOrder: DateOrder? = nil
    var dateOrderFrom: DateOrderSource? = nil
    /// The rows it can't place; nil: none.
    var paypalRows: PaypalRowReport? = nil

    enum DateOrderSource: String, Codable, Equatable, Sendable {
        /// The file's own dates show it.
        case file
        /// The person said it (`ReaderOptions.answeredDateOrder`).
        case answer
        /// Neither: the month was read first, and the person has to be asked.
        case `default`
    }

    /// The export a payment came from, as the sorting rules name it: PayPal's own export, or a bank's.
    var source: String { format == "paypal" ? "paypal" : "bank" }

    /// Its tables as an import remembers them: none is an empty list for a statement, which has none; for any other file it
    /// isn't known.
    var knownTables: [FileTable]? { tables ?? (["camt", "mt940"].contains(format) ? [] : nil) }
}

/// The rows of a PayPal file that the reader can't place (`PaypalRowReport`). A blank status or type is "".
nonisolated struct PaypalRowReport: Codable, Equatable, Sendable {
    struct Status: Codable, Equatable, Sendable {
        let status: String
        let count: Int
    }

    /// Payments of one type and currency that no list of the engine knows. They count as payments all the same.
    struct UnknownType: Codable, Equatable, Sendable {
        let type: String
        let currency: String
        let count: Int
        /// Their amounts added up, written as a payment's amount.
        let total: String
    }

    /// Rows left out for want of a transaction code.
    let withoutId: Int
    /// Payments that are not completed, by their status; the person's own deposits and withdrawals are not among them.
    let notCompleted: [Status]
    let unknownTypes: [UnknownType]
}

/// A table of a bank's file, by what it is recognised with (`PhoneLedger.tableKey`).
nonisolated struct FileTable: Codable, Equatable, Sendable {
    /// Its headings as they are written, with blank ones at the end; empty: it has none.
    let header: [String]
    let separator: String
    /// How many columns it has; only without headings.
    var columns: Int? = nil

    init(header: [String], separator: String, columns: Int? = nil) {
        self.header = header
        self.separator = separator
        self.columns = columns
    }

    init(_ layout: CsvLayout) {
        self.init(header: layout.header, separator: layout.separator,
                  columns: layout.header.isEmpty ? layout.columnCount : nil)
    }
}

nonisolated struct CsvLayout: Codable, Equatable, Sendable {
    struct Columns: Codable, Equatable, Sendable {
        var date: Int
        var valueDate: Int?
        var amount: Int?
        var debit: Int?
        var credit: Int?
        var sign: Int?
        var counterparty: [Int]?
        var payer: Int?
        var payee: Int?
        var text: [Int]?
        var kind: Int?
        var iban: Int?
        var accountIban: Int?
        var balance: Int?
        var currency: Int?
        var reference: Int?
        var status: Int?
        var fees: [Int]?
        var addAmounts: [Int]?
    }

    struct LabelledText: Codable, Equatable, Sendable {
        let labels: [String]
        let counterparty: [String]
        let text: [String]
    }

    var version = 1
    var name: String?
    var profile: String?
    var separator: String
    var header: [String]
    var columnCount: Int?
    var dateFormat: String
    var numberFormat: String
    var columns: Columns
    var skipStatus: [String]?
    var keepStatus: [String]?
    var invertSign: Bool?
    var labelledText: LabelledText?
    var currency: String?
    var idStyle: String?
    // The engine's own notes about a confirmed reading. The app keeps and hands them back as they came.
    /// The number format the payments' ids are made with, when the amounts are read in another one.
    var idNumberFormat: String? = nil
    /// How `1,200` is read, once the person confirmed it.
    var commaGrouping: String? = nil
    /// The currency column of a single amount column, by the amount column's index.
    var currencyByAmount: [String: Int]? = nil
    /// The person picked the currency column among several.
    var currencyColumnConfirmed: Bool? = nil
}

/// What the layout guesser saw in one column (`ColumnInfo`).
nonisolated struct ColumnInfo: Codable, Equatable, Sendable {
    let index: Int
    let header: String
    /// "date", "amount", "iban", "sign", "currency", "text", "number" or "empty".
    let kind: String
    let samples: [String]
    var dateFormat: String?
}

/// An unknown CSV's guessed layout (`LayoutGuess`), for the person to confirm or change.
nonisolated struct LayoutGuess: Codable, Equatable, Sendable {
    var layout: CsvLayout?
    let confidence: Double
    let unsure: [String]
    let missing: [String]
    let separator: String
    let header: [String]
    let headerRow: Int
    let columns: [ColumnInfo]
    let preview: [BankTxn]
    /// Of the whole file, not only the preview; only with `ReaderOptions`.
    var currencyCheck: CurrencyCheck? = nil
    /// The format the file's amounts show, for a layout the person builds by hand; only without a `layout`, and only with
    /// `ReaderOptions`.
    var numberFormat: String? = nil
}

/// What a reading changes in the guessed layout (`ReadingReason`). `other` stands for a reason a newer engine might add,
/// so an unknown word never breaks the whole answer.
nonisolated enum ReadingReason: String, Codable, Equatable, Sendable, CaseIterable {
    /// Day and month the other way round (03/04 is 3 April or 4 March).
    case dateFormat
    /// Money out and money in the other way round (or read from two columns).
    case debitCredit
    /// Another amount column is the payment's amount.
    case amount
    /// A column of S/H, Soll/Haben, Lastschrift/Gutschrift marks says which way the money went.
    case sign
    /// Every amount the other way round (cards that list purchases as positive amounts).
    case invertSign
    /// The other party and the payment text the other way round.
    case counterpartyText
    /// Another text column is the other party.
    case counterparty
    /// The booking date and the value date the other way round.
    case valueDate
    /// Another column says the payment's currency.
    case currency
    /// The same amounts in another number format (1,200 is 1200 or 1.2).
    case numberFormat
    case other

    init(from decoder: Decoder) throws {
        self = ReadingReason(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
    }
}

/// One way of reading an unknown CSV (`FileReading`): a complete layout, ready to save, and the first payments it reads
/// (at most 5). `reason` is nil for the engine's own guess, which comes first whenever it reads the file.
nonisolated struct FileReading: Codable, Equatable, Sendable {
    let reason: ReadingReason?
    let layout: CsvLayout
    let preview: [BankTxn]
    /// Of the whole file, not only the preview; only with `ReaderOptions`.
    var currencyCheck: CurrencyCheck? = nil
}

/// `shareableLayout`'s answer: the layout as it may be sent (without `name` and `profile`), or why it may not
/// (`iban`, `email`, `date`, `amount`, `digits`, `tooLong`, `tooWide`, `tooLarge`, `unrecognisedHeader`, `invalid`).
nonisolated enum ShareCheck: Decodable, Equatable, Sendable {
    case shareable(CsvLayout)
    case notShareable(reason: String)

    private enum CodingKeys: String, CodingKey { case ok, layout, reason }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if try container.decode(Bool.self, forKey: .ok) {
            self = .shareable(try container.decode(CsvLayout.self, forKey: .layout))
        } else {
            self = .notShareable(reason: try container.decodeIfPresent(String.self, forKey: .reason) ?? "invalid")
        }
    }
}

// MARK: - sorting (aresium/src/engine/sorting)

/// learned merchants; the account, its IBAN, the other party's IBAN, the signed amount and the date for the
/// own-transfer rules; the original row for PayPal's funding rows.
nonisolated struct SortingPayment: Codable, Equatable, Sendable {
    var counterparty: String?
    var description: String
    /// "bank" or "paypal".
    var source: String
    var account: String
    /// The account's own IBAN, when the file named it.
    var accountIban: String?
    var counterpartyIban: String?
    /// Negative = money out.
    var amount: Double
    var currency: String
    /// `YYYY-MM-DD`.
    var date: String
    var raw: JSONValue?
    /// The export's own id (PayPal's transaction code): links a PayPal purchase with its currency-conversion rows,
    /// which the own-transfer rules then leave out as the dashboard does.
    var externalId: String? = nil
    var id: String? = nil
    var categorySource: CategorySource? = nil
    var paysBack: [PaymentLink]? = nil
    /// The home currency when the payment was imported: with GBP or USD the engine also knows shops from there.
    var homeAtImport: String? = nil
}

/// One name job: the full payment/receipt inputs and the bank lines checked on their own.
nonisolated struct NameKeyInput: Encodable {
    let payments: [SortingPayment]
    let lines: [SortingPayment]
}

nonisolated struct NameKeys: Decodable {
    let keys: [String]
    let lineKeys: [String]
    /// The engine's cardMerchant(line) is non-null: the line describes a particular card payment.
    let cardLines: [Bool]
}

/// One payment's category from `sortPayments`, and the layer that chose it ("structural", "learned", "starter"), or
/// none.
nonisolated struct SortResult: Codable, Equatable, Sendable {
    let categoryId: String?
    let source: String?
}

/// One stored payment for `buildDashboardSource` (`SourcePayment`).
nonisolated struct SourcePayment: Codable, Equatable, Sendable {
    let id: String
    let externalId: String
    /// Stable ledger account identity; never a display name or import sequence.
    var accountId: String? = nil
    /// Genuine bank order only. Existing imports do not store it, so phone mode omits it.
    var statementOrder: Int? = nil
    /// `YYYY-MM-DD`.
    let date: String
    let amount: Double
    let currency: String
    var balance: Double?
    let description: String
    var counterparty: String?
    var city: String?
    var raw: JSONValue?
    /// The category's name on the person's list, or nil while it has none ("Uncategorised" in the dashboard).
    var category: String?
    var tags: [String]
    var paysBack: [PaymentLink]? = nil
    var categorySource: CategorySource? = nil
}

/// A category on the person's list, with its look (`SourceCategory`).
nonisolated struct SourceCategory: Codable, Equatable, Sendable {
    let name: String
    let icon: String
    let color: String
    let excludeFromTotals: Bool
    var side: String? = nil
    var otherSide: Bool? = nil
    var id: String? = nil
}

nonisolated struct DashboardSourceInput: Codable, Equatable, Sendable {
    let transactions: [SourcePayment]
    let categories: [SourceCategory]
    /// Today, `YYYY-MM-DD`: the current month counts up to this day.
    let today: String
    var receipts: [SourceReceipt]? = nil
    var subtractPaybacks: Bool? = nil
    var phoneLedger: EnginePhoneLedger? = nil
    /// The currency the dashboard counts in, one of `homeCurrencies()`; euros when left out.
    var homeCurrency: String? = nil
    var cardPurchasesPaidFrom: String? = nil
}

nonisolated struct EngineImportSpan: Codable, Equatable, Sendable {
    let accountId: String
    let source: String
    let firstDay: String
    let lastDay: String
    let isIncluded: Bool
}

nonisolated struct EnginePhoneCoverage: Codable, Equatable, Sendable {
    let today: String
    let importSpans: [EngineImportSpan]
}

nonisolated struct EnginePhoneLedger: Codable, Equatable, Sendable {
    struct Account: Codable, Equatable, Sendable {
        let id: String
        let typedBalance: TypedBalance?
    }

    struct Observation: Codable, Hashable, Sendable {
        let accountId: String
        let paymentId: String
        let day: String
        let cents: Int
    }

    struct Break: Codable, Equatable, Sendable {
        enum Reason: String, Codable, Sendable { case leftOutBooking, deletedBooking, leftOutBalance, unreliableStatement }
        let accountId: String
        let firstDay: String
        let lastDay: String
        let reason: Reason
    }

    let importSpans: [EngineImportSpan]
    let excludedPaymentIds: [String]
    let transferContext: [SortingPayment]
    let accounts: [Account]
    let balanceObservations: [Observation]
    let balanceBreaks: [Break]
}

/// Card or cash.
nonisolated enum ReceiptMethod: String, Codable, Equatable, Sendable, CaseIterable {
    case card, cash
}

/// `readReceipt`'s answer: what the engine made of Vision's text. A value not found is nil; `sure` says which came
/// from the register's code or a clear line (the check window asks the others first).
nonisolated struct ReceiptReading: Codable, Equatable, Sendable {
    struct Sure: Codable, Equatable, Sendable {
        var shop: Bool
        var date: Bool
        var total: Bool
        var method: Bool
    }
    /// Where a receipt's currency came from; `unknown` stands for a word a newer engine might add.
    enum CurrencySource: String, Codable, Equatable, Sendable, ReadLeniently {
        /// Written as a code or word, as a sign, or concluded from other print on the receipt.
        case stated, symbol, inferred
        /// The receipt names none, so it is the assumed one.
        case assumed
        /// The receipt names several, or a sign several currencies share.
        case ambiguous
        case unknown

        init(from decoder: Decoder) throws {
            self = CurrencySource(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
        }
    }
    var shop: String?
    /// The shop list's category id for the shop ("groceries"), when the list knows it.
    var categoryId: String?
    /// `YYYY-MM-DD` and `HH:MM`.
    var date: String?
    var time: String?
    var total: Double?
    /// ISO 4217; the assumed one when the receipt names none (without one "EUR"); nil while it is open, as for an
    /// undecided "kr".
    var currency: String?
    var method: ReceiptMethod?
    var language: String?
    /// "code" (the register's QR code was read) or "text".
    var from: String
    /// The receipt's lines, top to bottom (look-alike letters made Latin): kept instead of a photo.
    var rows: [String]
    var sure: Sure
    /// Only with an assumed currency. `sure.total` is about the amount, not its currency.
    var currencySource: CurrencySource? = nil

    /// Nothing read: the check window's empty fields, in the currency the engine would have assumed.
    static func nothing(in home: HomeCurrency) -> ReceiptReading {
        ReceiptReading(currency: home.code, from: "text", rows: [],
                       sure: Sure(shop: false, date: false, total: false, method: false))
    }
}

/// `matchReceipt`'s receipt: its day, total, currency and shop.
nonisolated struct MatchReceipt: Codable, Equatable, Sendable {
    let date: String
    let total: Double
    var currency: String?
    var shop: String?
}

/// `matchReceipt`'s payments: the stored ones (negative = money out).
nonisolated struct MatchPayment: Codable, Equatable, Sendable {
    let id: String
    let date: String
    let amount: Double
    var currency: String?
    var counterparty: String?
    var description: String?
}

/// A payment the person is asked about ("Is this the same payment?"), and why.
nonisolated struct ReceiptCandidate: Codable, Equatable, Sendable {
    enum Why: String, Codable, Equatable, Sendable {
        /// One of two or more payments with the receipt's exact amount.
        case severalSame
        /// The same shop with a bank amount larger by up to 200 (cash back, a tip) or smaller by less than 2 %.
        case amountDiffers
        /// The receipt is in another currency than the payment.
        case otherCurrency
    }
    let id: String
    let why: Why
    /// Days from the receipt to the booking (0–7).
    let days: Int
    /// Bank amount minus the receipt's total (positive: the bank took more); nil for another currency.
    let difference: Double?
}

/// `matchReceipt`'s answer: the one payment to join without asking, or the ones to ask about (best first, at most 5).
nonisolated struct ReceiptMatch: Codable, Equatable, Sendable {
    let exact: String?
    let candidates: [ReceiptCandidate]

    static let none = ReceiptMatch(exact: nil, candidates: [])
}

/// A stored receipt for `buildDashboardSource` (`SourceReceipt`): a cash receipt in another currency comes with its
/// home amount as its total, in the home currency.
nonisolated struct SourceReceipt: Codable, Equatable, Sendable {
    let id: String
    let date: String
    let total: Double
    let currency: String
    let method: ReceiptMethod
    /// The category's name on the person's list, or nil.
    var category: String?
    var shop: String?
    var paymentId: String?
    var direction: ReceiptDirection? = nil
    /// "receipt" (default) or "manual": for the Cash page's words.
    var kind: ReceiptKind? = nil
    /// Cash out: the withdrawal's payment id or the received entry's id it was paid from; nil: automatic.
    var paidFrom: String? = nil
}
