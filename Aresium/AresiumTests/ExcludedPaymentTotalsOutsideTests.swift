import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.ownHomeCurrency)
struct ExcludedPaymentTotalsOutsideTests {
    private let amber = "Vellum Amber Atelier"
    private let copper = "Vellum Copper Atelier"
    private let silver = "Vellum Silver Atelier"

    @Test(arguments: [CategoryCatalog.savings, "household"])
    func anEndedServiceRuleStaysEndedThroughImportRetryUpdateAndRestore(oldCategory: String) async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let phone = try await PhoneTest.backend(chosen: ["household", "hobbies"])
            let oldRules = ["klarna": oldCategory, "sumup": CategoryCatalog.savings]
            // These are rules saved by an earlier release.
            try await phone.ledger.remember(oldRules)
            let first = ImportAttempt(file: PhoneTest.vrBank([
                ("04.09.2025", "Klarna", "Paper models", -1325),
                ("05.10.2025", "Klarna", "Brush set", -1775),
                ("06.10.2025", "SumUp", "Frame", -2300),
            ], name: "workshop.csv"))
            let result = try #require(try await phone.importFiles(attempts: [first]).first)
            try #require(result.added == 3)
            let september = try await payment(-13.25, at: phone)
            let current = try await payment(-17.75, at: phone)
            let sibling = try await payment(-23, at: phone)
            let pastExpense = oldCategory == CategoryCatalog.savings ? 0.0 : 13.25
            try #require(september.category == oldCategory && september.categorySource == .learned)
            try #require(current.category == oldCategory && current.categorySource == .learned)
            try #require(sibling.category == CategoryCatalog.savings && sibling.categorySource == .learned)
            try await expectExpenses(phone, september: pastExpense,
                                     october: oldCategory == CategoryCatalog.savings ? 0 : 17.75)

            let correction = try await phone.switchCategory(id: current.id, to: "Hobbies")
            #expect(correction.followUp == nil)
            #expect(try await phone.payment(current.id)?.categorySource == .single)
            let remainingRules = ["sumup": CategoryCatalog.savings]
            #expect(try await phone.ledger.learned() == remainingRules)
            try await expectExpenses(phone, september: pastExpense, october: 17.75)

            let next = ImportAttempt(file: PhoneTest.vrBank([
                ("10.10.2025", "Klarna", "Clay tools", -2925),
                ("11.10.2025", "SumUp", "Backing board", -3100),
            ], name: "workshop-later.csv"))
            try #require(try await phone.importFiles(attempts: [next]).first?.added == 2)
            let new = try await payment(-29.25, at: phone)
            #expect(new.category == nil && new.categorySource == .none)
            #expect(try await payment(-31, at: phone).category == CategoryCatalog.savings)
            try await expectExpenses(phone, september: pastExpense, october: 47)

            let beforeRetry = try await phone.ledger.payments()
            let replay = try #require(try await phone.importFiles(attempts: [first]).first)
            #expect(replay.replayedAttempt)
            #expect(try await phone.ledger.payments() == beforeRetry)
            try await expectExpenses(phone, september: pastExpense, october: 47)

            let defaults = PhoneTest.defaults()
            defaults.set("previous engine", forKey: PhoneBackend.learnedVersionKey)
            let updated = PhoneBackend(ledger: phone.ledger, engine: phone.engine, defaults: defaults)
            updated.today = { "2025-10-27" }
            try await updated.load()
            #expect(defaults.string(forKey: PhoneBackend.learnedVersionKey) == (try PhoneBackend.bundledEngineVersion()))
            #expect(try await updated.ledger.payments() == beforeRetry)
            #expect(try await updated.ledger.learned() == remainingRules)
            try await expectExpenses(updated, september: pastExpense, october: 47)

