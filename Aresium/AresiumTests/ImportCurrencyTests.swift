import Foundation
import Testing
@testable import Aresium

/// Files that overlap and imports that are deleted, where payments are in more than one currency.
@MainActor
@Suite(.serialized)
struct ImportCurrencyTests {
    private typealias T = HomeTest

    private func row(_ id: String, _ currency: String = "EUR", _ amount: String = "-20.00", day: String = T.day,
                     name: String? = "Fictional Shop", text: String = "Fictional purchase", balance: String? = nil,
                     raw: JSONValue? = nil, checked: Bool? = nil) -> BankTxn {
        BankTxn(externalId: id, bookingDate: day, amount: amount, balance: balance, currency: currency, description: text,
                counterparty: name, raw: raw, balanceChecked: checked)
    }

    private func add(_ rows: [BankTxn], to phone: PhoneBackend, as id: UUID = UUID(), account: LedgerAccount = T.account,
                     format: String = "csv", at date: Date = .now) async throws -> AddedPayments {
        try await phone.ledger.add(BankFile(format: format, transactions: rows), account: account, fileName: "fictional.csv",
                                   attemptID: id, at: date)
    }

    private func key(_ id: String) -> String { LedgerPayment.key(account: T.account.id, source: "bank", externalId: id) }

    /// The payment that holds this key now, if there is one.
    private func holder(of id: String, in phone: PhoneBackend) async throws -> LedgerPayment? {
        try await phone.ledger.allStoredPayments().first { $0.keyImports?[key(id)] != nil }
    }

    private func delete(_ id: UUID, from phone: PhoneBackend) async throws {
        try await phone.deleteImport(id, plan: phone.deletionPlan(id))
    }

    /// Another store with this one's backup; the two hold the same.
    private func restored(_ phone: PhoneBackend) async throws -> PhoneBackend {
        let backup = try await phone.export()
        let other = try await PhoneCountingTests.backend(engine: phone.engine)
        try await other.restore(backup.encoded())
        #expect(try await other.export() == backup, "the backup comes back as something else")
        return other
    }

