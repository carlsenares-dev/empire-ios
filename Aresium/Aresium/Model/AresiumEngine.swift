import Foundation
import JavaScriptCore

/// Why the engine could not answer.
nonisolated enum EngineError: LocalizedError, Equatable {
    /// The bundle is not in the app (a build without `Engine/aresium-engine.js`), or it is another version than the app
    /// was built for.
    case missingBundle
    /// A bank file the readers refused, with the engine's code (`empty`, `noTable`, `headerMismatch`, `camt`, `mt940`,
    /// `zip`, `amountLimit`, `unknown`, …) and, for some, what in the file it refused; `ImportWording` words it for the
    /// person.
    case bankFile(code: String, message: String, details: RefusalDetails? = nil)
    /// Any other JavaScript exception, with its message.
    case javascript(String)
    /// The engine answered something the app cannot read.
    case invalidAnswer(String)

    var errorDescription: String? { description(language: .current) }

    func description(language: AppLanguage) -> String {
        switch self {
        case .missingBundle: language.string("Aresium’s engine is missing from the app.")
        case let .bankFile(code, _, details): ImportWording.bankFileProblem(code, details: details, language: language)
        case .javascript, .invalidAnswer: language.string("Aresium’s engine could not do this.")
        }
    }
}

actor AresiumEngine {
    /// The engine version these types and calls belong to: moved together with `Engine/engine-version.txt`.
    static let expectedVersion = "0.2.0"

    private let context: JSContext
    private var cachedCatalog: CategoryCatalog?

    /// The bundle shipped in the app (`Engine/aresium-engine.js`, copied flat into the app's resources).
    nonisolated static func bundledScriptURL(in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: "aresium-engine", withExtension: "js")
    }

    /// The engine from the app's own bundle, in the version the app expects.
    static func bundled(in bundle: Bundle = .main) throws -> AresiumEngine {
        guard let url = bundledScriptURL(in: bundle) else { throw EngineError.missingBundle }
        return try AresiumEngine(script: String(contentsOf: url, encoding: .utf8), version: expectedVersion)
    }

    /// Phone mode creates the VM away from the UI run loop as well as calling it off main. JavaScriptCore schedules
    /// incremental sweep timers on the run loop where its context is created; creating it on main brings GC back
    /// there after a sort, even though the engine call itself runs on this actor.
    @concurrent
    nonisolated static func bundledForPhone(in bundle: Bundle = .main) async throws -> AresiumEngine {
        let engine = try PickerTiming.measure("engine.initialize") { try bundled(in: bundle) }
        let places = try await PackedLocalPlaces.bundled(in: bundle)
        try await engine.setLocalPlaces(places)
        return engine
    }

    init(script: String) throws { try self.init(script: script, version: nil) }

    /// `version`: the one the script must say it is; nil takes any.
    private init(script: String, version: String?) throws {
        guard let context = JSContext() else { throw EngineError.javascript("JavaScriptCore could not start") }
        context.name = "Aresium engine"
        self.context = context
        try Self.evaluate(script, in: context)
        guard context.objectForKeyedSubscript("AresiumEngine")?.isObject == true else {
            throw EngineError.invalidAnswer("The bundle did not define AresiumEngine")
        }
        if let version, context.evaluateScript("AresiumEngine.version")?.toString() != version {
            throw EngineError.missingBundle
        }
        try Self.evaluate(Self.bridge, in: context)
    }

    /// Opening an old store is synchronous, before the ledger can be read. Use the engine's own no-side rule,
    /// including its receipt, cash and currency counting, in a temporary VM used only for this migration.
    nonisolated static func legacyCategoryKinds(
        input: (CategoryCatalog) throws -> DashboardSourceInput
    ) throws -> [String: String] {
        guard let url = bundledScriptURL(), let context = JSContext() else { throw EngineError.missingBundle }
        try evaluate(String(contentsOf: url, encoding: .utf8), in: context)
        try evaluate(bridge, in: context)
        guard let catalogJSON = context.objectForKeyedSubscript("__aresiumCall")?
            .call(withArguments: ["catalog", "{}"])?.toString() else { throw EngineError.invalidAnswer("catalog") }
        let catalog = try JSONDecoder().decode(Envelope<CategoryCatalog>.self, from: Data(catalogJSON.utf8))
        guard let catalog = catalog.ok else { throw EngineError.invalidAnswer("catalog") }
        let source = try input(catalog)
        let json = String(decoding: try JSONEncoder().encode(source), as: UTF8.self)
        let call = context.evaluateScript("(json) => JSON.stringify(AresiumEngine.buildDashboardSource(JSON.parse(json)).categories)")
        guard let result = call?.call(withArguments: [json])?.toString(), context.exception == nil else {
            throw EngineError.invalidAnswer("legacy category sides")
        }
        struct Kind: Decodable { let name: String; let kind: String }
        let kinds = try JSONDecoder().decode([Kind].self, from: Data(result.utf8))
        return Dictionary(kinds.map { ($0.name, $0.kind) }, uniquingKeysWith: { first, _ in first })
    }

    func setLocalPlaces(_ places: PackedLocalPlaces?) throws {
        let ctx = context.jsGlobalContextRef!
        var exception: JSValueRef?
        let argument: JSValueRef
        if let places {
            let owner = Unmanaged.passRetained(places).toOpaque()
            let buffer = JSObjectMakeArrayBufferWithBytesNoCopy(ctx, places.bytes, places.count, { _, owner in
                if let owner { Unmanaged<PackedLocalPlaces>.fromOpaque(owner).release() }
            }, owner, &exception)
            guard let buffer, exception == nil else {
                if exception == nil { Unmanaged<PackedLocalPlaces>.fromOpaque(owner).release() }
                throw EngineError.javascript("The local places bytes could not be handed to the engine")
            }
            argument = buffer
        } else {
            argument = JSValueMakeNull(ctx)
        }
        JSValueProtect(ctx, argument)
        defer { JSValueUnprotect(ctx, argument) }
        guard let engine = context.objectForKeyedSubscript("AresiumEngine"),
              let function = engine.forProperty("setLocalPlaces") else {
            throw EngineError.invalidAnswer("setLocalPlaces is missing")
        }
        var arguments: [JSValueRef?] = [argument]
        JSObjectCallAsFunction(ctx, JSValueToObject(ctx, function.jsValueRef, &exception),
                               JSValueToObject(ctx, engine.jsValueRef, &exception), 1, &arguments, &exception)
        if let exception {
            throw EngineError.javascript(JSValue(jsValueRef: exception, in: context).toString() ?? "setLocalPlaces failed")
        }
    }

    // MARK: typed calls

    /// The default categories, the built-ins and their looks (`DEFAULT_CATEGORIES`, `BUILT_IN_CATEGORIES`,
    /// `CATEGORY_LOOK`, `CUSTOM_CATEGORY_LOOK`). Read once.
    func catalog() throws -> CategoryCatalog {
        if let cachedCatalog { return cachedCatalog }
        let catalog = try call("catalog", Empty(), as: CategoryCatalog.self)
        cachedCatalog = catalog
        return catalog
    }

    /// `readBankFile`: decodes the bytes (UTF-8, Windows-1252, UTF-16), finds the format and reads it. `layouts` are the
    /// layouts the person confirmed before. With `options` the payments and the file say what is known about their
    /// currency (`currencyEvidence`, `currencyCheck`), and the file names its tables and what is odd about it.
    func readBankFile(_ bytes: Data, layouts: [CsvLayout], options: ReaderOptions? = nil) throws -> BankFile {
        try readFile("__aresiumReadBankFile", bytes, layouts, options)
    }

    func read(_ bytes: Data, with layout: CsvLayout, options: ReaderOptions? = nil) throws -> BankFile {
        try readFile("__aresiumReadWithLayout", bytes, layout, options)
    }

    /// `readingsOfUnknownFile`: the ways an unknown CSV can be read, best first (at most 4, each with its first
    /// payments), for "Does this look right?". Empty when the file is not an unknown CSV or nothing reads it (then the
    /// person picks the columns). `layouts` are the layouts the person confirmed before.
    func readings(_ bytes: Data, layouts: [CsvLayout], options: ReaderOptions? = nil) throws -> [FileReading] {
        try readFile("__aresiumReadings", bytes, layouts, options)
    }

    /// The engine reads a file differently as soon as it gets any options, even empty ones, so without a currency it
    /// gets no such argument at all.
    private func readFile<Output: Decodable>(_ function: String, _ bytes: Data, _ layouts: some Encodable,
                                             _ options: ReaderOptions?) throws -> Output {
        var arguments: [Any] = [try uint8Array(bytes), try json(layouts)]
        if let options, options != ReaderOptions() { arguments.append(try json(options)) }
        return try answer(context.objectForKeyedSubscript(function)?.call(withArguments: arguments), as: Output.self)
    }

    /// `HOME_CURRENCIES`: the currencies a dashboard can count in, each with its decimals (0 or 2).
    func homeCurrencies() throws -> [String: Int] {
        try call("homeCurrencies", Empty(), as: [String: Int].self)
    }

    /// `shareableLayout`: a confirmed layout as it may be sent to us (the format only), or why it may not.
    func shareableLayout(_ layout: CsvLayout) throws -> ShareCheck {
        try call("shareableLayout", layout, as: ShareCheck.self)
    }

    /// `isPaypalShortLayout`: whether these headings are one of PayPal's short downloads, which the readers refuse with
    /// options.
    func isPaypalShortLayout(_ header: [String]) throws -> Bool {
        try call("isPaypalShortLayout", header, as: Bool.self)
    }

    /// Whether a text a person typed (a bank's name) looks like personal data, by the engine's own rule (`looksPersonal`

    /// `amount`, `digits`), or nil. Being longer than a column's name may be (`tooLong`) does not count here.
    func personalData(in text: String) throws -> String? {
        try call("personalData", text, as: PersonalCheck.self).reason
    }

    /// `sortPayments` over all of the person's payments (the own-transfer rules look across them): one result per
    /// payment, in order. `categories` are the ids the person may be sorted into. Phone callers opt into the
    /// separately installed local list; other callers omit the option entirely.
    func sortPayments(_ payments: [SortingPayment], categories: [String],
                      learned: [String: String], localPlaces: Bool = false,
                      phoneCoverage: EnginePhoneCoverage? = nil) throws -> [SortResult] {
        let input = SortInput(payments: payments, categories: categories.map { CategoryID(id: $0) }, learned: learned,
                              localPlaces: localPlaces ? true : nil, phoneCoverage: phoneCoverage)
        let results = try call("sortPayments", input, as: [SortResult].self)
        guard results.count == payments.count else { throw EngineError.invalidAnswer("sortPayments: wrong count") }
        return results
    }

    /// The bank's debits to PayPal on the days its file covers. No counterpart is needed.
    func paypalTopUps(_ payments: [SortingPayment], phoneCoverage: EnginePhoneCoverage) throws -> [Bool] {
        let input = PaypalInput(payments: payments, phoneCoverage: phoneCoverage)
        let covered = try call("paypalTopUps", input, as: [Bool].self)
        guard covered.count == payments.count else { throw EngineError.invalidAnswer("paypalTopUps: wrong count") }
        return covered
    }

    /// For each bank debit on the days PayPal's file covers, whether the file has a row of its amount near that day. The
    /// matcher checks the coverage itself and lets all admitted payments compete for the rows. Other payments get no answer.
    func paypalMatches(_ payments: [SortingPayment], phoneCoverage: EnginePhoneCoverage) throws -> [String: Bool] {
        let input = PaypalInput(payments: payments, phoneCoverage: phoneCoverage)
        let matches = try call("paypalTopUpMatches", input, as: [PaypalMatch].self)
        guard matches.count == payments.count else {
            throw EngineError.invalidAnswer("paypalTopUpMatches: wrong count")
        }
        var answers: [String: Bool] = [:]
        for (payment, match) in zip(payments, matches) where match != .notCovered {
            if let id = payment.id { answers[id] = match == .matched }
        }
        return answers
    }

    /// `learn` for one correction: the rule it makes (merchant key → category id); empty when the payment names no
    /// merchant the engine would learn.
    func learn(_ payment: SortingPayment, categoryID: String) throws -> [String: String] {
        try call("learn", LearnInput(learned: [:], payment: payment, categoryId: categoryID), as: [String: String].self)
    }

    /// The same `learn` correction for each payment, with one JSON bridge crossing for the whole selection.
    func learn(_ payments: [SortingPayment], categoryID: String) throws -> [String: String] {
        try PickerTiming.measure("batch.learn") {
            try call("learnMany", LearnManyInput(payments: payments, categoryId: categoryID), as: [String: String].self)
        }
    }

    /// `merchantKey` for each payment, in order ("" when it names none).
    func merchantKeys(_ payments: [SortingPayment]) throws -> [String] {
        let keys = try call("merchantKeys", payments, as: [String].self)
        guard keys.count == payments.count else { throw EngineError.invalidAnswer("merchantKeys: wrong count") }
        return keys
    }

    /// Full merchant keys plus line-only keys and card-statement checks in one name-job bridge call.
    func nameKeys(_ payments: [SortingPayment], lines: [SortingPayment]) throws -> NameKeys {
        let answer = try call("nameKeys", NameKeyInput(payments: payments, lines: lines), as: NameKeys.self)
        guard answer.keys.count == payments.count, answer.lineKeys.count == lines.count,
              answer.cardLines.count == lines.count
        else { throw EngineError.invalidAnswer("nameKeys: wrong count") }
        return answer
    }

    /// `shopIdentities` for each merchant key, in the same order and length.
    func shopIdentities(_ keys: [String]) throws -> [String] {
        try PickerTiming.measure("names.identities") {
            assert(!Thread.isMainThread)
            let identities = try call("shopIdentities", keys, as: [String].self)
            guard identities.count == keys.count else { throw EngineError.invalidAnswer("shopIdentities: wrong count") }
            return identities
        }
    }

    /// `serviceOnlyKeys`: those of `keys` that name only a payment service and no shop ("klarna bank ab (publ)").
    func serviceOnlyKeys(_ keys: [String]) throws -> Set<String> {
        let marks = try call("serviceOnlyKeys", keys, as: [Bool].self)
        guard marks.count == keys.count else { throw EngineError.invalidAnswer("serviceOnlyKeys: wrong count") }
        return Set(zip(keys, marks).filter(\.1).map(\.0))
    }

    /// What a job knows about its merchant keys (each once): whose shop each one is, and which name no shop at all.
    func shops(_ keys: [String]) throws -> ShopIdentities {
        ShopIdentities(byKey: Dictionary(uniqueKeysWithValues: zip(keys, try shopIdentities(keys))),
                       serviceOnly: try serviceOnlyKeys(keys))
    }

    /// The dashboard from stored payments: `buildDashboardSource`, then `buildDashboard`, in one call. The same
    /// read-only `Dashboard` format.
    func dashboard(_ input: DashboardSourceInput) throws -> Dashboard {
        let dashboard = try call("dashboard", input, as: DashboardAnswer.self).dashboard
        guard dashboard.version == 2 else { throw DashboardError.unsupportedVersion }
        return dashboard
    }

    /// The dashboard's JSON with what the engine's source says beside it.
    private nonisolated struct DashboardAnswer: Decodable {
        var dashboard: Dashboard
        private enum CodingKeys: CodingKey { case splitPaypalPurchaseIds }

        init(from decoder: Decoder) throws {
            dashboard = try Dashboard(from: decoder)
            dashboard.splitPaypalPurchaseIds = try decoder.container(keyedBy: CodingKeys.self)
                .decodeIfPresent(Set<String>.self, forKey: .splitPaypalPurchaseIds) ?? []
        }
    }

    /// Detection, ordering and monthly averages are calculated by the bundled engine, after phone naming.
    func fixedCostAnalysis(in dashboard: Dashboard, marks: [FixedCostMark] = [],
                           includeFixedCosts: Bool = true) throws -> FixedCostAnalysis {
        try call("fixedCostAnalysis",
                 FixedCostInput(dashboard: dashboard, marks: marks, includeFixedCosts: includeFixedCosts),
                 as: FixedCostAnalysis.self)
    }

    func fixedCostEntries(in dashboard: Dashboard, marks: [FixedCostMark] = []) throws -> [FixedCostEntry] {
        try fixedCostAnalysis(in: dashboard, marks: marks).entries
    }

    func fixedCostList(_ entries: [FixedCostEntry], side: DashboardSide) throws -> FixedCostList {
        try call("fixedCostList", FixedCostListInput(entries: entries, side: side), as: FixedCostList.self)
    }

    func monthlyAverage(in dashboard: Dashboard, side: DashboardSide) throws -> MonthlyAverage? {
        try fixedCostAnalysis(in: dashboard, includeFixedCosts: false).averages[side.rawValue]
    }

    func nextFixedDay(after day: String, cadence: FixedCostCadence) throws -> String {
        try call("nextFixedDay", NextFixedDayInput(day: day, cadence: cadence), as: String.self)
    }

    /// `readReceipt`: what Vision read on a receipt (`ReceiptCapture`, the JSON the engine takes) → shop, date, total,
    /// currency, card or cash, the rows, and which of them it is sure of. With `assumedCurrency` a receipt that names no
    /// currency is read in it, and the answer says where its currency came from (`currencySource`).
    func readReceipt(_ capture: ReceiptCapture, assumedCurrency: String? = nil) throws -> ReceiptReading {
        try call("readReceipt", ReceiptInput(capture: capture, assumedCurrency: assumedCurrency), as: ReceiptReading.self)
    }

    /// `matchReceipt`: the bank payment a card receipt belongs to, exactly one (`exact`), or the ones to ask about.
    /// `taken`: payments the person's other receipts are joined to, and the ones they said are not this one.
    func matchReceipt(_ receipt: MatchReceipt, payments: [MatchPayment], taken: [String]) throws -> ReceiptMatch {
        try call("matchReceipt", MatchInput(receipt: receipt, payments: payments, taken: taken), as: ReceiptMatch.self)
    }

    func version() throws -> String { try call("version", Empty(), as: String.self) }

    // MARK: the bridge

    /// Ordinary typed calls go through these functions, turning the answer or exception into one JSON text.
    private static let bridge = """
    (function () {
      const E = globalThis.AresiumEngine;
      const wrap = (run) => {
        try {
          const value = run();
          return JSON.stringify({ ok: value === undefined ? null : value });
        } catch (e) {
          return JSON.stringify({ error: {
            name: String((e && e.name) || "Error"),
            code: e && typeof e.code === "string" ? e.code : null,
            message: String((e && e.message) || e),
            details: (e && e.details) || null,
          } });
        }
      };
      const calls = {
        catalog: () => ({ defaults: E.DEFAULT_CATEGORIES, builtIns: E.BUILT_IN_CATEGORIES,
                          looks: E.CATEGORY_LOOK, custom: E.CUSTOM_CATEGORY_LOOK }),
        homeCurrencies: () => E.HOME_CURRENCIES,
        dashboard: (input) => {
          const source = E.buildDashboardSource(input), dashboard = E.buildDashboard(source);
          return source.splitPaypalPurchaseIds === undefined ? dashboard
            : { ...dashboard, splitPaypalPurchaseIds: source.splitPaypalPurchaseIds };
        },
        fixedCostAnalysis: (input) => {
          const entries = input.includeFixedCosts ? E.fixedCostEntries(input.dashboard, input.marks) : [];
          const lists = {}, averages = {};
          for (const side of ["expenses", "income"]) {
            lists[side] = E.fixedCostList(entries, side);
            const average = E.monthlyAverage(input.dashboard, side);
            if (average !== null) averages[side] = average;
          }
          return { entries, lists, averages };
        },
        fixedCostList: (input) => E.fixedCostList(input.entries, input.side),
        nextFixedDay: (input) => E.nextFixedDay(input.day, input.cadence),
        paypalTopUps: (input) => E.paypalTopUps(input.payments, input.phoneCoverage),
        paypalTopUpMatches: (input) => E.paypalTopUpMatches(input.payments, input.phoneCoverage),
        sortPayments: (input) => E.sortPayments(input.payments, {
          categories: input.categories, learned: input.learned,
          ...(input.localPlaces === true ? { localPlaces: true } : {}),
          phoneCoverage: input.phoneCoverage,
        }),
        learn: (input) => E.learn(input.learned, input.payment, input.categoryId),
        learnMany: (input) => {
          const rules = {};
          for (const payment of input.payments) Object.assign(rules, E.learn({}, payment, input.categoryId));
          return rules;
        },
        merchantKeys: (payments) => payments.map((payment) => E.merchantKey(payment)),
        nameKeys: (input) => ({
          keys: input.payments.map((payment) => E.merchantKey(payment)),
          lineKeys: input.lines.map((payment) => E.merchantKey(payment)),
          cardLines: input.lines.map((payment) => E.cardMerchant(payment.counterparty) !== null),
        }),
        shopIdentities: (keys) => E.shopIdentities(keys),
        serviceOnlyKeys: (keys) => E.serviceOnlyKeys(keys),
        shareableLayout: (layout) => E.shareableLayout(layout),
        isPaypalShortLayout: (header) => E.isPaypalShortLayout(header),
        readReceipt: (capture) => E.readReceipt(capture),
        matchReceipt: (input) => E.matchReceipt(input.receipt, input.payments, input.taken),
        personalData: (text) => {
          const reason = E.looksPersonal(text);
          return { reason: reason === "tooLong" ? null : reason };
        },
        version: () => E.version,
      };
      globalThis.__aresiumCall = (name, json) => wrap(() => {
        if (!Object.prototype.hasOwnProperty.call(calls, name)) throw new Error("Unknown engine call: " + name);
        return calls[name](JSON.parse(json));
      });
      // `options` is there only when the app passed some: the readers must not see an argument otherwise.
      const parsed = (options) => options.map((json) => JSON.parse(json));
      globalThis.__aresiumReadBankFile = (bytes, layouts, ...options) =>
        wrap(() => E.readBankFile(bytes, JSON.parse(layouts), ...parsed(options)));
      globalThis.__aresiumReadWithLayout = (bytes, layout, ...options) =>
        wrap(() => E.readCsv(E.decodeBankFile(bytes), JSON.parse(layout), ...parsed(options)));
      globalThis.__aresiumReadings = (bytes, layouts, ...options) =>
        wrap(() => E.readingsOfUnknownFile(bytes, JSON.parse(layouts), ...parsed(options)));
    })();
    """

    private func call<Input: Encodable, Output: Decodable>(_ name: String, _ input: Input,
                                                          as type: Output.Type) throws -> Output {
        let value = context.objectForKeyedSubscript("__aresiumCall")?.call(withArguments: [name, try json(input)])
        return try answer(value, as: type)
    }

    private func json(_ value: some Encodable) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }

    private func answer<Output: Decodable>(_ value: JSValue?, as type: Output.Type) throws -> Output {
        if let exception = context.exception {
            context.exception = nil
            throw EngineError.javascript(exception.toString() ?? "Unknown JavaScript exception")
        }
        guard let value, value.isString, let text = value.toString() else {
            throw EngineError.invalidAnswer("The engine gave no answer")
        }
        let envelope: Envelope<Output>
        do { envelope = try JSONDecoder().decode(Envelope<Output>.self, from: Data(text.utf8)) }
        catch { throw EngineError.invalidAnswer(String(describing: error)) }
        if let failure = envelope.error {
            if let code = failure.code, failure.name == "BankFileError" {
                throw EngineError.bankFile(code: code, message: failure.message, details: failure.details)
            }
            throw EngineError.javascript(failure.message)
        }
        guard let ok = envelope.ok else { throw EngineError.invalidAnswer("The engine answered null") }
        return ok
    }

    /// A `Uint8Array` over a copy of the bytes, freed by JavaScriptCore when the array goes.
    private func uint8Array(_ bytes: Data) throws -> JSValue {
        let count = bytes.count
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: max(count, 1), alignment: 16)
        bytes.copyBytes(to: buffer.assumingMemoryBound(to: UInt8.self), count: count)
        var exception: JSValueRef?
        let array = JSObjectMakeTypedArrayWithBytesNoCopy(context.jsGlobalContextRef, kJSTypedArrayTypeUint8Array, buffer,
                                                          count, { bytes, _ in bytes?.deallocate() }, nil, &exception)
        guard let array, exception == nil else {
            if array == nil { buffer.deallocate() }
            throw EngineError.javascript("The file's bytes could not be handed to the engine")
        }
        return JSValue(jsValueRef: array, in: context)
    }

    private static func evaluate(_ script: String, in context: JSContext) throws {
        context.exception = nil
        context.evaluateScript(script)
        if let exception = context.exception {
            context.exception = nil
            throw EngineError.javascript(exception.toString() ?? "Unknown JavaScript exception")
        }
    }

    private nonisolated struct Envelope<Value: Decodable>: Decodable {
        let ok: Value?
        let error: Failure?
    }

    private nonisolated struct Failure: Decodable {
        let name: String
        let code: String?
        let message: String
        let details: RefusalDetails?
    }

    /// The capture's own fields, and the assumed currency beside them when there is one.
    private nonisolated struct ReceiptInput: Encodable {
        let capture: ReceiptCapture
        let assumedCurrency: String?

        private enum CodingKeys: String, CodingKey { case assumedCurrency }

        func encode(to encoder: Encoder) throws {
            try capture.encode(to: encoder)
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encodeIfPresent(assumedCurrency, forKey: .assumedCurrency)
        }
    }

    private nonisolated struct FixedCostInput: Encodable {
        let dashboard: Dashboard
        let marks: [FixedCostMark]
        let includeFixedCosts: Bool
    }
    private nonisolated struct FixedCostListInput: Encodable {
        let entries: [FixedCostEntry]
        let side: DashboardSide
    }
    private nonisolated struct NextFixedDayInput: Encodable {
        let day: String
        let cadence: FixedCostCadence
    }
    private nonisolated struct Empty: Encodable {}
    private nonisolated struct PersonalCheck: Decodable { let reason: String? }
    private nonisolated struct CategoryID: Encodable { let id: String }
    private nonisolated struct PaypalInput: Encodable {
        let payments: [SortingPayment]
        let phoneCoverage: EnginePhoneCoverage
    }
    private nonisolated enum PaypalMatch: String, Decodable { case notCovered, unmatched, matched }
    private nonisolated struct SortInput: Encodable {
        let payments: [SortingPayment]
        let categories: [CategoryID]
        let learned: [String: String]
        let localPlaces: Bool?
        let phoneCoverage: EnginePhoneCoverage?
    }
    private nonisolated struct MatchInput: Encodable {
        let receipt: MatchReceipt
        let payments: [MatchPayment]
        let taken: [String]
    }
    private nonisolated struct LearnInput: Encodable {
        let learned: [String: String]
        let payment: SortingPayment
        let categoryId: String
    }
    private nonisolated struct LearnManyInput: Encodable {
        let payments: [SortingPayment]
        let categoryId: String
    }
}
