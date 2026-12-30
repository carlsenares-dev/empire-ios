import Foundation

nonisolated struct LedgerExport: Codable, Equatable, Sendable {
    static let currentSchema = 16
    /// The versions `decode` reads.
    static let readableSchemas = 1...currentSchema
    static let appName = "Aresium"
    static let openBreakStart = "1900-01-01"

    var app = Self.appName
    var schema = Self.currentSchema
    /// The day it was made, `YYYY-MM-DD`.
    var exported: String
    var accounts: [LedgerAccount]
    var payments: [LedgerPayment]
    var categories: [ChosenCategory]
    var learned: [LearnedRule]
    var layouts: [CsvLayout]
    /// Schema 2: the receipts (none in a version 1 file).
    var receipts: [LedgerReceipt] = []
    /// Schema 3: the shop names the person corrected (none in older files).
    var shopNames: [ShopNameCorrection] = []

    /// Schema 4: names for bank merchants.
    var nameRules: [PaymentNameRule] = []
    /// Schema 8: the series taken out of fixed costs / regular income.
    var fixedCostMarks: [FixedCostMark] = []
    /// Schema 11: the files and earlier imports the payments belong to.
    var imports: [LedgerImport] = []
    var deletionGaps: [DeletionGap] = []
    /// Schema 13: what the store adds up in (ISO 4217); nil while nothing has decided it. Older files are in euros.
    var homeCurrency: String?

    init(schema: Int = Self.currentSchema, exported: String, accounts: [LedgerAccount], payments: [LedgerPayment], categories: [ChosenCategory],
         learned: [LearnedRule], layouts: [CsvLayout], receipts: [LedgerReceipt] = [],
         shopNames: [ShopNameCorrection] = [], nameRules: [PaymentNameRule] = [], fixedCostMarks: [FixedCostMark] = [],
         imports: [LedgerImport] = [], deletionGaps: [DeletionGap] = [], homeCurrency: String? = nil) {
        self.schema = schema
        self.exported = exported
        self.accounts = accounts
        self.payments = payments
        self.categories = categories
        self.learned = learned
        self.layouts = layouts
        self.receipts = receipts
        self.shopNames = shopNames
        self.nameRules = nameRules
        self.fixedCostMarks = fixedCostMarks
        self.imports = imports
        self.deletionGaps = deletionGaps
        self.homeCurrency = homeCurrency
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        app = try container.decode(String.self, forKey: .app)
        schema = try container.decode(Int.self, forKey: .schema)
        if schema < 13 {
            // An older file never has these fields, not even empty. The older formats' decoders would drop them unseen.
            let rows = try (container.decodeIfPresent([Schema13Fields].self, forKey: .payments) ?? [])
                + (container.decodeIfPresent([Schema13Fields].self, forKey: .receipts) ?? [])
                + (container.decodeIfPresent([Schema13Fields].self, forKey: .imports) ?? [])
            guard !container.contains(.homeCurrency), !rows.contains(where: \.isThere)
            else { throw LedgerError.invalidExport("schema 13 fields in schema \(schema)") }
        }
        if schema < 14 {
            let imports = try container.decodeIfPresent([Schema14Fields].self, forKey: .imports) ?? []
            guard !imports.contains(where: \.isThere) else { throw LedgerError.invalidExport("schema 14 fields in schema \(schema)") }
        }
        exported = try container.decode(String.self, forKey: .exported)
        accounts = try container.decode([LedgerAccount].self, forKey: .accounts)
        payments = try container.decode([LedgerPayment].self, forKey: .payments)
        categories = try container.decode([ChosenCategory].self, forKey: .categories)
        learned = try container.decode([LearnedRule].self, forKey: .learned)
        layouts = try container.decode([CsvLayout].self, forKey: .layouts)
        receipts = try container.decodeIfPresent([LedgerReceipt].self, forKey: .receipts) ?? []
        shopNames = try container.decodeIfPresent([ShopNameCorrection].self, forKey: .shopNames) ?? []
        nameRules = try container.decodeIfPresent([PaymentNameRule].self, forKey: .nameRules) ?? []
        fixedCostMarks = try container.decodeIfPresent([FixedCostMark].self, forKey: .fixedCostMarks) ?? []
        if schema >= 12 {
            imports = try container.decode([LedgerImport].self, forKey: .imports)
        } else {
            let legacy = schema == 11
                ? try container.decode([LegacyImport].self, forKey: .imports)
                : try container.decodeIfPresent([LegacyImport].self, forKey: .imports) ?? []
            imports = legacy.map(\.value)
        }
        deletionGaps = try container.decodeIfPresent([DeletionGap].self, forKey: .deletionGaps) ?? []
        homeCurrency = try container.decodeIfPresent(String.self, forKey: .homeCurrency)
    }

    /// Whether a payment, receipt or import has a field schema 13 added, whatever its value.
    private struct Schema13Fields: Decodable {
        let isThere: Bool

        private enum CodingKeys: CodingKey {
            case homeAtImport, homeAmountCurrency, balanceBreaks
            case tables, keptOtherCurrency, sameDayOtherCurrency, changedAmount, newOnImportedDays
        }

        init(from decoder: Decoder) throws {
            isThere = try !decoder.container(keyedBy: CodingKeys.self).allKeys.isEmpty
        }
    }

    /// The same for what schema 14 added to an import.
    private struct Schema14Fields: Decodable {
        let isThere: Bool

        private enum CodingKeys: CodingKey { case fileAccount, leftOutPayments }

        init(from decoder: Decoder) throws {
            isThere = try !decoder.container(keyedBy: CodingKeys.self).allKeys.isEmpty
        }
    }

    private struct LegacyImport: Decodable {
        let id: UUID
        let account: String
        let fileName: String?
        let importedAt: Date
        let earlier: Bool
        let newCount: Int
        let alreadyCount: Int
        let markedCount: Int

        var value: LedgerImport {
            LedgerImport(id: id, account: account, fileName: fileName, importedAt: importedAt, earlier: earlier,
                         newCount: newCount, alreadyCount: alreadyCount, markedCount: markedCount)
        }
    }

    var fileName: String { "Aresium-\(exported).json" }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var value = encoder.singleValueContainer()
            if encoder.codingPath.last?.stringValue == "importedAt" {
                // Keep subsecond order for files selected together, at the exact precision of Date.
                try value.encode(date.timeIntervalSinceReferenceDate)
            } else {
                try value.encode(date.ISO8601Format())
            }
        }
        return try encoder.encode(self)
    }

    /// Reads an export; anything that is not one is `invalidExport`, one with a schema above `currentSchema` (whose
    /// fields this version may not know) `newerExport`.
    static func decode(_ data: Data) throws -> LedgerExport {
        let export: LedgerExport
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer()
            if decoder.codingPath.last?.stringValue == "importedAt" {
                return Date(timeIntervalSinceReferenceDate: try value.decode(Double.self))
            }
            return try Date.ISO8601FormatStyle().parse(value.decode(String.self))
        }
        do { export = try decoder.decode(LedgerExport.self, from: data) }
        catch {
            if let start = try? decoder.decode(Start.self, from: data), start.isNewer { throw LedgerError.newerExport }
            throw LedgerError.invalidExport("not an export: \(error)")
        }
        if Start(app: export.app, schema: export.schema).isNewer { throw LedgerError.newerExport }
        guard export.app == appName else { throw LedgerError.invalidExport("app \(export.app)") }
        guard readableSchemas.contains(export.schema) else { throw LedgerError.invalidExport("schema \(export.schema)") }
        guard export.schema >= 2 || export.receipts.isEmpty else { throw LedgerError.invalidExport("receipts in schema 1") }
        guard export.schema >= 3 || (export.shopNames.isEmpty && !export.receipts.contains(where: \.usesSchema3))
        else { throw LedgerError.invalidExport("schema 3 fields in schema \(export.schema)") }
        guard export.schema >= 4 || (export.nameRules.isEmpty && !export.payments.contains { $0.ownName != nil })
        else { throw LedgerError.invalidExport("schema 4 fields in schema \(export.schema)") }
        guard export.schema >= 7 || !export.payments.contains(where: { !($0.paysBack ?? []).isEmpty })
        else { throw LedgerError.invalidExport("paybacks before schema 7") }
        guard export.schema >= 8 || export.fixedCostMarks.isEmpty else { throw LedgerError.invalidExport("fixed costs before schema 8") }
        try export.validateCategorySources()
        try export.validateImports()
        try export.validateCurrencies()
        return export
    }

    /// What says which file it is, readable whatever else a newer version writes.
    private struct Start: Decodable {
        let app: String
        let schema: Int
        var isNewer: Bool { app == LedgerExport.appName && schema > LedgerExport.currentSchema }
    }

    private func validateCategorySources() throws {
        guard schema >= 9 || (!payments.contains { $0.categorySource == .single }
            && !receipts.contains { $0.categorySource == .single })
        else { throw LedgerError.invalidExport("single category source before schema 9") }
        guard schema >= 15 || (!payments.contains { $0.categorySource == .left }
            && !receipts.contains { $0.categorySource == .left })
        else { throw LedgerError.invalidExport("left category source before schema 15") }
        guard schema >= 16 || !payments.contains(where: { $0.categorySource == .apart })
        else { throw LedgerError.invalidExport("apart category source before schema 16") }
        guard !payments.contains(where: { $0.categorySource == .apart && $0.source != "bank" }),
              !receipts.contains(where: { $0.categorySource == .apart })
        else { throw LedgerError.invalidExport("apart category source without a bank payment") }
    }

    /// Store days use the local time zone and the Gregorian calendar.
    static func day(_ date: Date, calendar: Calendar = .current) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
    }

    /// Checks that the export holds together before anything is written: ids and payment keys unique, every payment on
    /// one of its accounts, dates and amounts readable, categories known (a default or built-in one, or one's own on
    /// its list), sources known. Links of money paid back may add up to more than
    /// their payments (`Paybacks.validateStored`).
    func validate(catalog: CategoryCatalog) throws {
        try validateCategorySources()
        try validateImports()
        try validateCurrencies()
        func fail(_ reason: String) -> LedgerError { .invalidExport(reason) }
        let accountIDs = Set(accounts.map(\.id))
        guard accountIDs.count == accounts.count else { throw fail("duplicate account") }
        let chosenIDs = Set(categories.map(\.id))
        guard chosenIDs.count == categories.count else { throw fail("duplicate category") }
        let known = Set(catalog.defaults.map(\.id))
        for category in categories {
            if ChosenCategory.isCustom(category.id) {
                guard let name = category.name, !name.trimmingCharacters(in: .whitespaces).isEmpty else {
                    throw fail("custom category without a name")
                }
            } else if !known.contains(category.id) {
                throw fail("unknown category \(category.id)")
            }
        }
        let list = PhoneCategoryList(catalog: catalog, chosen: categories)
        for category in categories {
            if let name = category.name {
                guard schema >= 6 || ChosenCategory.isCustom(category.id) else { throw fail("default name before schema 6") }
                // A name from before its rules is kept as it is; `checkedName` is for typing one.
                if schema >= 13 {
                    guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { throw fail("category name") }
                } else if schema >= 6 {
                    guard (try? list.checkedName(name, excluding: category.id)) == name else { throw fail("category name") }
                }
            }
        }
        for category in categories where schema >= 5 {
            if ChosenCategory.isCustom(category.id) {
                guard category.side.flatMap(CategorySide.init(rawValue:)) != nil else { throw fail("category side") }
            } else {
                guard category.side == nil else { throw fail("default category side") }
            }
            guard catalog.category(category.id)?.kind != "transfer" || !category.otherSide
            else { throw fail("transfer other side") }
        }
        // Payments may be in a chosen category or one that is always there (Savings & investing needs no entry); learned
        // rules may also point at a default category that is not ticked now (they wait for it).
        let paymentCategories = chosenIDs.union(CategoryCatalog.alwaysThere)
        // Own transfers is never an extra category.
        let listedIDs = Set(list.listedIDs)
        let ruleCategories = paymentCategories.union(known)
        var ids = Set<String>(), keys = Set<String>()
        for payment in payments {
            guard ids.insert(payment.id).inserted, keys.insert(payment.key).inserted else { throw fail("duplicate payment") }
            guard accountIDs.contains(payment.account) else { throw fail("payment without its account") }
            guard ["bank", "paypal"].contains(payment.source), !payment.externalId.isEmpty else { throw fail("payment source") }
            guard Self.isDay(payment.bookingDate), payment.valueDate.map(Self.isDay) ?? true else { throw fail("payment date") }
            guard Self.isAmount(payment.amount), payment.balance.map(Self.isAmount) ?? true else { throw fail("payment amount") }
            if let category = payment.category {
                guard paymentCategories.contains(category) else { throw fail("payment category \(category)") }
            }
            guard payment.extraCategories.allSatisfy(listedIDs.contains) else { throw fail("payment extra category") }
            guard (payment.category == nil) == CategorySource.isUnsorted(payment.categorySource) else { throw fail("category source") }
        }
        guard schema >= 4 || (nameRules.isEmpty && !payments.contains { $0.ownName != nil })
        else { throw fail("names before schema 4") }
        for payment in payments {
            if let name = payment.ownName {
                guard PaymentNames.normalized(name) == name, !name.isEmpty else { throw fail("payment name") }
            }
        }
        var nameMerchants = Set<String>()
        for rule in nameRules {
            guard !rule.merchant.isEmpty, nameMerchants.insert(rule.merchant).inserted,
                  !rule.name.isEmpty, PaymentNames.normalized(rule.name) == rule.name
            else { throw fail("payment name rule") }
        }
        guard schema >= 8 || fixedCostMarks.isEmpty else { throw fail("fixed costs before schema 8") }
        var markIDs = Set<String>()
        for mark in fixedCostMarks {
            guard mark.key.hasPrefix("bank:") || ["merchant:", "own:"].contains(where: { mark.key.hasPrefix($0) && mark.key.count > $0.count }),
                  !mark.anchor.isEmpty, ids.contains(mark.anchor), markIDs.insert(mark.id).inserted
            else { throw fail("fixed cost mark") }
        }
        try Paybacks.validateStored(payments: payments, transferIDs: catalog.transferIDs, checkingTotals: false,
                                    currency: schema < 13 ? HomeCurrency.euro.code : nil)
        var merchants = Set<String>()
        for rule in learned {
            guard !rule.merchant.isEmpty, merchants.insert(rule.merchant).inserted, ruleCategories.contains(rule.category)
            else { throw fail("learned rule") }
        }
        var receiptIDs = Set<String>(), joined = Set<String>()
        // Cash can be paid from a withdrawal (a payment) or from cash received (an entry, possibly later in the file).
        let cashSources = ids.union(receipts.filter { $0.direction == .in }.map(\.id))
        for receipt in receipts {
            guard receiptIDs.insert(receipt.id).inserted else { throw fail("duplicate receipt") }
            guard Self.isDay(receipt.date) else { throw fail("receipt date") }
            guard Self.isAmount(receipt.total), receipt.totalValue > 0, receipt.euroAmount.map(Self.isAmount) ?? true
            else { throw fail("receipt amount") }
            guard Self.isCurrencyCode(receipt.currency) else { throw fail("receipt currency") }
            if let category = receipt.category {
                guard paymentCategories.contains(category) else { throw fail("receipt category \(category)") }
            }
            guard (receipt.category == nil) == CategorySource.isUnsorted(receipt.categorySource) else { throw fail("receipt category source") }
            if let payment = receipt.paymentID {
                guard receipt.method == .card, receipt.direction == .out, ids.contains(payment),
                      joined.insert(payment).inserted
                else { throw fail("receipt payment") }
            }
            // Money received is cash entered by hand; only cash going out is paid from somewhere.
            guard receipt.direction == .out || (receipt.method == .cash && receipt.paidFrom == nil)
            else { throw fail("receipt direction") }
            if let source = receipt.paidFrom {
                guard receipt.method == .cash, source != receipt.id, cashSources.contains(source)
                else { throw fail("receipt paid from") }
            }
        }
        var corrected = Set<String>()
        for correction in shopNames {
            guard !correction.read.isEmpty, ShopNames.key(correction.read) == correction.read,
                  !correction.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  corrected.insert(correction.read).inserted
            else { throw fail("shop name") }
        }
    }

    /// The rules of the fields schema 13 added, and that an older file is in euros.
    func validateCurrencies() throws {
        func fail(_ reason: String) -> LedgerError { .invalidExport(reason) }
        if schema < 13 {
            guard homeCurrency == nil, payments.allSatisfy({ $0.homeAtImport == nil }),
                  receipts.allSatisfy({ $0.homeAmountCurrency == nil }),
                  imports.allSatisfy({ $0.balanceBreaks == nil && $0.tables == nil && $0.resultCounts.isEmpty })
            else { throw fail("schema 13 fields in schema \(schema)") }
            guard accounts.allSatisfy({ $0.typedBalance.map { $0.currency == HomeCurrency.euro.code } ?? true })
            else { throw fail("typed balance currency before schema 13") }
            return
        }
        if let homeCurrency {
            guard Self.isHomeCode(homeCurrency) else { throw fail("home currency") }
        } else {
            guard payments.isEmpty, receipts.isEmpty, accounts.allSatisfy({ $0.typedBalance == nil })
            else { throw fail("amounts without a home currency") }
        }
        guard payments.allSatisfy({ $0.homeAtImport.map(Self.isHomeCode) ?? true }) else { throw fail("payment home currency") }
        guard receipts.allSatisfy({ $0.homeAmountCurrency.map(Self.isCurrencyCode) ?? true })
        else { throw fail("receipt home amount currency") }
        guard imports.allSatisfy({ $0.resultCounts.allSatisfy { $0 >= 0 } }) else { throw fail("import result") }
        for window in imports.flatMap({ $0.balanceBreaks ?? [] }) {
            // The euro's days are the record's own two: a window of its own would not be counted.
            guard Self.isCurrencyCode(window.currency), window.currency != HomeCurrency.euro.code,
                  Self.isDay(window.firstDay), Self.isDay(window.lastDay), window.firstDay <= window.lastDay
            else { throw fail("currency break") }
        }
    }

    /// A home currency's code exactly as it is stored.
    private static func isHomeCode(_ code: String) -> Bool { HomeCurrency(code)?.code == code }

    /// Three capital letters.
    static func isCurrencyCode(_ code: String) -> Bool {
        code.count == 3 && code.allSatisfy { $0.isASCII && $0.isUppercase }
    }

    func validateImports() throws {
        if schema < 12 {
            guard deletionGaps.isEmpty, accounts.allSatisfy({ $0.typedBalance == nil }),
                  payments.allSatisfy({ $0.balanceEvidence == nil })
            else { throw LedgerError.invalidExport("balance evidence before schema 12") }
        }
        for account in accounts { try account.typedBalance?.validate() }
        for gap in deletionGaps {
            guard !gap.account.isEmpty, !gap.currency.isEmpty, Self.isDay(gap.firstDay),
                  Self.isDay(gap.lastDay), gap.firstDay <= gap.lastDay
            else { throw LedgerError.invalidExport("deletion gap") }
        }
        if schema < 11 {
            guard imports.isEmpty, payments.allSatisfy({
                ($0.importIDs ?? []).isEmpty && ($0.keyImports ?? [:]).isEmpty && ($0.checkAgainst ?? []).isEmpty
                    && $0.bankBalance == nil && $0.primaryKey == nil
            }) else { throw LedgerError.invalidExport("import history before schema 11") }
            return
        }
        guard schema >= 14 || imports.allSatisfy({ $0.fileAccount == nil && $0.leftOutPayments == nil })
        else { throw LedgerError.invalidExport("schema 14 fields in schema \(schema)") }
        let accountIDs = Set(accounts.map(\.id))
        var byImport: [UUID: LedgerImport] = [:]
        var earlierAccounts = Set<String>()
        for record in imports {
            guard byImport.updateValue(record, forKey: record.id) == nil,
                  accountIDs.contains(record.account), record.newCount >= 0, record.alreadyCount >= 0,
                  record.markedCount >= 0, record.markedCount <= record.newCount,
                  record.earlier ? (record.fileName == nil && earlierAccounts.insert(record.account).inserted)
                                 : (record.fileName?.isEmpty == false)
            else { throw LedgerError.invalidExport("import record") }
            if let count = record.skippedBookedCount, count < 0 {
                throw LedgerError.invalidExport("skipped booking count")
            }
            // The accounts and payments named here may be gone.
            guard record.fileAccount?.isEmpty != true,
                  (record.leftOutPayments ?? []).allSatisfy({ !$0.payments.isEmpty && !$0.payments.contains("") && !$0.account.isEmpty })
            else { throw LedgerError.invalidExport("import source") }
            if record.balanceBreakFirstDay != nil || record.balanceBreakLastDay != nil {
                guard let first = record.balanceBreakFirstDay, let last = record.balanceBreakLastDay,
                      Self.isDay(first), Self.isDay(last), first <= last
                else { throw LedgerError.invalidExport("statement balance break") }
            }
        }
        let byPayment = Dictionary(payments.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var keys = Set<String>()
        for payment in payments {
            guard let keyImports = payment.keyImports, keyImports[payment.key] != nil
            else { throw LedgerError.invalidExport("payment primary key provenance") }
            if let balance = payment.bankBalance, !Self.isAmount(balance) || balance != payment.balance {
                throw LedgerError.invalidExport("payment bank balance")
            }
            let prefix = LedgerPayment.key(account: payment.account, source: payment.source, externalId: "")
            var union = Set<UUID>()
            for (key, imports) in keyImports {
                guard key.hasPrefix(prefix), key.count > prefix.count, keys.insert(key).inserted
                else { throw LedgerError.invalidExport("payment key") }
                guard !imports.isEmpty,
                      imports.allSatisfy({ byImport[$0]?.account == payment.account && union.insert($0).inserted })
                else { throw LedgerError.invalidExport("payment key provenance") }
            }
            guard let memberships = payment.importIDs, memberships.count == union.count, Set(memberships) == union
            else { throw LedgerError.invalidExport("payment import membership") }
            for evidence in payment.balanceEvidence ?? [] {
                let suppliers = Set(evidence.suppliers)
                guard !suppliers.isEmpty, suppliers.count == evidence.suppliers.count, suppliers.isSubset(of: union),
                      payment.source == "bank", (-9_007_199_254_740_991...9_007_199_254_740_991).contains(evidence.cents)
                else { throw LedgerError.invalidExport("balance provenance") }
            }
            let candidates = payment.checkAgainst ?? []
            guard !candidates.isEmpty else { continue }
            guard payment.source == "bank", Set(candidates).count == candidates.count,
                  let group = BankBookingGroup(day: payment.bookingDate, amount: payment.amount, currency: payment.currency,
                                               rounding: .hundredths)
            else { throw LedgerError.invalidExport("payment check") }
            for id in candidates {
                guard let candidate = byPayment[id], candidate.id != payment.id, candidate.source == "bank",
                      candidate.account == payment.account,
                      BankBookingGroup(day: candidate.bookingDate, amount: candidate.amount, currency: candidate.currency,
                                       rounding: .hundredths) == group
                else { throw LedgerError.invalidExport("payment check candidate") }
            }
        }
    }

    /// `YYYY-MM-DD`, a real calendar day.
    static func isDay(_ value: String) -> Bool {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard value.count == 10, value.utf8.allSatisfy({ $0 == 45 || (48...57).contains($0) }), parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), year > 0, let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), day >= 1 else { return false }
        let leap = year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
        let days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return day <= days[month - 1]
    }

    static func isAmount(_ value: String) -> Bool {
        value.wholeMatch(of: /-?\d+(\.\d+)?/) != nil
    }
}
