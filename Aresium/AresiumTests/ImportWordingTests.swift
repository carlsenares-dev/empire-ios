import Foundation
import Testing
@testable import Aresium

struct ImportWordingTests {
    // MARK: - deleting an import

    @Test func everyDeletionLineSaysWhatHappensWithItsPlural() {
        var one = Self.plan(deleted: ["a"], categories: 1, names: 1, joined: 1, declined: 1, paidFrom: 1, paybacks: 1,
                            marks: 1, resorted: 1)
        one.retainedCounted = ["b"]
        one.retainedLeftOut = ["c"]
        one.newlyLeftOut = ["c"]
        one.provisionalReceipts = 1
        one.losesTypedBalance = true
        let words = ImportPresentation.deletion(one, earlier: false, language: .english)
        #expect(words.headline == "1 payment will be deleted.")
        #expect(words.items == [
            "1 payment will stay in the numbers: another import has it too.",
            "1 payment will be kept outside the numbers: only left-out imports have it.",
            "1 payment will leave the numbers: only left-out imports still have it.",
            "1 receipt will count as spending on its own while it waits.",
            "The balance you typed for this account will be removed.",
            "1 payment you turned down with “None of these” will be forgotten.",
            "The category you chose for 1 payment will be lost.",
            "The name you gave 1 payment will be lost.",
            "1 receipt will wait for its payment again.",
            "1 cash entry will go back to Automatic for Paid from.",
            "1 payback link will be removed.",
            "1 choice you made on fixed costs or regular income will be removed.",
            "1 payment in another import will change category.",
        ])

        var many = Self.plan(deleted: ["a", "b"], categories: 2, names: 3, joined: 2, declined: 2, paidFrom: 2,
                             paybacks: 2, marks: 2, resorted: 2)
        many.retainedCounted = ["c", "d"]
        many.retainedLeftOut = ["e", "f", "g"]
        many.newlyLeftOut = ["e", "f"]
        many.provisionalReceipts = 2
        let plural = ImportPresentation.deletion(many, earlier: true, language: .english)
        #expect(plural.headline == "2 payments will be deleted.")
        #expect(plural.items == [
            "2 payments will stay in the numbers: another import has them too.",
            "3 payments will be kept outside the numbers: only left-out imports have them.",
            "2 payments will leave the numbers: only left-out imports still have them.",
            "2 receipts will count as spending on their own while they wait.",
            "2 payments you turned down with “None of these” will be forgotten.",
            "The categories you chose for 2 payments will be lost.",
            "The names you gave 3 payments will be lost.",
            "2 receipts will wait for a payment again.",
            "2 cash entries will go back to Automatic for Paid from.",
            "2 payback links will be removed.",
            "2 choices you made on fixed costs or regular income will be removed.",
            "2 payments in other imports will change category.",
        ])
        #expect(plural.warning == "This can remove years of bookings for this account.")
        #expect(plural.note == "Your files stay where they are. Importing them again brings back the payments. Your edits will be lost.")
    }

    @Test func noPaymentDeletedSaysOnlyTheImportGoes() {
        let words = ImportPresentation.deletion(Self.plan(), earlier: false, language: .english)
        #expect(words.headline == "Only the import will be removed: no payment will be deleted.")
        #expect(words.items.isEmpty && words.note == nil && words.warning == nil)
    }

    @Test func germanDeletionLines() {
        var plan = Self.plan(deleted: ["a"], categories: 2, declined: 3)
        plan.retainedCounted = ["b", "c"]
        plan.newlyLeftOut = ["d"]
        plan.retainedLeftOut = ["d"]
        let words = ImportPresentation.deletion(plan, earlier: false, language: .german)
        #expect(words.headline == "1 Buchung wird gelöscht.")
        #expect(words.items == [
            "2 Buchungen zählen weiter mit: Ein anderer Import hat sie auch.",
            "1 Buchung bleibt, zählt aber nicht mit: Nur ausgelassene Importe haben sie.",
            "1 Buchung zählt nicht mehr mit: Nur ausgelassene Importe haben sie noch.",
            "3 Buchungen, die du mit „Keine davon“ abgelehnt hast, werden vergessen.",
            "Die Kategorien, die du für 2 Buchungen gewählt hast, gehen verloren.",
        ])
        plan = Self.plan(deleted: ["a"], declined: 1)
        #expect(ImportPresentation.deletion(plan, earlier: false, language: .german).items
                == ["1 Buchung, die du mit „Keine davon“ abgelehnt hast, wird vergessen."])
    }

    @Test func theLineAboutStayingPaymentsNamesTheOtherImports() throws {
        func record(_ day: Int, leftOut: Bool = false, earlier: Bool = false) -> LedgerImport {
            var record = LedgerImport(id: UUID(), account: "fictional-bank", fileName: "fictional.csv",
                                      importedAt: Date(timeIntervalSince1970: 1_760_000_000 + Double(day) * 86_400), earlier: earlier,
                                      newCount: 1, alreadyCount: 0, markedCount: 0)
            record.isLeftOut = leftOut
            return record
        }
        func line(_ count: Int, _ others: [LedgerImport], _ language: AppLanguage = .english) -> String? {
            var plan = Self.plan(deleted: ["a"])
            plan.retainedCounted = Set((0..<count).map { "kept\($0)" })
            plan.retainedIn = others
            return ImportPresentation.deletion(plan, earlier: false, names: ImportNames(others), language: language).items.first
                .map { $0.replacingOccurrences(of: "\u{a0}", with: " ") }
        }
        let (a, b, c, d) = (record(0), record(1), record(2), record(3))
        #expect(line(1, [a]) == "1 payment will stay in the numbers: “Import 9 Oct 2025” has it too.")
        #expect(line(3, [a]) == "3 payments will stay in the numbers: “Import 9 Oct 2025” has them too.")
        #expect(line(1, [b, a]) == "1 payment will stay in the numbers: “Import 10 Oct 2025” and “Import 9 Oct 2025” have it too.")
        #expect(line(3, [b, a]) == "3 payments will stay in the numbers: “Import 10 Oct 2025” and “Import 9 Oct 2025” have them too.")
        #expect(line(3, [d, c, b, a])
            == "3 payments will stay in the numbers: “Import 12 Oct 2025”, “Import 11 Oct 2025” and 2 more have them too.")
        #expect(line(1, [a], .german) == "1 Buchung zählt weiter mit: „Import 9. Okt. 2025“ hat sie auch.")
        #expect(line(3, [a], .german) == "3 Buchungen zählen weiter mit: „Import 9. Okt. 2025“ hat sie auch.")
        #expect(line(3, [b, a], .german)
            == "3 Buchungen zählen weiter mit: „Import 10. Okt. 2025“ und „Import 9. Okt. 2025“ haben sie auch.")
        #expect(line(1, [c, b, a], .german)
            == "1 Buchung zählt weiter mit: „Import 11. Okt. 2025“, „Import 10. Okt. 2025“ und 1 weiterer haben sie auch.")
        #expect(line(3, [record(0, earlier: true)]) == "3 payments will stay in the numbers: “Earlier imports” has them too.")
        // A left-out import keeps nothing in the numbers; without a name today's line stays.
        #expect(line(3, [record(1, leftOut: true), a]) == "3 payments will stay in the numbers: “Import 9 Oct 2025” has them too.")
        #expect(line(3, [record(1, leftOut: true)]) == "3 payments will stay in the numbers: another import has them too.")
        #expect(line(1, []) == "1 payment will stay in the numbers: another import has it too.")
        #expect(line(0, [a]) == nil)
    }

    @Test func theLineAboutPaymentsLeftOutNamesTheirFiles() {
        func line(_ count: Int, _ files: [String], _ language: AppLanguage = .english) -> String? {
            var plan = Self.plan(deleted: ["a"])
            plan.missedCount = count
            plan.missedBy = files.enumerated().map { index, file in
                LedgerImport(id: UUID(), account: "fictional-bank", fileName: file,
                             importedAt: Date(timeIntervalSince1970: 1_760_000_000 - Double(index) * 86_400), earlier: false,
                             newCount: 1, alreadyCount: 0, markedCount: 0)
            }
            return ImportPresentation.deletion(plan, earlier: false, language: language).items.first
                .map { $0.replacingOccurrences(of: "\u{a0}", with: " ") }
        }
        let files = ["june.csv", "may.csv", "april.csv", "march.csv"]
        #expect(line(1, ["march.csv"]) == "1 payment was left out of “march.csv” because it is here. Import that file again afterwards.")
        #expect(line(60, ["march.csv"]) == "60 payments were left out of “march.csv” because they are here. Import that file again afterwards.")
        #expect(line(60, Array(files.prefix(2)))
            == "60 payments were left out of “june.csv” and “may.csv” because they are here. Import those files again afterwards.")
        #expect(line(60, Array(files.prefix(3)))
            == "60 payments were left out of “june.csv”, “may.csv” and 1 more file because they are here. Import those files again afterwards.")
        #expect(line(60, files)
            == "60 payments were left out of “june.csv”, “may.csv” and 2 more files because they are here. Import those files again afterwards.")
        #expect(line(1, ["march.csv"], .german)
            == "1 Buchung wurde aus „march.csv“ weggelassen, weil sie hier steht. Importiere diese Datei danach noch einmal.")
        #expect(line(60, ["march.csv"], .german)
            == "60 Buchungen wurden aus „march.csv“ weggelassen, weil sie hier stehen. Importiere diese Datei danach noch einmal.")
        #expect(line(60, Array(files.prefix(2)), .german)
            == "60 Buchungen wurden aus „june.csv“ und „may.csv“ weggelassen, weil sie hier stehen. Importiere diese Dateien danach noch einmal.")
        #expect(line(60, Array(files.prefix(3)), .german)
            == "60 Buchungen wurden aus „june.csv“, „may.csv“ und 1 weiteren Datei weggelassen, weil sie hier stehen. Importiere diese Dateien danach noch einmal.")
        #expect(line(60, files, .german)
            == "60 Buchungen wurden aus „june.csv“, „may.csv“ und 2 weiteren Dateien weggelassen, weil sie hier stehen. Importiere diese Dateien danach noch einmal.")
        // A bank that gives every file the same name: their imports' names tell them apart.
        #expect(line(60, ["export.csv", "export.csv"])
            == "60 payments were left out of “Import 9 Oct 2025” and “Import 8 Oct 2025” because they are here. Import those files again afterwards.")
        #expect(line(0, []) == nil)
    }

    // MARK: - the result

    @Test func theResultSaysWhatDiffersAndNothingElse() {
        func result(_ kept: Int, _ twins: Int, _ changed: Int) -> PhoneImportResult {
            PhoneImportResult(name: "a.csv", added: 1, keptOtherCurrency: kept, sameDayOtherCurrency: twins, changedAmount: changed)
        }
        #expect(ImportWording.differences([result(0, 0, 0)], language: .english).isEmpty)
        #expect(ImportBanner(success: true, results: [result(0, 0, 0)]).differences(language: .german).isEmpty)
        #expect(ImportWording.differences([result(1, 1, 1)], language: .english)
            == ["1 already there in another currency", "1 has a twin in another currency on the same day",
                "1 already there with another day or amount"])
        // Over all files of the import.
        #expect(ImportWording.differences([result(1, 2, 0), result(2, 0, 3)], language: .english)
            == ["3 already there in another currency", "2 have a twin in another currency on the same day",
                "3 already there with another day or amount"])
        #expect(ImportWording.differences([result(3, 2, 1)], language: .german)
            == ["3 schon da, in anderer Währung", "2 mit Zwilling in anderer Währung am selben Tag", "1 schon da, mit anderem Datum oder Betrag"])
        #expect(ImportWording.differences([PhoneImportResult(name: "a.csv", added: 2, newOnImportedDays: 1),
                                           PhoneImportResult(name: "b.csv", added: 1, newOnImportedDays: 1)], language: .english)
            == ["2 new on days you had already imported"])
        #expect(ImportWording.differences([PhoneImportResult(name: "a.csv", added: 2, newOnImportedDays: 2)], language: .german)
            == ["2 neu an Tagen, die du schon importiert hattest"])
        #expect(ImportWording.differences([result(0, 1, 0)], language: .german) == ["1 mit Zwilling in anderer Währung am selben Tag"])
        // The counts leave the summary as it was.
        #expect(ImportWording.summary([result(3, 2, 1)], language: .english) == "1 new, 0 already there, 0 sorted, 0 not sorted")
    }

    // MARK: - removing a copy

    @Test func theMergeSaysWhatComesBackWithThePaymentKept() throws {
        var effects = Self.plan(categories: 1)
        effects.retainedCounted = ["copy"]
        var kept = LedgerPayment(id: "kept", account: "fictional-bank", source: "bank", externalId: "kept",
                                 bookingDate: "2025-10-01", amount: "-20.00", currency: "EUR", text: "Fictional purchase",
                                 categorySource: .none, extraCategories: [], sequence: 1)
        kept.counterparty = "Fictional Café"
        let returning = ImportMergeReactivation(
            payment: kept, joinedReceipt: nil,
            paybacks: [ImportPaybackRemoval(payer: "p1", expense: "kept"), ImportPaybackRemoval(payer: "p2", expense: "kept")],
            paidFromReceipts: [],
            fixedCostMarks: [FixedCostMark(key: "fictional café", side: .expenses, cadence: .monthly, anchor: "kept")])
        let lines = ImportPresentation.merge(ImportMergePlan(copyID: "copy", candidateID: "kept", effects: effects,
                                                             reactivation: returning), list: nil, language: .english)
        #expect(lines.count == 5)
        #expect(lines[0] == "1 payment will stay in the numbers: another import has it too.")
        #expect(lines[1] == "The category you chose for 1 payment will be lost.")
        #expect(lines[2].hasPrefix("The payment you keep comes back into the numbers: Fictional Café, "))
        #expect(lines[2].hasSuffix(", Not sorted."))
        #expect(lines[3] == "2 payments that paid it back count against it again.")
        #expect(lines[4] == "It is taken out of fixed costs again, as you chose.")

        let income = LedgerPayment(id: "in", account: "fictional-bank", source: "bank", externalId: "in",
                               bookingDate: "2025-10-01", amount: "20.00", currency: "EUR", text: "Fictional refund",
                               categorySource: .none, extraCategories: [], sequence: 2)
        let paysBack = ImportMergeReactivation(payment: income, joinedReceipt: nil,
                                               paybacks: [ImportPaybackRemoval(payer: "in", expense: "e1")],
                                               paidFromReceipts: [], fixedCostMarks: [])
        let german = ImportPresentation.merge(ImportMergePlan(copyID: "copy", candidateID: "in", effects: Self.plan(),
                                                              reactivation: paysBack), list: nil, language: .german)
        #expect(german.count == 2)
        #expect(german[0].hasPrefix("Die Buchung, die bleibt, zählt wieder mit: Fictional refund, "))
        #expect(german[1] == "Sie zahlt wieder 1 Ausgabe zurück.")
    }

    // MARK: - leaving an import out

    @Test(arguments: [
        (false, 25, 23, "Leaving it out takes 23 of its 25 payments out of the numbers. Other imports keep the rest in."),
        (false, 25, 25, "Leaving it out takes all 25 of its payments out of the numbers."),
        (false, 1, 1, "Leaving it out takes its payment out of the numbers."),
        (false, 4, 0, "Its payments stay in the numbers when it is left out: other imports have them too."),
        (true, 25, 23, "Taking it back in brings 23 of its 25 payments back into the numbers. Other imports already count the rest."),
        (true, 25, 25, "Taking it back in brings all 25 of its payments back into the numbers."),
        (true, 1, 1, "Taking it back in brings its payment back into the numbers."),
        (true, 4, 0, "Its payments count already: other imports have them too."),
        (true, 0, 0, "It has no payments."),
    ])
    func theLineAboveTheButtonSaysWhatItDoes(leftOut: Bool, members: Int, moving: Int, expected: String) {
        #expect(ImportPresentation.transition(Self.entry(leftOut: leftOut, members: members, moving: moving),
                                              language: .english) == expected)
    }

    @Test func germanLineAboveTheButton() {
        #expect(ImportPresentation.transition(Self.entry(leftOut: false, members: 25, moving: 23), language: .german)
            == "Lässt du ihn aus, zählen 23 seiner 25 Buchungen nicht mehr mit. Die übrigen zählen über andere Importe weiter.")
        #expect(ImportPresentation.transition(Self.entry(leftOut: true, members: 1, moving: 1), language: .german)
            == "Nimmst du ihn wieder auf, zählt seine Buchung wieder mit.")
    }

    // MARK: - the list's problems

    @Test func theListsProblemLinesHaveTheirPlurals() {
        #expect(ImportPresentation.damagedMemberships(1, language: .english)
            == "1 payment is outside the numbers: which import it came from can’t be read.")
        #expect(ImportPresentation.damagedMemberships(3, language: .english)
            == "3 payments are outside the numbers: which imports they came from can’t be read.")
        #expect(ImportPresentation.unreadableBalances(1, language: .english)
            == "Export is blocked: a balance can’t be read on 1 entry.")
        #expect(ImportPresentation.unreadableBalances(4, language: .german)
            == "Exportieren ist blockiert: Bei 4 Einträgen lassen sich Kontostände nicht lesen.")
    }

    // MARK: - made-up plans

    private static func plan(deleted: Set<String> = [], categories: Int = 0, names: Int = 0, joined: Int = 0,
                             declined: Int = 0, paidFrom: Int = 0, paybacks: Int = 0, marks: Int = 0,
                             resorted: Int = 0) -> ImportDeletionPlan {
        ImportDeletionPlan(id: UUID(), token: LedgerRevision(ledger: UUID(), revision: 1), deleted: deleted, shared: 0,
                           categories: categories, names: names, joinedReceipts: joined, declinedPayments: declined,
                           paidFromReferences: paidFrom, paybacks: paybacks, fixedCostMarks: marks, resorted: resorted,
                           resortedPaybacks: [])
    }

    private static func entry(leftOut: Bool, members: Int, moving: Int) -> ImportListEntry {
        var record = LedgerImport(id: UUID(), account: "fictional-bank", fileName: "fictional.csv",
                                  importedAt: Date(timeIntervalSinceReferenceDate: 0), earlier: false, newCount: members,
                                  alreadyCount: 0, markedCount: 0)
        record.isLeftOut = leftOut
        return ImportListEntry(record: record, accountName: "Fictional Bank", firstDay: nil, lastDay: nil, openMarks: 0,
                               memberCount: members, transitionCount: moving)
    }
}
