import Foundation
import Testing
@testable import Aresium

nonisolated private enum Key {
    static let inc = "quarzo inc", ltd = "quarzo ltd", uab = "quarzo uab", sarl = "quarzo sarl"
    static let savings = CategoryCatalog.savings, transfers = CategoryCatalog.ownTransfers
}

/// Savings & investing and Own transfers take payments out of the totals, so a choice of one holds for exactly the merchant
/// key it was made for. A category that counts still reaches the shop's other spellings. Made-up shop "Quarzo", which the
/// bank writes as "Quarzo Inc", "Quarzo Ltd" and "Quarzo, UAB". Uses the engine in the app.
@MainActor
@Suite(.serialized)
struct ExactChoiceTests {
    private static let names = [Key.savings: "Savings & investing", Key.transfers: "Own transfers"]
    typealias Row = (String, String, String, Int)

    /// Three spellings of one shop: Inc (10, 20, 30 euros), UAB (11, 21) and Ltd (12), none sorted.
    private static let rows: [Row] = [
        ("01.10.2025", "Quarzo Inc", "Einkauf eins", -1_000), ("02.10.2025", "Quarzo Inc", "Einkauf zwei", -2_000),
        ("03.10.2025", "Quarzo Inc", "Einkauf drei", -3_000), ("04.10.2025", "Quarzo, UAB", "Einkauf vier", -1_100),
        ("05.10.2025", "Quarzo, UAB", "Einkauf acht", -2_100), ("06.10.2025", "Quarzo Ltd", "Einkauf neun", -1_200),
    ]

