import Foundation
import Testing
@testable import Aresium

/// A payment that names only a payment service ("Klarna Bank AB (publ)", "SumUp") can be from any shop paid through it.
/// What the person chooses for it is for this payment alone: it teaches nothing, asks nothing and moves no other
/// payment. Every rule is held against the same steps for an ordinary shop. Uses the engine in the app.
@MainActor
@Suite(.serialized)
struct ServiceKeyGuardTests {
    private static let klarna = "Klarna Bank AB (publ)", klarnaKey = "klarna bank ab (publ)"
    private static let cafe = "Fiktiv Cafe", cafeKey = "fiktiv cafe"
    typealias Row = (String, String, String, Int)

    /// Three Klarna payments (10, 20 and 30 euros) and three of a shop (11, 21 and 31), none sorted.
    private static let rows: [Row] = [
        ("01.10.2025", klarna, "Ihr Einkauf bei Fiktiv Mode", -1_000),
        ("02.10.2025", klarna, "Ihr Einkauf bei Fiktiv Hutladen", -2_000),
        ("03.10.2025", klarna, "Ihr Einkauf bei Fiktiv Garten", -3_000),
        ("04.10.2025", cafe, "Einkauf eins", -1_100),
        ("05.10.2025", cafe, "Einkauf zwei", -2_100),
        ("06.10.2025", cafe, "Einkauf drei", -3_100),
    ]