            let restored = try await PhoneTest.backend()
            try await restored.restore(try await updated.export().encoded())
            #expect(try await restored.ledger.payments() == beforeRetry)
            #expect(try await restored.ledger.learned() == remainingRules)
            try await expectExpenses(restored, september: pastExpense, october: 47)

            try await restored.deleteImport(next.id, plan: restored.deletionPlan(next.id))
            #expect(try await restored.payment(september.id) == september)
            #expect(try await restored.payment(sibling.id) == sibling)
            #expect(try await restored.ledger.learned() == remainingRules)
            try await expectExpenses(restored, september: pastExpense, october: 17.75)
        }
    }

    @Test(arguments: [CategoryFollowUpAnswer.onlySelected, .newPayments, .all],
          ["Savings & investing", "Own transfers"])
    func exclusionAnswersAffectOnlyTheExactSpelling(answer: CategoryFollowUpAnswer, name: String) async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let phone = try await PhoneTest.backend(chosen: ["household", "hobbies"])
            _ = try await phone.importFiles([PhoneTest.vrBank([
                ("01.10.2025", amber, "Ink", -1000),
                ("02.10.2025", amber, "Nib", -2000),
                ("03.10.2025", amber, "Roller", -3000),
                ("04.10.2025", copper, "Easel", -4000),
                ("05.10.2025", silver, "Canvas", -5000),
            ])])
            let selected = try await payment(-10, at: phone)
            let unsorted = try await payment(-20, at: phone)
            let sorted = try await payment(-30, at: phone)
            let alternate = try await payment(-40, at: phone)
            let third = try await payment(-50, at: phone)
            try #require(unsorted.category == nil && alternate.category == nil && third.category == nil)
            try await phone.ledger.setCategory(sorted.id, category: "household", source: .starter)
            let before = try await phone.ledger.export(on: .distantPast)
            let category = name == "Own transfers" ? CategoryCatalog.ownTransfers : CategoryCatalog.savings
            #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 150)

            let change = try await phone.switchCategory(ids: [selected.id], to: name)
            let question = try #require(change.followUp)
            #expect(question.count == 2 && question.unsortedCount == 1)
            #expect(question.wording.allTitle(language: .english) == "All 3")
            #expect(question.wording.offersNewPayments)
            #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 140)
            if answer != .onlySelected {
                let applied = try await question.apply(answer)
                #expect(applied.changed.bankPayments == (answer == .all ? 2 : 1))
            }

            #expect(try await phone.payment(selected.id)?.category == category)
            #expect(try await phone.payment(selected.id)?.categorySource == (answer == .onlySelected ? .single : .manual))
            #expect(try await phone.payment(unsorted.id)?.category == (answer == .onlySelected ? nil : category))
            #expect(try await phone.payment(sorted.id)?.category == (answer == .all ? category : "household"))
            #expect(try await phone.payment(alternate.id) == alternate)
            #expect(try await phone.payment(third.id) == third)
            let expected: Double = answer == .all ? 90 : answer == .newPayments ? 120 : 140
            #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == expected)
            let rules = answer == .onlySelected ? [:] : ["vellum amber atelier": category]
            #expect(try await phone.ledger.learned() == rules)

            let restored = try await PhoneTest.backend()
            let backup = try await phone.export().beforeHomeCurrency(schema: 12)
            try await restored.restore(backup.encoded())
            #expect(try await restored.ledger.learned() == rules)
            _ = try await restored.importFiles([PhoneTest.vrBank([
                ("14.10.2025", amber, "Second nib", -600),
                ("15.10.2025", copper, "Second easel", -700),
            ], name: "atelier-later.csv")])
            #expect(try await payment(-6, at: restored).category == (answer == .onlySelected ? nil : category))
            #expect(try await payment(-7, at: restored).category == nil)
            #expect(try await restored.dashboard().byMonth["2025-10"]?.expense == expected + 7 + (answer == .onlySelected ? 6 : 0))

            #expect(try await change.undo.perform() == .undone)
            #expect(try await phone.ledger.export(on: .distantPast) == before)
            #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 150)
        }
    }

    @Test func aCountedChoiceReachesAThirdSpellingAndKeepsTheExactExclusion() async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let phone = try await PhoneTest.backend(chosen: ["household", "hobbies"])
            try await phone.ledger.remember(["vellum amber atelier": CategoryCatalog.ownTransfers])
            _ = try await phone.importFiles([PhoneTest.vrBank([
                ("01.10.2025", amber, "Ink", -1000),
                ("02.10.2025", copper, "Easel", -2700),
                ("03.10.2025", silver, "Canvas", -4300),
            ])])
            let hidden = try await payment(-10, at: phone)
            let selected = try await payment(-27, at: phone)
            let other = try await payment(-43, at: phone)
            try #require(hidden.category == CategoryCatalog.ownTransfers && hidden.categorySource == .learned)
            let result = try await phone.switchCategory(ids: [selected.id], to: "Hobbies")
            let question = try #require(result.followUp)
            #expect(question.count == 1 && question.unsortedCount == 1)
            #expect(try await question.apply().changed.bankPayments == 1)
            #expect(try await phone.payment(other.id)?.category == "hobbies")
            #expect(try await phone.payment(hidden.id) == hidden)
            #expect(try await phone.ledger.learned()["vellum amber atelier"] == CategoryCatalog.ownTransfers)
            #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 70)

            _ = try await phone.importFiles([PhoneTest.vrBank([
                ("11.10.2025", amber, "More ink", -700),
                ("12.10.2025", silver, "More canvas", -1100),
            ])])
            #expect(try await payment(-7, at: phone).category == CategoryCatalog.ownTransfers)
            #expect(try await payment(-11, at: phone).category == "hobbies")
            #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 81)
        }
    }

    /// Removing a category of the person's own takes its rules with it (a built-in one keeps them).
    @Test func aRemovedCategoryLeavesAnExactManualCorrectionToRebuild() async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let phone = try await PhoneTest.backend(chosen: ["household"])
            let own = try await phone.addCustom(named: "Fictional Craft", side: .spend)
            _ = try await phone.importFiles([PhoneTest.vrBank([
                ("01.10.2025", amber, "Inkwell", -1400),
                ("02.10.2025", copper, "Easel", -1900),
            ])])
            let selected = try await payment(-14, at: phone)
            let old = try await phone.switchCategory(id: selected.id, to: "Fictional Craft")
            try await #require(old.followUp).apply()
            try #require(try await phone.payment(selected.id)?.categorySource == .manual)
            _ = try await phone.unchoose(own, moveTo: CategoryCatalog.savings)
            try #require(try await phone.payment(selected.id)?.category == CategoryCatalog.savings)
            try #require(try await phone.payment(selected.id)?.categorySource == .manual)
            try #require(try await phone.ledger.learned().isEmpty)
            // An exact counted rule already exists on the other spelling.
            try await phone.ledger.remember(["vellum copper atelier": "household"])
            let before = try await phone.ledger.payments()
            #expect(try await phone.dashboard().total.expense == 0)

            let restored = try await PhoneTest.backend()
            try await restored.restore(try await phone.export().encoded())
            #expect(try await restored.ledger.payments() == before)
            #expect(try await restored.dashboard().total.expense == 0)
            #expect(try await restored.ledger.learned() == [
                "vellum amber atelier": CategoryCatalog.savings, "vellum copper atelier": "household",
            ])
            _ = try await restored.importFiles([PhoneTest.vrBank([
                ("11.10.2025", amber, "Spare inkwell", -800),
                ("12.10.2025", copper, "Spare easel", -1200),
            ])])
            #expect(try await payment(-8, at: restored).category == CategoryCatalog.savings)
            #expect(try await payment(-12, at: restored).category == "household")
            #expect(try await restored.dashboard().total.expense == 12)
        }
    }

    @Test func anUnavailableExactRuleBlocksAnInheritedCountedChoice() async throws {
        let phone = try await PhoneTest.backend(chosen: ["hobbies"])
        try await phone.ledger.remember([
            "vellum amber atelier": "hobbies", "vellum copper atelier": "household",
        ])
        _ = try await phone.importFiles([PhoneTest.vrBank([
            ("01.10.2025", amber, "Ink", -1300),
            ("02.10.2025", copper, "Easel", -2100),
            ("03.10.2025", silver, "Canvas", -3400),
        ])])
        #expect(try await payment(-13, at: phone).category == "hobbies")
        #expect(try await payment(-21, at: phone).category == nil)
        #expect(try await payment(-34, at: phone).category == "hobbies")
        #expect(try await phone.learnedCategory(forShop: copper) == nil)
        #expect(try await phone.learnedCategory(forShop: silver) == "hobbies")
        #expect(try await phone.dashboard().byMonth["2025-10"]?.expense == 68)
    }

    @Test func aQuickSortCardTeachesEachExactSpellingShownOnIt() async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let phone = try await PhoneTest.backend()
            phone.setOwnNames(true)
            _ = try await phone.importFiles([PhoneTest.vrBank([
                ("01.10.2025", amber, "Ink", -1300),
                ("02.10.2025", copper, "Easel", -2100),
                ("03.10.2025", silver, "Canvas", -3400),
            ])])
            let first = try await payment(-13, at: phone)
            let second = try await payment(-21, at: phone)
            let third = try await payment(-34, at: phone)
            _ = try await phone.rename(id: first.id, name: "Binder work", scope: .payment)
            _ = try await phone.rename(id: second.id, name: "Binder work", scope: .payment)
            _ = try await phone.rename(id: third.id, name: "Framing work", scope: .payment)
            let before = try await phone.ledger.export(on: .distantPast)
            let store = DashboardStore(phone: phone)
            await store.reload()
            let group = try #require(store.quickSortGroups.first { $0.ids == [first.id, second.id] })
            let flow = QuickSortFlow(store: store, groups: [group])
            await flow.prepare()
            let card = try #require(flow.card)
            await card.sort("Savings & investing")
            #expect(card.saveError == nil && flow.sortedPayments == 2)
            #expect(try await phone.payment(third.id)?.category == nil)
            #expect(try await phone.ledger.learned() == [
                "vellum amber atelier": CategoryCatalog.savings, "vellum copper atelier": CategoryCatalog.savings,
            ])
            #expect(try await phone.dashboard().total.expense == 34)

            let restored = try await PhoneTest.backend()
            try await restored.restore(try await phone.export().encoded())
            _ = try await restored.importFiles([PhoneTest.vrBank([
                ("11.10.2025", amber, "More ink", -800),
                ("12.10.2025", copper, "More easels", -1200),
                ("13.10.2025", silver, "More canvas", -1800),
            ])])
            #expect(try await payment(-8, at: restored).category == CategoryCatalog.savings)
            #expect(try await payment(-12, at: restored).category == CategoryCatalog.savings)
            #expect(try await payment(-18, at: restored).category == nil)
            #expect(try await restored.dashboard().total.expense == 52)

            await flow.undo()
            #expect(try await phone.ledger.export(on: .distantPast) == before)
            #expect(try await phone.dashboard().total.expense == 68)
        }
    }

    private func payment(_ amount: Double, at phone: PhoneBackend) async throws -> LedgerPayment {
        try #require(try await phone.ledger.payments().first { $0.amountValue == amount })
    }

    private func expectExpenses(_ phone: PhoneBackend, september: Double, october: Double) async throws {
        let dashboard = try await phone.dashboard()
        #expect(dashboard.byMonth["2025-09"]?.expense == september)
        #expect(dashboard.byMonth["2025-10"]?.expense == october)
        #expect(dashboard.total.expense == september + october)
    }
}