    private func phone(_ rows: [Row] = ExactChoiceTests.rows, rules: [String: String] = [:],
                       defaults: UserDefaults? = nil, version: String = "exact-test") async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries", "hobbies", "household"], defaults: defaults,
                                                         version: version)
        if !rows.isEmpty { try await add(rows, to: phone) }
        // After the import, so the payments are there before the rules, not sorted.
        if !rules.isEmpty { try await phone.ledger.remember(rules) }
        return phone
    }

    private func add(_ rows: [Row], to phone: PhoneBackend, name: String = "vr.csv") async throws {
        _ = try await phone.importFiles([PhoneTest.vrBank(rows, name: name)])
    }

    private func store(_ phone: PhoneBackend) async throws -> DashboardStore {
        let store = DashboardStore(phone: phone)
        await store.reload()
        #expect(store.error == nil)
        return store
    }

    private func payment(_ cents: Int, _ phone: PhoneBackend) async throws -> LedgerPayment {
        try #require(try await phone.ledger.payments().first { Int(($0.amountValue * -100).rounded()) == cents })
    }

    private func id(_ cents: Int, _ phone: PhoneBackend) async throws -> String { try await payment(cents, phone).id }

    private func set(_ cents: Int, _ category: String?, _ source: CategorySource, _ phone: PhoneBackend) async throws {
        try await phone.ledger.setCategory(id(cents, phone), category: category, source: source)
    }

    private func expect(_ cents: Int, _ category: String?, _ source: CategorySource, _ phone: PhoneBackend,
                        at place: SourceLocation = #_sourceLocation) async throws {
        let found = try await payment(cents, phone)
        #expect(found.category == category && found.categorySource == source,
                "\(cents): \(found.category ?? "nil") \(found.categorySource)", sourceLocation: place)
    }

    private func learned(_ phone: PhoneBackend) async throws -> [String: String] { try await phone.ledger.learned() }

    private func snapshot(_ phone: PhoneBackend) async throws -> LedgerExport {
        try await phone.ledger.export(on: Date(timeIntervalSince1970: 0))
    }

    /// How many payments have another category than in an earlier state.
    private func moved(since before: LedgerExport, _ phone: PhoneBackend) async throws -> Int {
        zip(before.payments, try await snapshot(phone).payments).count { $0.id == $1.id && $0.category != $1.category }
    }

    /// The phone's next start with another engine: rules are rebuilt and everything is sorted again.
    private func updated(_ phone: PhoneBackend) async throws -> PhoneBackend {
        let next = PhoneBackend(ledger: phone.ledger, engine: phone.engine, defaults: PhoneTest.defaults(), engineVersion: { "next" })
        next.today = { "2025-10-30" }
        try await next.load()
        return next
    }

    // MARK: the rule

    /// Which stored rule applies to a key, for every mix of rules on three spellings: the same as the engine sorts.
    @Test func theLookupIsTheEngines() async throws {
        let engine = try await AresiumEngine.bundledForPhone(), leaving = try await engine.catalog().transferIDs
        #expect(leaving == [Key.savings, Key.transfers])
        let keys = [Key.inc, Key.ltd, Key.uab], shops = try await engine.shops(keys)
        #expect(Set(shops.byKey.values).count == 1)
        let offered = ["groceries", "hobbies", "household", Key.savings, Key.transfers]
        let payments = ["Quarzo Inc", "Quarzo Ltd", "Quarzo, UAB"].map {
            SortingPayment(counterparty: $0, description: "Einkauf", source: "bank", account: "one", amount: -10,
                           currency: "EUR", date: "2025-10-01")
        }
        let counting = ["groceries", "hobbies", "household"]
        for mix in 0..<125 {
            var rules: [String: String] = [:]
            for (index, key) in keys.enumerated() {
                switch [1, 5, 25].map({ mix / $0 % 5 })[index] {
                case 1: rules[key] = counting[index]
                case 2: rules[key] = Key.savings
                case 3: rules[key] = Key.transfers
                case 4: rules[key] = "not-offered"
                default: break
                }
            }
            let sorted = try await engine.sortPayments(payments, categories: offered, learned: rules).map(\.categoryId)
            let found = shops.categories(learned: rules, offered: Set(offered), transfers: leaving)
            #expect(keys.map { found[$0] } == sorted, "\(rules)")
        }
    }

    @Test func aChoiceCoversTheKeysTheEngineWouldSort() {
        let shops = ShopIdentities(byKey: [Key.inc: "quarzo", Key.ltd: "quarzo", Key.uab: "quarzo", "quarzo am see": "quarzo",
                                           "sumup": "quarzo", "lumora": "lumora", "?": "", "": ""],
                                   serviceOnly: ["sumup"], typedOnly: ["quarzo am see"])
        func covered(_ category: String, _ chosen: Set<String>, _ learned: [String: String] = [:]) -> [String] {
            shops.keys(coveredBy: category, chosenFor: chosen, learned: learned, transfers: [Key.savings, Key.transfers])
        }
        #expect(covered("hobbies", [Key.inc]) == [Key.inc, Key.ltd, Key.uab])
        #expect(covered("hobbies", [Key.inc], [Key.ltd: "groceries", Key.uab: Key.savings]) == [Key.inc, Key.ltd])
        #expect(covered("hobbies", [Key.uab], [Key.ltd: Key.transfers, Key.uab: Key.savings]) == [Key.inc, Key.uab],
                "the chosen key always takes the new choice")
        for category in [Key.savings, Key.transfers] {
            #expect(covered(category, [Key.inc, Key.uab], [Key.ltd: category]) == [Key.inc, Key.uab])
        }
        for category in ["hobbies", Key.savings] {
            #expect(covered(category, ["?"]) == ["?"])
            #expect(covered(category, ["sumup", ""]).isEmpty, "a payment service and an empty key learn nothing")
        }
    }

    /// Names of one's own still go by the shop, whatever its categories are.
    @Test func namesStillReachTheWholeShop() async throws {
        let phone = try await phone(rules: [Key.uab: Key.savings])
        _ = try await phone.rename(id: id(1_000, phone), name: "Laden", scope: .shop)
        #expect(try await phone.dashboard().transactions.filter { $0.place == "Laden" }.count == 6)
    }

    // MARK: a payment's page

    @Test(arguments: [CategoryCatalog.savings, CategoryCatalog.ownTransfers], [CategoryFollowUpAnswer.all, .newPayments, .onlySelected])
    func leavingTheTotalsStaysOnTheExactName(target: String, answer: CategoryFollowUpAnswer) async throws {
        let phone = try await phone()
        try await set(3_000, "household", .starter, phone)
        try await set(2_100, "household", .starter, phone)
        let before = try await snapshot(phone)
        let result = try await phone.switchCategory(id: id(1_000, phone), to: #require(Self.names[target]))
        let question = try #require(result.followUp), pending = try await snapshot(phone)
        #expect(question.count == 2 && question.unsortedCount == 1, "the other two of Quarzo Inc")
        #expect(question.exactNames)
        #expect(question.wording.allTitle(language: .english) == "All 3")
        if answer != .onlySelected { try await question.apply(answer) }
        let expected: [CategoryFollowUpAnswer: Int] = [.all: 2, .newPayments: 1, .onlySelected: 0]
        #expect(try await moved(since: pending, phone) == expected[answer])

        let taught = answer != .onlySelected
        try await expect(1_000, target, taught ? .manual : .single, phone)
        try await expect(2_000, taught ? target : nil, taught ? .learned : .none, phone)
        try await expect(3_000, answer == .all ? target : "household", answer == .all ? .learned : .starter, phone)
        for cents in [1_100, 1_200] { try await expect(cents, nil, .none, phone) }
        try await expect(2_100, "household", .starter, phone)
        #expect(try await learned(phone) == (taught ? [Key.inc: target] : [:]))
        #expect(try await result.undo?.perform() == .undone)
        #expect(try await snapshot(phone) == before)
    }

    /// Nothing else has exactly this name: no question about the shop's other spellings, and the next import follows.
    @Test func aSingleNameIsTaughtAtOnce() async throws {
        let phone = try await phone()
        #expect(try await phone.switchCategory(id: id(1_200, phone), to: "Savings & investing").followUp == nil)
        try await expect(1_200, Key.savings, .manual, phone)
        try await add([("20.10.2025", "Quarzo Ltd", "Einkauf", -4_000), ("21.10.2025", "Quarzo Inc", "Einkauf", -5_000)], to: phone)
        try await expect(4_000, Key.savings, .learned, phone)
        for cents in [5_000, 1_000, 1_100] { try await expect(cents, nil, .none, phone) }
        #expect(try await learned(phone) == [Key.ltd: Key.savings])
    }

    /// The same steps with a category that counts reach every spelling, as before.
    @Test func aCountingChoiceStillReachesTheWholeShop() async throws {
        let phone = try await phone(rules: [Key.ltd: "household"])
        let result = try await phone.switchCategory(id: id(1_000, phone), to: "Hobbies")
        let question = try #require(result.followUp)
        #expect(question.count == 5 && !question.exactNames)
        try await question.apply()
        for cents in [2_000, 3_000, 1_100, 2_100, 1_200] { try await expect(cents, "hobbies", .learned, phone) }
        #expect(try await learned(phone) == [Key.inc: "hobbies", Key.ltd: "hobbies", Key.uab: "hobbies"])
    }

    @Test func aCountingChoiceLeavesANameOutThatLeavesTheTotals() async throws {
        let phone = try await phone(rules: [Key.uab: Key.savings])
        try await set(1_100, Key.savings, .manual, phone)
        try await set(1_200, Key.savings, .learned, phone)          // reached before, without a rule of its own: it can move
        let before = try await snapshot(phone)
        let result = try await phone.switchCategory(id: id(1_000, phone), to: "Hobbies")
        let question = try #require(result.followUp), pending = try await snapshot(phone)
        #expect(question.count == 3 && question.unsortedCount == 2)
        try await question.apply()
        #expect(try await moved(since: pending, phone) == 3)
        for cents in [2_000, 3_000, 1_200] { try await expect(cents, "hobbies", .learned, phone) }
        try await expect(1_100, Key.savings, .manual, phone)
        try await expect(2_100, nil, .none, phone)
        #expect(try await learned(phone) == [Key.inc: "hobbies", Key.ltd: "hobbies", Key.uab: Key.savings])
        #expect(try await result.undo?.perform() == .undone)
        #expect(try await snapshot(phone) == before)
    }

    /// The other spelling's Savings is no conflict to ask about; a payment set by hand without a rule for its name is one.
    @Test(arguments: [true, false])
    func anExactRuleIsNoConflict(ruled: Bool) async throws {
        let phone = try await phone([Self.rows[0], Self.rows[3]], rules: ruled ? [Key.uab: Key.savings] : [:])
        try await set(1_100, Key.savings, .manual, phone)
        let question = try await phone.switchCategory(id: id(1_000, phone), to: "Hobbies").followUp
        #expect((question == nil) == ruled)
        try await expect(1_000, "hobbies", ruled ? .manual : .single, phone)
        #expect(try await learned(phone) == (ruled ? [Key.inc: "hobbies", Key.uab: Key.savings] : [:]))
    }

    /// What the person chose the payment for replaces its own rule, both ways.
    @Test func theChosenPaymentsNameAlwaysTakesTheNewChoice() async throws {
        let phone = try await phone(rules: [Key.uab: Key.savings, Key.ltd: Key.transfers])
        let result = try await phone.switchCategory(id: id(1_100, phone), to: "Hobbies")
        let question = try #require(result.followUp)
        #expect(question.count == 4, "not the one of Quarzo Ltd")
        try await question.apply(.all)
        #expect(try await learned(phone) == [Key.inc: "hobbies", Key.uab: "hobbies", Key.ltd: Key.transfers])
        try await expect(1_200, nil, .none, phone)
        try await phone.switchCategory(id: id(1_100, phone), to: "Savings & investing").followUp?.apply(.all)
        #expect(try await learned(phone) == [Key.inc: "hobbies", Key.uab: Key.savings, Key.ltd: Key.transfers])
        try await expect(1_000, "hobbies", .learned, phone)
        try await expect(2_100, Key.savings, .learned, phone)
    }

    @Test func theQuestionSaysItIsAboutOneExactName() {
        func wording(_ exact: Bool, count: Int = 2) -> CategoryQuestionWording {
            CategoryQuestionWording(count: count, selectedCount: 1, shopCount: 1, shop: "Quarzo", category: "", exactNames: exact)
        }
        let english = "This is only about payments with exactly the same name at the bank."
        #expect(wording(true).message(language: .english) == "With All, new payments from Quarzo go there too. " + english)
        #expect(wording(true, count: 0).message(language: .english) == english)
        #expect(wording(true).message(language: .german)
            == "Mit „Alle“ landen auch neue Buchungen von Quarzo dort. Es geht nur um Buchungen, die bei der Bank genau so heißen.")
        #expect(wording(false).message(language: .english) == "With All, new payments from Quarzo go there too.")
        #expect(wording(false, count: 0).message(language: .english) == nil)
    }

    // MARK: a selection, Add

    @Test(arguments: [CategoryFollowUpAnswer.all, .newPayments])
    func aSelectionTeachesItsOwnNamesAndNoPaymentService(answer: CategoryFollowUpAnswer) async throws {
        let phone = try await phone(Self.rows + [("07.10.2025", "SumUp", "Karte", -7_000), ("08.10.2025", "SumUp", "Karte", -8_000)])
        try await set(3_000, "household", .starter, phone)
        let store = try await store(phone), before = try await snapshot(phone)
        let result = try await store.switchCategory(ids: [id(1_000, phone), id(1_100, phone), id(7_000, phone)],
                                                    to: "Savings & investing")
        let question = try #require(result.followUp), pending = try await snapshot(phone)
        #expect(question.count == 3 && question.unsortedCount == 2 && question.shopCount == 1)
        #expect(question.wording.message(language: .english)?.hasSuffix("exactly the same name at the bank.") == true)
        let applied = try await question.apply(answer)
        #expect(applied.changed.bankPayments == (answer == .all ? 3 : 2))
        #expect(try await moved(since: pending, phone) == applied.changed.bankPayments)
        try await expect(7_000, Key.savings, .single, phone)
        for cents in [8_000, 1_200] { try await expect(cents, nil, .none, phone) }
        for cents in [2_000, 2_100] { try await expect(cents, Key.savings, .learned, phone) }
        #expect(try await learned(phone) == [Key.inc: Key.savings, Key.uab: Key.savings])
        #expect(try await result.undo.perform() == .undone)
        #expect(try await snapshot(phone) == before)
    }

    /// Add on a payment not sorted yet makes the first pick its category, here Savings it had as an extra from before.
    @Test func anExtraThatBecomesTheCategoryFollowsTheSameRule() async throws {
        let phone = try await phone()
        try await phone.ledger.setCategory(id(1_000, phone), category: nil, extras: [Key.savings], source: .none)
        let result = try await store(phone).addCategory(ids: [id(1_000, phone)], name: "Savings & investing")
        let question = try #require(result.followUp)
        #expect(question.count == 2 && question.added.isEmpty)
        _ = try await question.apply()
        let first = try await payment(1_000, phone)
        #expect(first.category == Key.savings && first.extraCategories.isEmpty)
        #expect(try await learned(phone) == [Key.inc: Key.savings])
        for cents in [1_100, 2_100, 1_200] { try await expect(cents, nil, .none, phone) }

        // Edit with a category that counts: the shop's other spellings, but not the one that leaves the totals.
        let counting = try await phone.saveTags(id: id(1_100, phone), categories: ["Hobbies", "Groceries"], dropCurrent: false)
        #expect(counting.followUp?.count == 2)
        try await counting.followUp?.apply()
        #expect(try await learned(phone) == [Key.inc: Key.savings, Key.uab: "hobbies", Key.ltd: "hobbies"])
    }

    // MARK: Quick sort

    /// A card holds every spelling. Savings: its payments and their names, and nothing by itself after that.
    @Test(arguments: ["Savings & investing", "Hobbies"])
    func aCardTeachesItsOwnNames(category: String) async throws {
        let phone = try await phone()
        let store = try await store(phone), flow = QuickSortFlow(store: store)
        let card = try #require(flow.card)
        #expect(card.ids.count == 6)
        try await add([("20.10.2025", "Quarzo Inc", "Einkauf", -4_000), ("21.10.2025", "Quarzo SARL", "Einkauf", -5_000)], to: phone)
        await store.reloadAfterImport()
        let before = try await snapshot(phone)
        await card.sort(category)
        #expect(card.saveError == nil && flow.position == 1)
        let target = category == "Hobbies" ? "hobbies" : Key.savings, counts = category == "Hobbies"
        for cents in [1_000, 2_000, 3_000, 1_100, 2_100, 1_200] { try await expect(cents, target, .manual, phone) }
        for cents in [4_000, 5_000] { try await expect(cents, counts ? target : nil, counts ? .learned : .none, phone) }
        #expect(flow.sortedPayments == (counts ? 8 : 6))
        let own = [Key.inc: target, Key.uab: target, Key.ltd: target]
        #expect(try await learned(phone) == (counts ? own.merging([Key.sarl: target]) { $1 } : own))
        await flow.undo()
        #expect(flow.problem == nil)
        #expect(try await snapshot(phone) == before)
    }

    /// A payment in another currency is on no card, so the card's choice doesn't move it.
    @Test func aCardLeavesAnotherCurrencyAlone() async throws {
        func payment(_ id: String, currency: String = "EUR") -> LedgerPayment {
            LedgerPayment(id: id, account: "fictional-exact", source: "bank", externalId: "fictional-" + id,
                          bookingDate: "2025-10-02", amount: "-10.00", currency: currency, text: "Einkauf " + id,
                          counterparty: "Quarzo Inc", category: nil, categorySource: .none, extraCategories: [],
                          sequence: Int(id.filter(\.isNumber)) ?? 0)
        }
        let phone = try await PhoneCountingTests.backend()
        try await phone.ledger.restore(LedgerExport(schema: 10, exported: "2025-10-30",
            accounts: [LedgerAccount(id: "fictional-exact", name: "Fictional bank")],
            payments: [payment("p1"), payment("p2"), payment("p3", currency: "USD")],
            categories: [ChosenCategory(id: "hobbies", order: 0)], learned: [], layouts: [], receipts: [], nameRules: []),
            catalog: #require(phone.catalog))
        try await phone.refresh()
        let flow = QuickSortFlow(store: try await store(phone))
        let card = try #require(flow.card)
        #expect(card.ids == ["p1", "p2"])
        await card.sort("Hobbies")
        #expect(card.saveError == nil && flow.sortedPayments == 2)
        #expect(try await phone.ledger.payment("p3")?.category == nil)
    }

    // MARK: receipts

    private func receipt(_ shop: String = "Quarzo Inc", category: String? = nil, source: CategorySource = .manual,
                         total: Double = 30, method: ReceiptMethod = .card) -> ReceiptDraft {
        ReceiptDraft(date: "2025-10-05", shop: shop, total: total, currency: "EUR", method: method, category: category,
                     categorySource: category == nil ? .none : source, rows: [], from: "text")
    }

    @Test func theCheckWindowsPresetTakesOnlyTheReceiptsOwnSavings() async throws {
        let phone = try await phone([], rules: [Key.inc: Key.savings])
        #expect(try await phone.learnedCategory(forShop: "Quarzo Inc") == Key.savings)
        #expect(try await phone.learnedCategory(forShop: "Quarzo, UAB") == nil)
        try await phone.ledger.remember([Key.ltd: "hobbies"])
        #expect(try await phone.learnedCategory(forShop: "Quarzo Inc") == Key.savings)
        #expect(try await phone.learnedCategory(forShop: "Quarzo, UAB") == "hobbies", "past the Savings rule that sorts first")
        try await phone.ledger.remember([Key.uab: "not-offered"])
        #expect(try await phone.learnedCategory(forShop: "Quarzo, UAB") == nil)
        #expect(try await phone.learnedCategory(forShop: "Quarzo SARL") == "hobbies")
    }

    enum Way: CaseIterable, Sendable { case save, edit, page }

    @Test(arguments: Way.allCases, ["hobbies", CategoryCatalog.savings])
    func aReceiptTeachesTheSameKeysAsAPayment(way: Way, category: String) async throws {
        let phone = try await phone([Self.rows[3], Self.rows[5]], rules: [Key.uab: Key.transfers])
        if way == .save { _ = try await phone.saveReceipt(receipt(category: category, method: .cash)) }
        else {
            _ = try await phone.saveReceipt(receipt(method: .cash))
            let kept = try #require(try await phone.receipts().first)
            if way == .edit { _ = try await phone.updateReceipt(kept.id, with: receipt(category: category, method: .cash)) }
            else { try await phone.setReceiptCategory(kept.id, to: category) }
        }
        #expect(try await phone.receipts().first?.category == category)
        #expect(try await learned(phone) == (category == Key.savings ? [Key.inc: category, Key.uab: Key.transfers]
                                             : [Key.inc: category, Key.ltd: category, Key.uab: Key.transfers]))
        for cents in [1_100, 1_200] { try await expect(cents, nil, .none, phone) }
    }

    /// The person's own choice for a receipt goes to the one payment it belongs to, whatever the bank calls it there.
    @Test func editingAReceiptChangesItsOwnPaymentOnly() async throws {
        let phone = try await phone([("06.10.2025", "Quarzo, UAB", "Karte", -3_000), Self.rows[4], Self.rows[0]])
        guard case .joined = try await phone.saveReceipt(receipt(category: "groceries")) else { Issue.record("not joined"); return }
        let kept = try #require(try await phone.receipts().first)
        #expect(try await phone.updateReceipt(kept.id, with: receipt(category: "hobbies")) == .updated)
        try await expect(3_000, "hobbies", .receipt, phone)
        #expect(try await phone.updateReceipt(kept.id, with: receipt(category: Key.savings)) == .updated)
        try await expect(3_000, Key.savings, .receipt, phone)
        for cents in [2_100, 1_000] { try await expect(cents, nil, .none, phone) }
        #expect(try await learned(phone) == [Key.inc: Key.savings, Key.uab: "hobbies"],
                "Savings for the receipt's own name, the bank's keeps what it learned")
    }

    /// A preset that was learned and leaves the totals reaches the payment only under the very same name.
    @Test(arguments: [("Quarzo Inc", CategoryCatalog.savings, true), ("Quarzo, UAB", CategoryCatalog.savings, false),
                      ("SumUp", CategoryCatalog.ownTransfers, false), ("Quarzo, UAB", "hobbies", true)], [true, false])
    func aLearnedPresetNeedsTheSameName(_ given: (payee: String, category: String, gives: Bool), byItself: Bool) async throws {
        let phone = try await phone([("06.10.2025", given.payee, "Karte", -3_000)])
        try await phone.ledger.remember([Key.inc: given.category])
        // Another amount matches nothing by itself; it is joined by hand.
        let saved = try await phone.saveReceipt(receipt(category: given.category, source: .learned, total: byItself ? 30 : 17))
        let gave: Bool
        if byItself {
            guard case let .joined(_, gaveCategory) = saved else { Issue.record("not joined: \(saved)"); return }
            gave = gaveCategory
        } else {
            let kept = try #require(try await phone.receipts().first)
            guard case let .joined(_, gaveCategory) = try await phone.join(receipt: kept, to: id(3_000, phone))
            else { Issue.record("not joined by hand"); return }
            gave = gaveCategory
        }
        #expect(gave == given.gives)
        try await expect(3_000, given.gives ? given.category : nil, given.gives ? .receipt : .none, phone)
        #expect(try await phone.receipts().first?.category == given.category)
        #expect(try await learned(phone) == [Key.inc: given.category], "a preset teaches nothing")
    }

    /// The preset's rule must still be there, under the name the receipt has now: the person may have corrected the shop's
    /// name after the preset, or changed the rule while the receipt waited.
    @Test(arguments: [[Key.inc: Key.savings], [Key.uab: Key.transfers], [Key.uab: "household"], [:]])
    func aLearnedPresetWithoutItsRuleLeavesThePayment(rules: [String: String]) async throws {
        let phone = try await phone([("06.10.2025", "Quarzo, UAB", "Karte", -3_000)])
        try await phone.ledger.remember(rules)
        guard case let .joined(_, gaveCategory) = try await phone.saveReceipt(receipt("Quarzo, UAB", category: Key.savings, source: .learned))
        else { Issue.record("not joined"); return }
        #expect(!gaveCategory)
        try await expect(3_000, nil, .none, phone)
        #expect(try await learned(phone) == rules)
    }

    @Test func aReceiptInASelectionAsksAboutItsExactName() async throws {
        let phone = try await phone([Self.rows[0], Self.rows[3]])
        _ = try await phone.saveReceipt(receipt(total: 17, method: .cash))
        let store = try await store(phone)
        let row = try #require(store.dashboard?.transactions.first { $0.receiptId != nil })
        let result = try await store.switchCategory(ids: [row.id], to: "Savings & investing")
        let question = try #require(result.followUp)
        #expect(question.count == 1)
        _ = try await question.apply()
        try await expect(1_000, Key.savings, .learned, phone)
        try await expect(1_100, nil, .none, phone)
        #expect(try await learned(phone) == [Key.inc: Key.savings])
    }

    // MARK: cash entered by hand

    @Test(arguments: ["Hobbies", "Savings & investing"])
    func cashEnteredByHandTakesAnyCategoryAndTeachesNothing(category: String) async throws {
        let phone = try await phone([("01.10.2025", "Zelvorn Druck", "Karte", -900)])
        _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 5, date: "2025-10-07", what: "Quarzo SARL"))
        let store = try await store(phone)
        let flow = QuickSortFlow(store: store, groups: store.quickSortGroups.filter { $0.newest.receiptId != nil })
        await flow.card?.sort(category)
        #expect(flow.isFinished && flow.sortedPayments == 1)
        #expect(try await phone.receipts().first?.category == (category == "Hobbies" ? "hobbies" : Key.savings))
        #expect(try await learned(phone).isEmpty)
    }

    @Test func whatWasTypedForCashIsNeitherWrittenNorAConflict() async throws {
        let phone = try await phone([Self.rows[0]])
        _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 5, date: "2025-10-07", what: "Quarzo SARL",
                                                        category: "groceries"))
        #expect(try await phone.switchCategory(id: id(1_000, phone), to: "Hobbies").followUp == nil, "nothing to ask about")
        #expect(try await learned(phone) == [Key.inc: "hobbies"])
        try await add(Array(Self.rows[1...3]), to: phone, name: "more.csv")
        try await phone.switchCategory(id: id(1_000, phone), to: "Groceries").followUp?.apply()
        #expect(try await learned(phone) == [Key.inc: "groceries", Key.uab: "groceries"])
        // The same words in a bank's line are a shop's name: that key learns.
        try await add([("22.10.2025", "Quarzo SARL", "Einkauf", -6_000)], to: phone, name: "sarl.csv")
        try await phone.switchCategory(id: id(1_000, phone), to: "Hobbies").followUp?.apply()
        #expect(try await learned(phone)[Key.sarl] == "hobbies")
        #expect(try await phone.receipts().first?.category == "groceries")
    }

    // MARK: the rebuild after an update

    /// `rules` stored before, the corrections by hand on Quarzo Inc in booking order, and the rule it has afterwards.
    @Test(arguments: [
        ([Key.uab: "groceries"], [Key.savings], Key.savings),                 // a counting rule elsewhere doesn't hide Savings
        ([Key.uab: Key.savings], ["hobbies"], "hobbies"),                 // nor a Savings rule elsewhere a correction
        ([Key.uab: Key.transfers, Key.ltd: "groceries"], ["hobbies"], nil),   // a counting rule covers one that counts
        ([Key.uab: "not-offered"], ["hobbies"], "hobbies"),           // a removed category covers nothing
        ([Key.inc: "household"], [Key.savings], "household"),             // its own rule stays
        ([Key.inc: "not-offered"], ["hobbies"], "not-offered"),
        ([Key.uab: "groceries"], [Key.savings, "hobbies"], nil),          // the last correction counts
        ([Key.uab: "groceries"], ["hobbies", Key.savings], Key.savings),
        ([:], [Key.transfers], Key.transfers),
    ] as [([String: String], [String], String?)])
    func aCorrectionIsReplayedUnlessARuleCoversIt(rules: [String: String], corrections: [String], expected: String?) async throws {
        let old = try await phone([Self.rows[0], Self.rows[1], Self.rows[3]], rules: rules)
        for (cents, category) in zip([1_000, 2_000], corrections) { try await set(cents, category, .manual, old) }
        let phone = try await updated(old)
        var after = rules
        after[Key.inc] = expected
        #expect(try await learned(phone) == after)
        for (cents, category) in zip([1_000, 2_000], corrections) { try await expect(cents, category, .manual, phone) }
    }

    /// Removing a category can move its payments to Savings. What the person had sorted by hand teaches its exact name at the
    /// next rebuild; what a rule had sorted keeps the new category and teaches nothing.
    @Test(arguments: [CategorySource.manual, .learned, .starter])
    func paymentsLeftByARemovedCategoryTeachOnlyWhatWasSortedByHand(source: CategorySource) async throws {
        let old = try await phone(rules: [Key.uab: "hobbies"])
        for cents in [1_000, 1_100] { try await set(cents, "hobbies", source, old) }
        try await old.unchoose("hobbies", moveTo: Key.savings)
        let byHand = source == .manual
        for cents in [1_000, 1_100] { try await expect(cents, Key.savings, byHand ? .manual : .single, old) }
        #expect(try await learned(old) == [Key.uab: "hobbies"])
        let phone = try await updated(old)
        #expect(try await learned(phone) == (byHand ? [Key.inc: Key.savings, Key.uab: "hobbies"] : [Key.uab: "hobbies"]))
        for cents in [1_000, 1_100] { try await expect(cents, Key.savings, byHand ? .manual : .single, phone) }
        for cents in [2_000, 3_000] { try await expect(cents, byHand ? Key.savings : nil, byHand ? .learned : .none, phone) }
        for cents in [2_100, 1_200] { try await expect(cents, nil, .none, phone) }
    }

    // MARK: payments and rules from before

    /// Rules and payments as older versions left them: Savings copied to a second spelling, a third one reached without a
    /// rule. They stay at the update and after a restore; the person's next choice for such a payment changes it.
    @Test(arguments: [nil, LedgerExport.currentSchema, 12])
    func whatWasSpreadBeforeStaysUntilThePersonSortsIt(restoredFrom schema: Int?) async throws {
        let rules = [Key.inc: Key.savings, Key.uab: Key.savings]
        let old = try await phone(rules: rules)
        try await set(1_000, Key.savings, .manual, old)
        for cents in [2_000, 3_000, 1_100, 2_100, 1_200] { try await set(cents, Key.savings, .learned, old) }
        let phone: PhoneBackend
        if let schema {
            var export = try await old.export()
            if schema < LedgerExport.currentSchema { export = export.beforeHomeCurrency(schema: schema) }
            phone = try await PhoneCountingTests.backend()
            try await phone.restore(export.encoded())
            #expect(phone.restoreRefreshProblem == nil)
        } else { phone = try await updated(old) }
        #expect(try await learned(phone) == rules)
        try await expect(1_000, Key.savings, .manual, phone)
        for cents in [2_000, 3_000, 1_100, 2_100, 1_200] { try await expect(cents, Key.savings, .learned, phone) }
        // The known limit: the copied rule goes on, the spelling without a rule no longer follows.
        try await add([("20.10.2025", "Quarzo, UAB", "Einkauf", -4_000), ("21.10.2025", "Quarzo Ltd", "Einkauf", -5_000)],
                      to: phone, name: "next.csv")
        try await expect(4_000, Key.savings, .learned, phone)
        try await expect(5_000, nil, .none, phone)
        // One of those payments sorted: its own name and those without a rule follow, Quarzo Inc stays.
        let question = try #require(try await phone.switchCategory(id: id(1_100, phone), to: "Hobbies").followUp)
        #expect(question.count == 4)
        try await question.apply()
        #expect(try await learned(phone) == [Key.inc: Key.savings, Key.uab: "hobbies", Key.ltd: "hobbies"])
        for cents in [2_100, 4_000, 1_200, 5_000] { try await expect(cents, "hobbies", .learned, phone) }
        for cents in [2_000, 3_000] { try await expect(cents, Key.savings, .learned, phone) }
    }

    // MARK: everything else that sorts

    @Test func noOtherSortSpreadsSavings() async throws {
        let phone = try await phone(rules: [Key.inc: Key.savings])
        let uab = [1_100, 2_100], ltd = 1_200
        func holds(_ step: String) async throws {
            for cents in uab + [ltd] { #expect(try await payment(cents, phone).category == nil, "\(step): \(cents)") }
        }
        // The suggestions' dry run.
        let fits = try await phone.sortingSuggestions().fits
        let exact = try await id(1_000, phone), other = try await id(1_100, phone)
        #expect(fits[exact] == Key.savings && fits[other] == nil)
        // A failed sort after an import, retried at the next start.
        struct SortFailed: Error {}
        phone.beforeSort = { throw SortFailed() }
        try await add([("20.10.2025", "Quarzo, UAB", "Einkauf", -4_000), ("21.10.2025", "Quarzo Inc", "Einkauf", -5_000)],
                      to: phone, name: "next.csv")
        phone.beforeSort = nil
        try await expect(5_000, nil, .none, phone)
        try await phone.load()
        try await expect(5_000, Key.savings, .learned, phone)
        try await expect(4_000, nil, .none, phone)
        try await holds("import")
        // A receipt's payment sorted again: unlinked, changed, deleted.
        for step in ["unlink", "edit", "delete"] {
            guard case .joined = try await phone.saveReceipt(receipt("Quarzo, UAB", category: "hobbies", source: .starter, total: 21))
            else { Issue.record("not joined: \(step)"); return }
            let kept = try #require(try await phone.receipts().first)
            try await expect(2_100, "hobbies", .receipt, phone)
            if step == "unlink" { try await phone.unjoin(receipt: kept.id) }
            if step == "edit" { _ = try await phone.updateReceipt(kept.id, with: receipt("Quarzo, UAB", total: 99)) }
            if step != "delete" { try await holds(step) }
            try await phone.deleteReceipt(kept.id)
            try await holds("delete after \(step)")
        }
        // The same payment from a file that doesn't name the shop, merged into the first by the person.
        try await add([("05.10.2025", "", "Anderer Text", -2_100)], to: phone, name: "copy.csv")
        let mark = try #require(try await phone.ledger.importMarks().first)
        try await phone.answerImportMark(mark.id, keeping: #require(mark.candidates.first).id)
        #expect(try await phone.ledger.importMarks().isEmpty)
        try await holds("merged")
        // A category removed, an import deleted.
        try await set(ltd, "household", .starter, phone)
        try await phone.unchoose("household", moveTo: nil)
        try await holds("category removed")
        let next = try #require(try await phone.export().imports.first { $0.fileName == "next.csv" })
        try await phone.deleteImport(next.id, plan: phone.deletionPlan(next.id))
        try await holds("import deleted")
        #expect(try await learned(phone) == [Key.inc: Key.savings])
    }
}