    private func phone(_ rows: [Row] = ServiceKeyGuardTests.rows, defaults: UserDefaults? = nil, version: String = "guard-test") async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries", "hobbies", "household"], defaults: defaults,
                                                         version: version)
        _ = try await phone.importFiles([PhoneTest.vrBank(rows)])
        return phone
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

    private func expect(_ cents: Int, _ category: String?, _ source: CategorySource, _ phone: PhoneBackend,
                        at place: SourceLocation = #_sourceLocation) async throws {
        let found = try await payment(cents, phone)
        #expect(found.category == category && found.categorySource == source,
                "\(cents): \(found.category ?? "nil") \(found.categorySource)", sourceLocation: place)
    }

    private func snapshot(_ phone: PhoneBackend) async throws -> LedgerExport {
        try await phone.ledger.export(on: Date(timeIntervalSince1970: 0))
    }

    /// The phone's next start with another engine: rules are rebuilt and everything is sorted again.
    private func updated(_ phone: PhoneBackend, _ defaults: UserDefaults) async throws -> PhoneBackend {
        let next = PhoneBackend(ledger: phone.ledger, engine: phone.engine, defaults: defaults, engineVersion: { "next" })
        next.today = { "2025-10-30" }
        try await next.load()
        #expect(defaults.string(forKey: PhoneBackend.learnedVersionKey) == "next")
        return next
    }

    // MARK: the flag

    @Test func theFlagFollowsThePaymentsOwnKeyByItsID() async throws {
        let phone = try await phone([
            ("01.10.2025", Self.klarna, "Ihr Einkauf bei Fiktiv Mode", -1_000), ("02.10.2025", "SumUp", "Karte", -1_001),
            ("03.10.2025", "SUMUP  *12", "Karte", -1_002), ("04.10.2025", "Stripe Payments Europe Ltd", "Karte", -1_003),
            ("05.10.2025", "SUMUP  *Baeckerei Fiktiv", "Karte", -2_000), ("06.10.2025", Self.cafe, "Karte", -2_001),
            ("07.10.2025", PaymentServiceNameTests.paypal, "PP.1002.PP . Guthaben", -2_002),
            ("08.10.2025", PaymentServiceNameTests.paypal, "Ihr Einkauf bei Fiktiv Spielwaren", -2_003),
        ])
        var alone = Set<String>()
        for cents in [1_000, 1_001, 1_002, 1_003] { alone.insert(try await id(cents, phone)) }
        #expect(try await phone.ledger.shopSnapshot(engine: phone.engine).serviceOnly == alone)
        // A name of one's own changes the row's group, not what its key is.
        _ = try await phone.rename(id: id(1_000, phone), name: Self.cafe, scope: .payment)
        let rows = try await phone.dashboard().transactions
        #expect(Set(rows.filter { $0.namesOnlyService == true }.map(\.id)) == alone)
        #expect(rows.count == 8 && rows.allSatisfy { $0.namesOnlyService != false })
    }

    // MARK: a category

    @Test func theDetailPageChangesOnePaymentAndAsksNothing() async throws {
        let phone = try await phone()
        let service = try await phone.switchCategory(id: id(1_000, phone), to: "Hobbies")
        #expect(service.followUp == nil, "no question about payments from any shop")
        try await expect(1_000, "hobbies", .single, phone)
        for cents in [2_000, 3_000] { try await expect(cents, nil, .none, phone) }
        #expect(try await phone.ledger.learned().isEmpty)
        _ = try await phone.importFiles([PhoneTest.vrBank([("20.10.2025", Self.klarna, "Ihr Einkauf bei Fiktiv Mode", -4_000)])])
        try await expect(4_000, nil, .none, phone)

        let shop = try await phone.switchCategory(id: id(1_100, phone), to: "Hobbies")
        let question = try #require(shop.followUp)
        #expect(question.count == 2)
        try await expect(1_100, "hobbies", .single, phone)
        try await question.apply()
        try await expect(1_100, "hobbies", .manual, phone)
        for cents in [2_100, 3_100] { try await expect(cents, "hobbies", .learned, phone) }
        #expect(try await phone.ledger.learned() == [Self.cafeKey: "hobbies"])
    }

    /// With no other payment to ask about a Switch teaches at once.
    @Test func aSwitchWithoutAQuestionTeachesOnlyAShop() async throws {
        let phone = try await phone([Self.rows[0], Self.rows[3]])
        #expect(try await phone.switchCategory(id: id(1_000, phone), to: "Hobbies").followUp == nil)
        try await expect(1_000, "hobbies", .single, phone)
        #expect(try await phone.ledger.learned().isEmpty)
        #expect(try await phone.switchCategory(id: id(1_100, phone), to: "Hobbies").followUp == nil)
        try await expect(1_100, "hobbies", .manual, phone)
        #expect(try await phone.ledger.learned() == [Self.cafeKey: "hobbies"])
    }

    /// A rule from before still sorts, and one payment's change neither asks about it nor changes it.
    @Test func aRuleFromBeforeStaysAsItIs() async throws {
        let defaults = PhoneTest.defaults()
        let old = try await phone(defaults: defaults, version: "old")
        try await old.ledger.remember([Self.klarnaKey: "groceries", Self.cafeKey: "groceries"])
        let phone = try await updated(old, defaults)
        for cents in [1_000, 2_000, 3_000, 1_100] { try await expect(cents, "groceries", .learned, phone) }

        #expect(try await phone.switchCategory(id: id(1_000, phone), to: "Hobbies").followUp == nil)
        try await expect(1_000, "hobbies", .single, phone)
        try await expect(2_000, "groceries", .learned, phone)
        _ = try await phone.importFiles([PhoneTest.vrBank([("20.10.2025", Self.klarna, "Ihr Einkauf bei Fiktiv Mode", -4_000)])])
        try await expect(4_000, "groceries", .learned, phone)
        #expect(try await phone.ledger.learned() == [Self.klarnaKey: "groceries", Self.cafeKey: "groceries"])
    }

    @Test(arguments: [CategoryFollowUpAnswer.all, .newPayments])
    func aMixedBatchIsOneSaveAndOneUndo(answer: CategoryFollowUpAnswer) async throws {
        let phone = try await phone()
        try await phone.ledger.setCategory(id(2_100, phone), category: "household", source: .starter)
        let store = try await store(phone), before = try await snapshot(phone)
        let result = try await store.switchCategory(ids: [id(1_000, phone), id(1_100, phone)], to: "Hobbies")
        #expect(result.changed.bankPayments == 2)
        for cents in [1_000, 1_100] { try await expect(cents, "hobbies", .single, phone) }
        let question = try #require(result.followUp)
        #expect(question.count == 2 && question.shopCount == 1 && question.shop == Self.cafe)
        #expect(!question.wording.learnsMultipleShops)
        _ = try await question.apply(answer)
        try await expect(1_000, "hobbies", .single, phone)
        try await expect(1_100, "hobbies", .manual, phone)
        try await expect(3_100, "hobbies", .learned, phone)
        try await expect(2_100, answer == .all ? "hobbies" : "household", answer == .all ? .learned : .starter, phone)
        for cents in [2_000, 3_000] { try await expect(cents, nil, .none, phone) }
        #expect(try await phone.ledger.learned() == [Self.cafeKey: "hobbies"])
        #expect(try await result.undo.perform() == .undone)
        #expect(try await snapshot(phone) == before)
    }

    @Test func aMixedBatchWithoutAQuestionTeachesTheShopAtOnce() async throws {
        let phone = try await phone([Self.rows[0], Self.rows[1], Self.rows[3]])
        let store = try await store(phone), before = try await snapshot(phone)
        let result = try await store.switchCategory(ids: [id(1_000, phone), id(1_100, phone)], to: "Hobbies")
        #expect(result.followUp == nil)
        try await expect(1_000, "hobbies", .single, phone)
        try await expect(1_100, "hobbies", .manual, phone)
        try await expect(2_000, nil, .none, phone)
        #expect(try await phone.ledger.learned() == [Self.cafeKey: "hobbies"])
        #expect(try await result.undo.perform() == .undone)
        #expect(try await snapshot(phone) == before)
    }

    /// Add on a payment not sorted yet makes the first pick its category, as a Switch does.
    @Test func addingToAnUnsortedPaymentTeachesOnlyAShop() async throws {
        let phone = try await phone()
        let service = try await phone.saveTags(id: id(1_000, phone), categories: ["Hobbies", "Groceries"], dropCurrent: false)
        #expect(service.followUp == nil)
        try await expect(1_000, "hobbies", .single, phone)
        #expect(try await payment(1_000, phone).extraCategories == ["groceries"])
        #expect(try await phone.ledger.learned().isEmpty)
        let shop = try await phone.saveTags(id: id(1_100, phone), categories: ["Hobbies", "Groceries"], dropCurrent: false)
        #expect(shop.followUp?.count == 2)
    }

    @Test func extraCategoriesGoToNoOtherServicePayment() async throws {
        let phone = try await phone()
        for cents in [1_000, 2_000, 3_000, 1_100, 2_100, 3_100] {
            try await phone.ledger.setCategory(id(cents, phone), category: "groceries", source: .single)
        }
        #expect(try await phone.saveTags(id: id(1_000, phone), categories: ["Groceries", "Hobbies"], dropCurrent: false).followUp == nil)
        let store = try await store(phone)
        let result = try await store.addCategories(ids: [id(2_000, phone), id(1_100, phone)], names: ["Household"])
        let question = try #require(result.followUp)
        let others: Set = [try await id(2_100, phone), try await id(3_100, phone)]
        #expect(question.ids == others)
        #expect(question.shopCount == 1 && question.shop == Self.cafe)
        _ = try await question.apply()
        #expect(try await payment(3_000, phone).extraCategories.isEmpty)
        #expect(try await payment(3_100, phone).extraCategories == ["household"])
    }

    // MARK: Quick Sort

    @Test func quickSortShowsEachServicePaymentAloneAndRemembersNothing() async throws {
        let phone = try await phone()
        // The same shown name as the shop's: the payment's own key decides, not the name it goes by.
        _ = try await phone.rename(id: id(3_000, phone), name: "Laden", scope: .payment)
        _ = try await phone.rename(id: id(1_100, phone), name: "Laden", scope: .shop)
        let store = try await store(phone)
        let groups = store.quickSortGroups
        #expect(groups.count == 4 && Set(groups.map(\.id)).count == 4)
        let shop = try #require(groups.first { !$0.isAlone })
        #expect(shop.name == "Laden" && shop.count == 3)
        #expect(groups.filter(\.isAlone).allSatisfy { $0.count == 1 })
        #expect(store.quickSortTally.names == 2 && store.quickSortTally.payments == 6, "Klarna and Laden")

        let flow = QuickSortFlow(store: store, groups: groups.filter { $0.name == "Klarna" } + [shop])
        let before = try await snapshot(phone)
        let first = try #require(flow.card)
        await first.sort("Hobbies")
        #expect(first.saveError == nil && flow.position == 1 && flow.sortedPayments == 1)
        let sorted = try await phone.ledger.payments().filter { $0.category != nil }
        #expect(sorted.map(\.id) == Array(first.ids) && sorted.allSatisfy { $0.categorySource == .single })
        #expect(try await phone.ledger.learned().isEmpty)
        await flow.undo()
        #expect(try await snapshot(phone) == before && flow.position == 0)

        await flow.card?.sort("Hobbies")
        await flow.card?.sort("Groceries")
        #expect(flow.sortedNames == 1 && flow.sortedPayments == 2, "two cards of one name")
        await flow.card?.sort("Household")
        #expect(flow.isFinished && flow.sortedNames == 2)
        for cents in [1_100, 2_100, 3_100] { try await expect(cents, "household", .manual, phone) }
        try await expect(3_000, nil, .none, phone)
        #expect(try await phone.ledger.learned() == [Self.cafeKey: "household"])
    }

    @Test func aServicePaymentsCardDoesNotPromiseToRemember() {
        #expect(QuickSortWording.tapLine(1, alone: true) == "Sort only this payment.")
        #expect(QuickSortWording.tapLine(1, alone: true, language: .german) == "Sortier nur diese Buchung.")
    }

    // MARK: names

    @Test func renamingNamesOnePaymentAndNeverTheService() async throws {
        let phone = try await phone()
        let service = try await id(1_000, phone), shop = try await id(1_100, phone)
        let info = try await phone.renameInfo(id: service)
        #expect(!info.canRenameShop && info.otherPaymentCount == 0)
        #expect(RenamePlan(info: info).outcome(.name("Fiktiv Mode")) == .save([.payment("Fiktiv Mode")]))
        await #expect(throws: LedgerError.notFound) { _ = try await phone.rename(id: service, name: "Fiktiv Mode", scope: .shop) }
        _ = try await phone.rename(id: service, name: "Fiktiv Mode", scope: .payment)
        #expect(try await phone.ledger.paymentNames().isEmpty)
        #expect(try await phone.dashboard().transactions.filter { $0.place == "Fiktiv Mode" }.map(\.id) == [service])
        #expect(RenamePlan(info: try await phone.renameInfo(id: service)).outcome(.bankName) == .save([.payment("")]))

        let shopInfo = try await phone.renameInfo(id: shop)
        #expect(shopInfo.canRenameShop && shopInfo.otherPaymentCount == 2)
        _ = try await phone.rename(id: shop, name: "Mein Cafe", scope: .shop)
        #expect(try await phone.ledger.paymentNames() == [PaymentNameRule(merchant: Self.cafeKey, name: "Mein Cafe")])
    }

    /// A name the service got before stays; "Use the bank's name" takes it off this payment.
    @Test func aServicesNameFromBeforeStaysForItsOtherPayments() async throws {
        let source = try await phone()
        var export = try await source.export()
        export.nameRules = [PaymentNameRule(merchant: Self.klarnaKey, name: "Raten")]
        let phone = try await PhoneCountingTests.backend()
        try await phone.restore(export.encoded())
        let one = try await id(1_000, phone), other = try await id(2_000, phone)
        let info = try await phone.renameInfo(id: one)
        #expect(info.ownName == "Raten")
        #expect(RenamePlan(info: info).outcome(.bankName) == .save([.payment(Self.klarna)]))
        _ = try await phone.rename(id: one, name: Self.klarna, scope: .payment)
        let rows = try await phone.dashboard().transactions
        #expect(rows.first { $0.id == one }?.place == "Klarna" && rows.first { $0.id == other }?.place == "Raten")
        #expect(try await phone.ledger.paymentNames() == export.nameRules)
    }

    @Test func aMixedRenameNamesTheShopAndTheSinglePayment() async throws {
        let source = try await phone()
        var export = try await source.export()
        export.nameRules = [PaymentNameRule(merchant: Self.klarnaKey, name: "Raten")]
        let phone = try await PhoneCountingTests.backend(chosen: [])
        try await phone.restore(export.encoded())
        let store = try await store(phone), before = try await snapshot(phone)
        let service = try await id(1_000, phone), shop = try await id(1_100, phone)
        #expect(try await store.renameInfo(ids: [service]).otherPaymentCount == 0)
        let info = try await store.renameInfo(ids: [service, shop])
        #expect(info.bankPaymentCount == 2 && info.otherPaymentCount == 2 && info.shopCount == 1)
        let result = try await store.rename(ids: [service, shop], to: "Ausflug", scope: .shops)
        #expect(result.changed.bankPayments == 2)
        #expect(try await payment(1_000, phone).ownName == "Ausflug")
        #expect(try await payment(1_100, phone).ownName == nil)
        #expect(try await phone.ledger.paymentNames() == [PaymentNameRule(merchant: Self.cafeKey, name: "Ausflug"),
                                                          PaymentNameRule(merchant: Self.klarnaKey, name: "Raten")])
        let named = try await phone.dashboard().transactions.filter { $0.place == "Ausflug" }
        #expect(named.count == 4, "the one payment and the shop's three")
        #expect(try await result.undo.perform() == .undone)
        #expect(try await snapshot(phone) == before)
    }

    // MARK: receipts

    private static let shop = "Fiktiv Backstube", shopKey = "fiktiv backstube", alias = "fiktiv backstube nord"

    private func receipt(_ shop: String = ServiceKeyGuardTests.shop, category: String? = "groceries", method: ReceiptMethod = .card) -> ReceiptDraft {
        ReceiptDraft(date: "2025-10-05", shop: shop, total: 30, currency: "EUR", method: method, category: category,
                     categorySource: category == nil ? .none : .manual, rows: [], from: "text")
    }

    /// A receipt's category teaches its shop in every spelling; joined to a payment that names only a service, its own
    /// key alone. `payee` nil: no bank payment, the receipt waits.
    @Test(arguments: [("SumUp", true), ("SumUp", false), ("Fiktiv Backstube", true), ("Fiktiv Backstube", false), (nil, true)] as [(String?, Bool)])
    func aReceiptTeachesItsOwnShop(payee: String?, onSave: Bool) async throws {
        let phone = try await phone([("20.10.2025", "Fiktiv Backstube Nord", "Karte", -999), ("21.10.2025", "SumUp", "Karte", -998)]
                                    + (payee.map { [("06.10.2025", $0, "Karte", -3_000)] } ?? []))
        let saved = try await phone.saveReceipt(receipt(category: onSave ? "groceries" : nil))
        let kept = try #require(try await phone.receipts().first)
        if payee != nil {
            guard case .joined = saved else { Issue.record("not joined: \(saved)"); return }
            if !onSave {
                #expect(try await phone.ledger.learned().isEmpty)
                try await phone.setReceiptCategory(kept.id, to: "groceries")
            }
        }
        let alone = payee == "SumUp"
        #expect(try await phone.ledger.learned() == (alone ? [Self.shopKey: "groceries"]
                                                     : [Self.shopKey: "groceries", Self.alias: "groceries"]))
        guard alone, onSave else { return }
        try await expect(3_000, "groceries", .receipt, phone)
        // Another category on its edit window, then taken off the payment again.
        #expect(try await phone.updateReceipt(kept.id, with: receipt(category: "hobbies")) == .updated)
        #expect(try await phone.ledger.learned() == [Self.shopKey: "hobbies"])
        try await expect(3_000, "hobbies", .receipt, phone)
        try await phone.unjoin(receipt: kept.id)
        try await expect(3_000, nil, .none, phone)
        try await expect(998, nil, .none, phone)
    }

    /// An edit that makes the receipt match a service's payment teaches as if it had been joined already.
    @Test func anEditThatJoinsAServicePaymentTeachesTheReceiptsKeyAlone() async throws {
        let phone = try await phone([("20.10.2025", "Fiktiv Backstube Nord", "Karte", -999), ("06.10.2025", "SumUp", "Karte", -3_000)])
        var draft = receipt(category: nil)
        draft.total = 12
        #expect(try await phone.saveReceipt(draft) == .waiting)
        let kept = try #require(try await phone.receipts().first)
        guard case .joined = try await phone.updateReceipt(kept.id, with: receipt()) else { Issue.record("not joined"); return }
        #expect(try await phone.ledger.learned() == [Self.shopKey: "groceries"])
    }

    @Test func aReceiptWhoseShopIsAServiceTeachesNothing() async throws {
        let phone = try await phone([("21.10.2025", "SumUp", "Karte", -998)])
        _ = try await phone.saveReceipt(receipt("SumUp", method: .cash))
        #expect(try await phone.receipts().first?.category == "groceries")
        #expect(try await phone.ledger.learned().isEmpty)
        let store = try await store(phone)
        let row = try #require(store.dashboard?.transactions.first { $0.receiptId != nil })
        #expect(row.namesOnlyService == true)
        #expect(try await store.switchCategory(ids: [row.id], to: "Hobbies").followUp == nil)
        #expect(try await phone.receipts().first?.categorySource == .single)
        #expect(try await phone.ledger.learned().isEmpty)
        try await expect(998, nil, .none, phone)
    }

    // MARK: the rebuild after an update

    @Test func anOldCorrectionStaysOnItsPaymentAndIsNotReplayed() async throws {
        let defaults = PhoneTest.defaults()
        let old = try await phone(defaults: defaults, version: "old")
        for cents in [1_000, 1_100] { try await old.ledger.setCategory(id(cents, old), category: "hobbies", source: .manual) }
        let phone = try await updated(old, defaults)
        #expect(try await phone.ledger.learned() == [Self.cafeKey: "hobbies"])
        for cents in [1_000, 1_100] { try await expect(cents, "hobbies", .manual, phone) }
        for cents in [2_000, 3_000] { try await expect(cents, nil, .none, phone) }
        for cents in [2_100, 3_100] { try await expect(cents, "hobbies", .learned, phone) }
    }

    /// A name goes to the shop that has it, not to another shop paid through the same service; a deleted shop's name and
    /// its mark wait for it and never move to the bare service.
    @Test func namesAndMarksStayWithTheirShopBehindAService() async throws {
        let defaults = PhoneTest.defaults()
        let source = try await phone([("01.10.2025", "SUMUP  *Baeckerei Fiktiv", "Karte", -1_000),
                                      ("02.10.2025", "SUMUP  *Konditorei Fiktiv", "Karte", -2_000),
                                      ("03.10.2025", "SumUp", "Karte", -3_000), ("04.10.2025", Self.cafe, "Karte", -4_000)])
        var export = try await source.export()
        let anchor = try await id(4_000, source)
        func mark(_ key: String) -> FixedCostMark {
            FixedCostMark(key: "merchant:" + key, side: .expenses, cadence: .monthly, anchor: anchor)
        }
        export.nameRules = [PaymentNameRule(merchant: "fiktiv cafe filiale nord", name: "Cafe"),
                            PaymentNameRule(merchant: "sumup *baeckerei fiktiv", name: "Brot"),
                            PaymentNameRule(merchant: "sumup *blumen fiktiv", name: "Blumen")]
        export.fixedCostMarks = [mark("fiktiv cafe filiale nord"), mark("sumup *blumen fiktiv")]
        let old = try await PhoneCountingTests.backend(defaults: defaults, version: "old")
        try await old.ledger.restore(export, catalog: #require(old.catalog))
        let phone = try await updated(old, defaults)
        #expect(try await phone.ledger.paymentNames() == [PaymentNameRule(merchant: Self.cafeKey, name: "Cafe")]
                + export.nameRules.dropFirst())
        let marks = Set(try await phone.export().fixedCostMarks)
        #expect(marks == [mark(Self.cafeKey), mark("sumup *blumen fiktiv")])
        let places = Dictionary(uniqueKeysWithValues: try await phone.dashboard().transactions.map { (Int(-$0.amount), $0.place) })
        #expect(places[10] == "Brot" && places[30] == "SumUp" && places[40] == "Cafe")
        #expect(places[20] != "Brot")
    }

    // MARK: backups and imports

    @Test(arguments: [LedgerExport.currentSchema, 12])
    func aBackupBringsSourcesAndRulesBackAsTheyWere(schema: Int) async throws {
        let source = try await phone()
        try await source.ledger.remember([Self.klarnaKey: "household"])
        try await source.ledger.setCategory(id(3_000, source), category: "groceries", source: .manual)
        try await source.switchCategory(id: id(1_000, source), to: "Hobbies").followUp?.apply()
        try await source.switchCategory(id: id(1_100, source), to: "Hobbies").followUp?.apply()
        let rules = [Self.klarnaKey: "household", Self.cafeKey: "hobbies"]
        #expect(try await source.ledger.learned() == rules)
        var export = try await source.export()
        if schema < LedgerExport.currentSchema { export = export.beforeHomeCurrency(schema: schema) }

        let phone = try await PhoneCountingTests.backend()
        try await phone.restore(export.encoded())
        #expect(phone.restoreRefreshProblem == nil)
        #expect(try await phone.ledger.learned() == rules)
        try await expect(1_000, "hobbies", .single, phone)
        try await expect(2_000, "household", .learned, phone)
        try await expect(3_000, "groceries", .manual, phone)
        try await expect(1_100, "hobbies", .manual, phone)
        for cents in [2_100, 3_100] { try await expect(cents, "hobbies", .learned, phone) }
    }

    /// An import whose sorting failed and ran again at the next start, and the same attempt sent once more.
    @Test func aRetriedImportLeavesTheChoicesAlone() async throws {
        let defaults = PhoneTest.defaults()
        let phone = try await phone(defaults: defaults)
        try await phone.switchCategory(id: id(1_000, phone), to: "Hobbies").followUp?.apply()
        try await phone.switchCategory(id: id(1_100, phone), to: "Hobbies").followUp?.apply()
        let before = try await snapshot(phone)
        struct SortFailed: Error {}
        phone.beforeSort = { throw SortFailed() }
        let attempt = ImportAttempt(file: PhoneTest.vrBank([("20.10.2025", Self.klarna, "Ihr Einkauf bei Fiktiv Mode", -4_000),
                                                            ("21.10.2025", Self.cafe, "Einkauf vier", -4_100)], name: "next.csv"))
        _ = try await phone.importFiles(attempts: [attempt])
        try await expect(4_100, nil, .none, phone)
        let next = PhoneBackend(ledger: phone.ledger, engine: phone.engine, defaults: defaults, engineVersion: { "guard-test" })
        try await next.load()
        #expect(try await next.importFiles(attempts: [attempt]).first?.replayedAttempt == true)
        try await expect(4_000, nil, .none, next)
        try await expect(4_100, "hobbies", .learned, next)
        let after = try await snapshot(next)
        #expect(after.learned == before.learned && after.learned.map(\.merchant) == [Self.cafeKey])
        #expect(after.payments.count == 8)
        for old in before.payments {
            let new = after.payments.first { $0.id == old.id }
            #expect(new?.category == old.category && new?.categorySource == old.categorySource)
        }
    }
}