    /// One payment in euros with two keys, "original" and "alias", each from an import of its own.
    private func withTwoKeys(chosen: [String] = [], first: UUID = UUID(), copy: UUID = UUID()) async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend(chosen: chosen)
        _ = try await add([row("original")], to: phone, as: first)
        let matched = try await add([row("alias")], to: phone, as: copy)
        try #require(matched.already == 1 && matched.added == 0,
                     "the second row is not matched: \(matched.already) there, \(matched.added) added")
        return phone
    }

    // MARK: a file that separates a payment

    @Test(arguments: [false, true], [false, true])
    func aFileWithTheSecondRowInAnotherCurrencyIsRefusedWhole(aliasFirst: Bool, corrected: Bool) async throws {
        let phone = try await withTwoKeys()
        let before = try await phone.export().encoded(), token = await phone.ledger.batchObserver().token
        let dollars = corrected ? row("alias", "USD", "-25.00", day: "2025-10-12") : row("alias", "USD")
        let rows = [row("original"), dollars, row("new", "EUR", "-7.00", name: "Fictional Isle")]
        let attempt = UUID()
        await #expect(throws: LedgerError.importDisagrees) {
            try await add(aliasFirst ? [rows[1], rows[0], rows[2]] : rows, to: phone, as: attempt)
        }
        #expect(try await phone.export().encoded() == before, "the refused file changed the store")
        #expect(await phone.ledger.batchObserver().token == token, "the refused file saved something")
        // The attempt is not used up: in one currency the same file goes in.
        let next = try await add([row("original"), row("alias"), rows[2]], to: phone, as: attempt)
        #expect(next.added == 2 && next.already == 1, "\(next.added) added, \(next.already) there")
    }

    /// Which of a payment's three keys a file has, and which of the two rows is in another currency than the payment.
    nonisolated struct Disagreement: CaseIterable, CustomTestStringConvertible {
        let keys: [String], other: Int, reversed: Bool, currency: String, foreign: String
        var testDescription: String { "\(keys), \(keys[other]) in \(foreign)\(reversed ? ", reversed" : "")" }

        static let allCases = [["original", "alias"], ["alias", "third"]].flatMap { keys in
            [0, 1].flatMap { other in
                [false, true].flatMap { reversed in
                    [("EUR", "USD"), ("USD", "EUR")].map {
                        Disagreement(keys: keys, other: other, reversed: reversed, currency: $0.0, foreign: $0.1)
                    }
                }
            }
        }
    }

    /// One payment that three imports gave a key each.
    private func withThreeKeys(_ currency: String) async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend()
        for key in ["original", "alias", "third"] { _ = try await add([row(key, currency)], to: phone) }
        let payments = try await phone.ledger.allStoredPayments()
        try #require(payments.count == 1 && payments[0].keyImports?.count == 3, "the made-up files don't overlap")
        return phone
    }

    @Test(arguments: Disagreement.allCases)
    func neitherTheOrderNorTheKeyDecidesARefusal(_ file: Disagreement) async throws {
        let phone = try await withThreeKeys(file.currency)
        let before = try await phone.export().encoded(), token = await phone.ledger.batchObserver().token
        let rows = file.keys.indices.map { row(file.keys[$0], $0 == file.other ? file.foreign : file.currency) }
        await #expect(throws: LedgerError.importDisagrees) {
            try await add(file.reversed ? rows.reversed() : rows, to: phone)
        }
        #expect(try await phone.export().encoded() == before, "the refused file changed the store")
        #expect(await phone.ledger.batchObserver().token == token, "the refused file saved something")
        // Alone, the same row separates nothing: the stored payment is kept as it is.
        let alone = try await add([rows[file.other]], to: phone)
        #expect(alone.added == 0 && alone.already == 1 && alone.keptOtherCurrency == 1, "\(alone)")
        #expect(try await phone.ledger.allStoredPayments().map(\.currency) == [file.currency])
    }

    @Test(arguments: ["original", "alias"], [false, true])
    func aKeyTwiceInAFileInTwoCurrenciesSeparatesNothing(twice: String, foreignFirst: Bool) async throws {
        let phone = try await withThreeKeys("EUR")
        let before = try await phone.export().encoded()
        let rows = [row("original"), row("alias")], dollars = row(twice, "USD")
        await #expect(throws: LedgerError.importDisagrees) {
            try await add(foreignFirst ? [dollars] + rows : rows + [dollars], to: phone)
        }
        #expect(try await phone.export().encoded() == before, "the refused file changed the store")
    }

    @Test(arguments: [" eur ", ""]) func anotherSpellingOfTheCurrencyIsNoOther(currency: String) async throws {
        let phone = try await withTwoKeys()
        let result = try await add([row("original"), row("alias", currency)], to: phone)
        #expect(result.added == 1 && result.already == 1 && result.keptOtherCurrency == 0,
                "\(result.added) added, \(result.already) there, \(result.keptOtherCurrency) in another currency")
        _ = try await restored(phone)
    }

    @Test(arguments: [("EUR", "USD"), ("USD", "EUR")])
    func onlyTheFileThatDisagreesFails(riverCurrency: String, novelCurrency: String) async throws {
        func file(_ name: String, _ rows: [(day: String, text: String, currency: String)]) -> ImportFile {
            let header = "IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"
            let lines = rows.map { ";\($0.day);\($0.day);Fictional Shop;Kartenzahlung;\($0.text);20,00;\($0.currency);S;" }
            return ImportFile(name: name, data: Data(([header] + lines).joined(separator: "\n").appending("\n").utf8))
        }
        let phone = try await PhoneCountingTests.backend()
        let river = (day: "01.10.2025", text: "River card", currency: "EUR")
        let novel = (day: "01.10.2025", text: "Novel order", currency: "EUR")
        let earlier = try await phone.importFiles([file("one.csv", [river]), file("two.csv", [novel])])
        #expect(earlier.map(\.added) == [1, 0] && earlier.map(\.already) == [0, 1],
                "the made-up files don't overlap: \(earlier.map(\.added)) added, \(earlier.map(\.already)) there")
        let results = try await phone.importFiles([
            file("before.csv", [(day: "05.10.2025", text: "River card", currency: "EUR")]),
            file("both.csv", [(day: river.day, text: river.text, currency: riverCurrency),
                              (day: novel.day, text: novel.text, currency: novelCurrency)]),
            file("after.csv", [(day: "09.10.2025", text: "River card", currency: "EUR")])
        ])
        #expect(results.map(\.failed) == [false, true, false], "failed: \(results.map(\.failed))")
        #expect(results.map(\.disagrees) == [false, true, false] && results.allSatisfy { $0.error == nil })
        #expect(results.map(\.added) == [1, 0, 1], "added: \(results.map(\.added))")
        #expect(try await phone.ledger.importRecords().map(\.fileName).contains("both.csv") == false)
        #expect(results[1].displayMessage(language: .english)
            == "both.csv: This file and an earlier import give a payment different currencies. Nothing was imported.")
        #expect(results[1].displayMessage(language: .german)
            == "both.csv: Diese Datei und ein früherer Import nennen für eine Buchung verschiedene Währungen. Nichts wurde importiert.")
    }

    @Test func theRefusalInBothLanguages() {
        AppLanguage.$scoped.withValue(.english) {
            #expect(LedgerError.importDisagrees.errorDescription
                == "This file and an earlier import give a payment different currencies. Nothing was imported.")
        }
        AppLanguage.$scoped.withValue(.german) {
            #expect(LedgerError.importDisagrees.errorDescription
                == "Diese Datei und ein früherer Import nennen für eine Buchung verschiedene Währungen. Nichts wurde importiert.")
        }
    }

    enum Order: CaseIterable { case firstBoth, bothFirst, copyBoth, bothCopy }

    @Test(arguments: [false, true], Order.allCases)
    func afterASplitEachPaymentStaysAsLongAsAnImportHoldsIt(corrected: Bool, order: Order) async throws {
        let first = UUID(), copy = UUID(), both = UUID()
        let phone = try await withTwoKeys(chosen: ["other"], first: first, copy: copy)
        let paid = try await add([row("payer", "EUR", "15.00", day: "2025-10-20", name: "Fictional Friend")], to: phone)
        let payer = try #require(paid.newIDs.first)
        let kept = try #require(try await holder(of: "original", in: phone)).id
        func dress(_ id: String, _ name: String) async throws {
            try await phone.ledger.setCategory(id, category: "other", source: .manual)
            // The rule that goes with a category chosen by hand; a restore makes it when it is missing.
            try await phone.ledger.remember(["fictional shop": "other"])
            try await phone.ledger.rename(id: id, name: name, scope: .payment, engine: phone.engine)
            _ = try await phone.setPayback(from: payer, to: id, amount: 5)
        }
        try await dress(kept, "Kept name")
        let second = corrected ? row("alias", "EUR", "-25.00", day: "2025-10-12") : row("alias")
        let result = try await add([row("original"), second], to: phone, as: both)
        #expect(result.added == 1 && result.already == 1, "\(result.added) added, \(result.already) there")
        let separated = try #require(result.newIDs.first)
        try await dress(separated, "Separate name")

        func check(_ phone: PhoneBackend, holds expected: [String: [UUID]], _ step: String) async throws {
            let payments = try await phone.ledger.allStoredPayments().filter { $0.id != payer }
            #expect(Set(payments.map(\.id)) == Set(expected.keys), "\(step): other payments are left than expected")
            for payment in payments {
                let name = payment.id == kept ? "Kept name" : "Separate name"
                #expect(payment.importIDs == expected[payment.id], "\(step), \(name): held by other imports")
                #expect(payment.category == "other" && payment.categorySource == .manual && payment.ownName == name,
                        "\(step), \(name): \(payment.category ?? "no category"), \(payment.ownName ?? "no name")")
                #expect(payment.currency == "EUR")
            }
            let links = try await phone.ledger.allStoredPayment(payer)?.paysBack ?? []
            #expect(Set(links.map(\.payment)) == Set(expected.keys), "\(step): the links point elsewhere")
        }
        var holding = [kept: [first, both], separated: [copy, both]]
        try await check(phone, holds: holding, "after the split")
        let deletions = switch order {
        case .firstBoth: [first, both]
        case .bothFirst: [both, first]
        case .copyBoth: [copy, both]
        case .bothCopy: [both, copy]
        }
        var store = phone
        for (step, deletion) in deletions.enumerated() {
            try await delete(deletion, from: store)
            holding = holding.mapValues { $0.filter { $0 != deletion } }.filter { !$0.value.isEmpty }
            try await check(store, holds: holding, "after deletion \(step + 1)")
            store = try await restored(store)
            try await check(store, holds: holding, "after restore \(step + 1)")
        }
        #expect(holding.count == 1)
    }

    // MARK: balances that several imports supplied

    /// A store from a backup of schema 12: one payment, each of its keys from an import of its own.
    private func fromSchema12(keys: [String: UUID], balances: [ImportBalanceEvidence]) async throws -> PhoneBackend {
        let imports = keys.values.enumerated().map { second, id in
            LedgerImport(id: id, account: T.account.id, fileName: "fictional.csv",
                         importedAt: .distantPast.addingTimeInterval(Double(second)), earlier: false,
                         newCount: 1, alreadyCount: 0, markedCount: 0)
        }
        let payment = LedgerPayment(id: "kept", account: T.account.id, source: "bank", externalId: "a", bookingDate: T.day,
                                    amount: "-20.00", currency: "EUR", text: "Fictional purchase", categorySource: .none,
                                    extraCategories: [], sequence: 1, importIDs: Array(keys.values), checkAgainst: [],
                                    keyImports: Dictionary(uniqueKeysWithValues: keys.map { (key($0.key), [$0.value]) }),
                                    balanceEvidence: balances)
        let phone = try await PhoneCountingTests.backend()
        try await phone.restore(LedgerExport(schema: 12, exported: T.day, accounts: [T.account], payments: [payment],
                                             categories: [], learned: [], layouts: [], imports: imports).encoded())
        return phone
    }

    @Test func aBalanceBothKeysSuppliedStaysWithTheOriginal() async throws {
        let a = UUID(), b = UUID()
        let phone = try await fromSchema12(keys: ["a": a, "b": b], balances: [
            .init(cents: 80000, suppliers: [a, b]), .init(cents: 81000, suppliers: [b]), .init(cents: 82000, suppliers: [a])
        ])
        let result = try await add([row("a"), row("b")], to: phone)
        #expect(result.added == 1 && result.already == 1, "\(result.added) added, \(result.already) there")
        for store in [phone, try await restored(phone)] {
            #expect(try await holder(of: "a", in: store)?.balanceEvidence
                == [.init(cents: 80000, suppliers: [a]), .init(cents: 82000, suppliers: [a])], "the original payment's balances")
            #expect(try await holder(of: "b", in: store)?.balanceEvidence == [.init(cents: 81000, suppliers: [b])],
                    "the separated payment's balances")
        }
        try await delete(a, from: phone)
        #expect(try await holder(of: "a", in: phone)?.balanceEvidence == nil, "the balance outlives the import it is from")
        _ = try await restored(phone)
    }

    @Test func threeKeysSeparateTheSameWhateverTheOrder() async throws {
        let a = UUID(), b = UUID(), c = UUID()
        for order in [["a", "b", "c"], ["c", "b", "a"], ["b", "c", "a"]] {
            let phone = try await fromSchema12(keys: ["a": a, "b": b, "c": c], balances: [
                .init(cents: 80000, suppliers: [a, b, c]), .init(cents: 81000, suppliers: [b, c]),
                .init(cents: 82000, suppliers: [c])
            ])
            let result = try await add(order.map { row($0) }, to: phone)
            #expect(result.added == 2 && result.already == 1, "\(order): \(result.added) added, \(result.already) there")
            #expect(try await holder(of: "a", in: phone)?.balanceEvidence == [.init(cents: 80000, suppliers: [a])], "\(order)")
            // Nobody can say which of the two it belongs to, and the original has neither's import any more.
            #expect(try await holder(of: "b", in: phone)?.balanceEvidence == nil, "\(order)")
            #expect(try await holder(of: "c", in: phone)?.balanceEvidence == [.init(cents: 82000, suppliers: [c])], "\(order)")
            _ = try await restored(phone)
        }
    }

    /// The balances the engine gets for this store.
    private func observed(_ phone: PhoneBackend) async throws -> [Int] {
        try await phone.ledger.balancesForTest(in: .euro).balanceObservations.map(\.cents).sorted()
    }

    @Test(arguments: ["a", "b", "c"]) func aBalanceOfALeftOutImportStaysWithheldAfterASplit(leftOut: String) async throws {
        let imports = ["a": UUID(), "b": UUID(), "c": UUID()]
        let a = imports["a"]!, b = imports["b"]!, c = imports["c"]!
        let phone = try await fromSchema12(keys: imports, balances: [.init(cents: 80000, suppliers: [a, b, c])])
        #expect(try await observed(phone) == [80000])
        try await phone.setImportLeftOut(try #require(imports[leftOut]), to: true)
        #expect(try await observed(phone).isEmpty, "every supplier has to count")
        _ = try await add([row("a"), row("b")], to: phone)
        #expect(try await observed(phone).isEmpty, "the split brought a withheld balance back")
        #expect(try await holder(of: "a", in: phone)?.balanceEvidence == nil)
        _ = try await restored(phone)
    }

    @Test func aLeftOutImportTakesOnlyTheBalancesItSupplied() async throws {
        let a = UUID(), b = UUID(), c = UUID()
        let phone = try await fromSchema12(keys: ["a": a, "b": b, "c": c], balances: [
            .init(cents: 80000, suppliers: [a, b]), .init(cents: 81000, suppliers: [c])
        ])
        try await phone.setImportLeftOut(c, to: true)
        _ = try await add([row("a"), row("b")], to: phone)
        #expect(try await holder(of: "a", in: phone)?.balanceEvidence
            == [.init(cents: 80000, suppliers: [a]), .init(cents: 81000, suppliers: [c])], "neither loses a left-out supplier")
        #expect(try await observed(phone) == [80000])
        _ = try await restored(phone)
    }

    // MARK: a balance is lent only in the payment's currency

    enum Format: String, CaseIterable { case csv, camt, mt940 }

    private func statement(_ format: Format, _ currency: String) -> BankTxn {
        switch format {
        case .csv: row("one", currency, balance: "800.00")
        case .camt: row("one", currency, balance: "800.00",
                        raw: .object(["Amt": .string("20"), "BookgDt": .string(T.day)]), checked: true)
        case .mt940: row("one", currency, balance: "800.00", raw: .object([":61:": .string("Fictional statement row")]),
                         checked: true)
        }
    }

    @Test(arguments: Format.allCases, ["EUR", " eur ", "USD"])
    func aBalanceIsLentInThePaymentsCurrencyOnly(format: Format, currency: String) async throws {
        let phone = try await PhoneCountingTests.backend(), overlap = UUID()
        _ = try await add([row("one")], to: phone)
        let result = try await add([statement(format, currency)], to: phone, as: overlap, format: format.rawValue)
        #expect(result.already == 1 && result.added == 0)
        let payment = try #require(try await holder(of: "one", in: phone))
        #expect(payment.currency == "EUR" && payment.importIDs?.contains(overlap) == true)
        #expect(payment.balanceEvidence == (currency == "USD" ? nil
            : [.init(cents: 80000, suppliers: [overlap], calculated: format != .csv)]))
        _ = try await restored(phone)
    }

    @Test func aStoredOddCodeKeepsItsStatementsBalance() async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await add([row("one", " eur ")], to: phone)
        _ = try await add([statement(.camt, "EUR")], to: phone, format: "camt")
        let payment = try #require(try await holder(of: "one", in: phone))
        #expect(payment.currency == " eur " && payment.balanceEvidence?.map(\.cents) == [80000])
    }

    @Test func aTablesBalanceIsLentWhateverTheAmount() async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await add([row("one")], to: phone)
        _ = try await add([row("one", "EUR", "-25.00", balance: "800.00")], to: phone)
        let payment = try #require(try await holder(of: "one", in: phone))
        #expect(payment.amount == "-20.00" && payment.balanceEvidence?.map(\.cents) == [80000])
    }

    @Test func aRowTwiceInOneFileLendsNoBalanceAcrossCurrencies() async throws {
        let phone = try await PhoneCountingTests.backend()
        let result = try await add([row("one"), row("one", "USD", balance: "800.00")], to: phone)
        #expect(result.added == 1 && result.already == 1)
        #expect(try await holder(of: "one", in: phone)?.balanceEvidence == nil)
    }

    // MARK: how many decimals a match compares

    private struct Outcome: Equatable, CustomStringConvertible {
        let added: Int, already: Int, marked: Int
        var description: String { "\(added) added, \(already) there, \(marked) marked" }
    }

    /// What becomes of a second row with another key, on the same day.
    private func second(_ currency: String, _ first: String, _ second: String, reference: Bool = true) async throws
        -> (phone: PhoneBackend, outcome: Outcome) {
        let phone = try await PhoneCountingTests.backend()
        let shared = reference ? "Fictional purchase EREF: FICTIONAL-1" : nil
        _ = try await add([row("one", currency, first, name: nil, text: shared ?? "River card")], to: phone)
        let result = try await add([row("two", currency, second, name: nil, text: shared ?? "Novel order")], to: phone)
        return (phone, Outcome(added: result.added, already: result.already, marked: result.marked))
    }

    @Test(arguments: ["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND", " bhd "])
    func threeDecimalsKeepTwoPaymentsApart(currency: String) async throws {
        for reference in [true, false] {
            let (phone, outcome) = try await second(currency, "-1.231", "-1.234", reference: reference)
            #expect(outcome == Outcome(added: 1, already: 0, marked: 0), "\(currency), one reference: \(reference)")
            #expect(try await phone.ledger.importMarks().isEmpty)
        }
        let same = try await second(currency, "-1.231", "-1.2310")
        #expect(same.outcome == Outcome(added: 0, already: 1, marked: 0), "\(currency), the same amount")
        let unclear = try await second(currency, "-1.231", "-1.231", reference: false)
        #expect(unclear.outcome == Outcome(added: 1, already: 0, marked: 1), "\(currency), the same amount and nothing else in common")
        _ = try await restored(unclear.phone)
    }

    @Test(arguments: [("EUR", "-12.345", "-12.35"), ("JPY", "-12.50", "-12.50"), ("KRW", "-12.345", "-12.35")])
    func everyOtherCurrencyMatchesInHundredths(currency: String, first: String, next: String) async throws {
        let outcome = try await second(currency, first, next).outcome
        #expect(outcome == Outcome(added: 0, already: 1, marked: 0), "\(currency) \(first) and \(next)")
    }

    /// 1.2346 and 1.235 are the same in thousandths, but 1.23 and 1.24 to a backup, which would refuse a mark.
    @Test func aMarkIsNeverOneABackupRefuses() async throws {
        let (phone, outcome) = try await second("BHD", "-1.2346", "-1.235", reference: false)
        #expect(outcome == Outcome(added: 1, already: 0, marked: 0))
        _ = try await restored(phone)
    }

    @Test func aMarkMadeInHundredthsStaysAndCanBeAnswered() async throws {
        let a = UUID(), b = UUID()
        func payment(_ id: String, _ amount: String, _ source: UUID, sequence: Int, checkAgainst: [String]) -> LedgerPayment {
            LedgerPayment(id: id, account: T.account.id, source: "bank", externalId: id, bookingDate: T.day, amount: amount,
                          currency: "BHD", text: "Fictional purchase", categorySource: .none, extraCategories: [],
                          sequence: sequence, importIDs: [source], checkAgainst: checkAgainst, keyImports: [key(id): [source]])
        }
        let imports = [a, b].enumerated().map { second, id in
            LedgerImport(id: id, account: T.account.id, fileName: "fictional.csv",
                         importedAt: .distantPast.addingTimeInterval(Double(second)), earlier: false,
                         newCount: 1, alreadyCount: 0, markedCount: 0)
        }
        let source = try await PhoneCountingTests.backend()
        try await source.restore(LedgerExport(schema: 12, exported: T.day, accounts: [T.account], payments: [
            payment("kept", "-1.234", a, sequence: 1, checkAgainst: []),
            payment("copy", "-1.231", b, sequence: 2, checkAgainst: ["kept"])
        ], categories: [], learned: [], layouts: [], imports: imports).encoded())
        let phone = try await restored(source)
        let mark = try #require(try await phone.ledger.importMarks().first, "the mark is gone")
        #expect(mark.id == "copy" && mark.candidates.map(\.id) == ["kept"])
        #expect(mark.candidates.first?.conflicts == [.amount], "\(String(describing: mark.candidates.first?.conflicts))")
        await #expect(throws: LedgerError.importMatchConflict([.amount])) { try await phone.mergePlan("copy", keeping: "kept") }
        try await phone.answerImportMark("copy", keeping: nil)
        #expect(try await phone.ledger.importMarks().isEmpty)
        #expect(try await phone.ledger.allStoredPayments().count == 2)
    }

    @Test(arguments: [("", "EUR"), ("EUR", ""), (" eur ", "EUR")])
    func aBlankCodeAndEurosAreMarkedAndRestored(stored: String, new: String) async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await add([row("one", stored, name: nil, text: "River card")], to: phone)
        let next = try await add([row("two", new, name: nil, text: "Novel order")], to: phone)
        #expect(next.added == 1 && next.marked == 1, "\(next.added) added, \(next.marked) marked")
        #expect(next.sameDayOtherCurrency == 0)
        let other = try await restored(phone)
        let mark = try #require(try await other.ledger.importMarks().first, "no mark after the restore")
        let candidate = try #require(mark.candidates.first)
        #expect(candidate.conflicts.isEmpty && !candidate.differences.contains(.amount),
                "conflicts \(candidate.conflicts), differences \(candidate.differences)")
        try await other.answerImportMark(mark.id, keeping: candidate.id)
        let merged = try await other.ledger.allStoredPayments()
        #expect(merged.map(\.currency) == [stored], "merged into \(merged.map(\.currency))")
        _ = try await restored(other)
    }

    // MARK: what an import counts

    private func counts(_ added: AddedPayments) -> [String: Int] {
        ["added": added.added, "already": added.already, "kept": added.keptOtherCurrency,
         "sameDay": added.sameDayOtherCurrency, "changed": added.changedAmount]
    }

    enum Found: CaseIterable { case key, secondKey, movedKey }

    /// Found by its first key, by a second one, or by that one after the first key's import is deleted.
    @Test(arguments: Found.allCases, ["DE", "GB"])
    func aPaymentFoundByItsKeyKeepsItsCurrencyAndAmount(found: Found, region: String) async throws {
        try await T.open(region) {
            let home = HomeProposal.current
            try #require(home.code == (region == "DE" ? "EUR" : "GBP"))
            let phone = try await PhoneCountingTests.backend(), first = UUID()
            _ = try await add([row("one", home.code)], to: phone, as: first)
            if found != .key { _ = try await add([row("two", home.code)], to: phone) }
            if found == .movedKey { try await delete(first, from: phone) }
            let id = found == .key ? "one" : "two"
            let before = try #require(try await holder(of: id, in: phone))
            #expect((before.key == key(id)) == (found != .secondKey), "the payment's first key")

            #expect(try await counts(add([row(id, home.code)], to: phone))
                == ["added": 0, "already": 1, "kept": 0, "sameDay": 0, "changed": 0], "nothing differs")
            #expect(try await counts(add([row(id, "USD")], to: phone))
                == ["added": 0, "already": 1, "kept": 1, "sameDay": 0, "changed": 0], "the currency differs")
            let changed = home == .euro ? 0 : 1
            #expect(try await counts(add([row(id, home.code, "-21.00")], to: phone))
                == ["added": 0, "already": 1, "kept": 0, "sameDay": 0, "changed": changed], "the amount differs")
            #expect(try await counts(add([row(id, home.code, "-20.0")], to: phone))
                == ["added": 0, "already": 1, "kept": 0, "sameDay": 0, "changed": 0], "the amount is only written differently")

            let after = try await phone.ledger.allStoredPayments()
            #expect(after.map(\.id) == [before.id] && after.first?.currency == home.code && after.first?.amount == "-20.00")
        }
    }

    @Test func aPaymentFoundByWhatItSaysCountsAsNeither() async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend()
            _ = try await add([row("one", "GBP", "-12.345")], to: phone)
            #expect(try await counts(add([row("two", "GBP", "-12.35")], to: phone))
                == ["added": 0, "already": 1, "kept": 0, "sameDay": 0, "changed": 0])
        }
    }

    @Test func anAddedPaymentBesideOneInAnotherCurrencyIsCounted() async throws {
        let phone = try await PhoneCountingTests.backend()
        // Both in one file: the account had neither before.
        #expect(try await counts(add([row("euros"), row("francs", "CHF")], to: phone))
            == ["added": 2, "already": 0, "kept": 0, "sameDay": 0, "changed": 0], "two in one file")
        let next = [row("dollars", "USD", "-20.0"), row("other day", "USD", day: "2025-10-12"),
                    row("other amount", "USD", "-21.00")]
        #expect(try await counts(add(next, to: phone))
            == ["added": 3, "already": 0, "kept": 0, "sameDay": 1, "changed": 0], "one of three")
        let elsewhere = LedgerAccount(id: "bank:other", name: "Other Bank")
        #expect(try await counts(add([row("pounds", "GBP")], to: phone, account: elsewhere))
            == ["added": 1, "already": 0, "kept": 0, "sameDay": 0, "changed": 0], "another account")
        let alone = LedgerAccount(id: "bank:third", name: "Third Bank")
        _ = try await add([row("blank", "", name: "Cloud Café")], to: phone, account: alone)
        #expect(try await counts(add([row("written", "EUR", name: "Moon Books")], to: phone, account: alone))
            == ["added": 1, "already": 0, "kept": 0, "sameDay": 0, "changed": 0], "a blank code is the euro")
    }

    // MARK: what a deletion names

    private func date(_ day: Int) -> Date { Date(timeIntervalSince1970: 1_760_000_000 + Double(day) * 86_400) }

    @Test func aDeletionNamesTheImportsThatHoldWhatStays() async throws {
        let phone = try await PhoneCountingTests.backend()
        let main = UUID(), one = UUID(), two = UUID()
        _ = try await add([row("euros"), row("dollars", "USD", "-30.00"), row("alone", "USD", "-40.00")], to: phone,
                          as: main, at: date(1))
        _ = try await add([row("dollars", "USD", "-30.00")], to: phone, as: one, at: date(2))
        _ = try await add([row("elsewhere", "USD", "-50.00")], to: phone, at: date(3))
        var plan = try await phone.deletionPlan(main)
        #expect(plan.shared == 1 && plan.retainedIn.map(\.id) == [one], "with one other import: \(plan.retainedIn.count)")
        _ = try await add([row("euros"), row("dollars", "USD", "-30.00")], to: phone, as: two, at: date(4))
        plan = try await phone.deletionPlan(main)
        #expect(plan.shared == 2 && plan.retainedIn.map(\.id) == [two, one], "with two, newest first: \(plan.retainedIn.count)")
    }

    @Test func aDeletionInTheHomeCurrencyNamesNone() async throws {
        let phone = try await PhoneCountingTests.backend()
        let main = UUID(), other = UUID(), foreign = UUID()
        _ = try await add([row("euros"), row("blank", "", "-30.00")], to: phone, as: main)
        // The other import's own dollars don't matter.
        _ = try await add([row("euros"), row("blank", "", "-30.00"), row("dollars", "USD", "-40.00")], to: phone, as: other)
        let plan = try await phone.deletionPlan(main)
        #expect(plan.shared == 2 && plan.retainedIn.isEmpty, "\(plan.shared) stay, \(plan.retainedIn.count) named")
        // Nothing stays: none to name.
        _ = try await add([row("francs", "CHF", "-50.00")], to: phone, as: foreign)
        #expect(try await phone.deletionPlan(foreign).retainedIn.isEmpty)
    }

    @Test func aDeletionAsksForTheStoresOwnHome() async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend()
            let pounds = UUID(), euros = UUID(), other = UUID()
            _ = try await add([row("pounds", "GBP")], to: phone, as: pounds)
            _ = try await add([row("euros", "EUR", "-30.00")], to: phone, as: euros)
            _ = try await add([row("pounds", "GBP"), row("euros", "EUR", "-30.00")], to: phone, as: other)
            #expect(try await phone.deletionPlan(pounds).retainedIn.isEmpty, "pounds are at home")
            #expect(try await phone.deletionPlan(euros).retainedIn.map(\.id) == [other], "euros are not")
        }
    }
}
