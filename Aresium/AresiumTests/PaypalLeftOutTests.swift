import Foundation
import Testing
@testable import Aresium

/// Bank payments to PayPal that leave the totals although PayPal's file has nothing for them.
@MainActor
@Suite(.serialized)
struct PaypalLeftOutTests {
    private typealias Desk = PaypalNoticeTests.Desk

    private func paypal(_ rows: [(String, Int)], name: String = "fictional.csv", currency: String = "EUR",
                        shop: String = "Fictional Shop") -> ImportFile {
        PaypalNoticeTests().paypal(rows, name: name, currency: currency, shop: shop)
    }

    private func bank(_ debits: [(String, Int)], text: String = "Fictional order") -> ImportFile {
        PhoneTest.vrBank(debits.enumerated().map { ($1.0, "PayPal Europe", "\(text) \($0)", -100 * $1.1) })
    }

    private func leftOut(_ result: ImportBanner) -> Set<String> {
        result.paypalNotices.first { $0.kind == .leftOut }?.ids ?? []
    }

    private func line(_ id: String, in desk: Desk, language: AppLanguage = .english) throws -> String {
        let row = try #require(desk.store.dashboard?.transactions.first { $0.id == id })
        let key = try #require(row.nameKey)
        let page = try #require(desk.store.namePage(key))
        return try #require(page.notCounted.first { $0.id == id }).line(language: language)
    }

    /// Two people share the bank account; only one of them imports PayPal's file.
    @Test func theOtherPersonsPurchasesAreNamedAndTheirRowsSayWhy() async throws {
        let desk = try await Desk()
        let first = try await desk.give(bank([("16.09.2025", 20), ("17.09.2025", 20), ("18.09.2025", 31)]))
        let ids = try #require(first.results.first?.newIDs)
        #expect(first.paypalNotices.isEmpty && desk.store.dashboard?.total.expense == 71)

        let result = try await desk.give(paypal([("15.09.2025", -20), ("15.09.2025", 20)]))
        #expect(result.paypalNotices.map(\.kind) == [.leftOut])
        // One of the two equal payments has the purchase.
        let paired = try #require(desk.paired().first), other = paired == ids[0] ? ids[1] : ids[0]
        #expect(desk.paired().count == 1 && ids.prefix(2).contains(paired) && leftOut(result) == [other, ids[2]])
        #expect(desk.store.dashboard?.total.expense == 20)
        #expect(try line(paired, in: desk) == "The purchase in PayPal’s file counts")
        #expect(try line(other, in: desk) == "No match in PayPal’s file: doesn’t count")
        #expect(try line(ids[2], in: desk, language: .german) == "Kein Treffer in der PayPal-Datei: zählt nicht")

        let notice = try #require(result.paypalNotices.last)
        let dashboard = try #require(desk.store.dashboard)
        #expect(notice.rows(in: dashboard).map(\.id) == [ids[2], other])
        #expect(notice.message(language: .english) == "Check 2 payments to PayPal")
        #expect(notice.message(language: .german) == "Prüfe 2 Zahlungen an PayPal")
        let one = PaypalNotice(kind: .leftOut, ids: [other])
        #expect(one.message(language: .english) == "Check 1 payment to PayPal")
        #expect(one.message(language: .german) == "Prüfe 1 Zahlung an PayPal")
        #expect(one.guidance(language: .english) == "They don’t count. Is a whole purchase missing? Tap its payment and choose a category.")
        #expect(one.guidance(language: .german) == "Sie zählen nicht mit. Fehlt ein ganzer Einkauf? Tippe die Zahlung an und wähle eine Kategorie.")
        desk.timer.advance(by: .seconds(30))
        #expect(desk.imports.banner?.id == result.id, "it stays until Close")
    }

    /// Whichever file comes second, or both at once; the same files again name nothing new.
    @Test(arguments: [0, 1, 2])
    func theOrderOfTheFilesDoesNotMatter(order: Int) async throws {
        let desk = try await Desk()
        let debits = bank([("16.09.2025", 20), ("18.09.2025", 31)]), file = paypal([("15.09.2025", -20)])
        let results = switch order {
        case 0: [try await desk.give(debits), try await desk.give(file)]
        case 1: [try await desk.give(file), try await desk.give(debits)]
        default: [try await desk.give(debits, file)]
        }
        let dashboard = try #require(desk.store.dashboard)
        let missing = try #require(dashboard.transactions.first { $0.amount == -31 })
        let last = try #require(results.last)
        #expect(results.dropLast().flatMap(\.paypalNotices).isEmpty)
        #expect(leftOut(last) == [missing.id])
        #expect(dashboard.total.expense == 20)

        desk.imports.close()
        for again in [debits, file] {
            #expect(try await desk.give(again).paypalNotices.isEmpty)
        }
    }

    /// A debit on the file's first days pays for a purchase before them; the file's days count three more on both sides.
    @Test func theDaysAroundTheFile() async throws {
        let desk = try await Desk()
        let first = try await desk.give(bank([("11.09.2025", 11), ("12.09.2025", 12), ("15.09.2025", 13),
                                              ("23.09.2025", 14), ("24.09.2025", 15)]))
        let ids = try #require(first.results.first?.newIDs)
        let result = try await desk.give(paypal([("15.09.2025", -50), ("20.09.2025", -60)]))
        #expect(leftOut(result) == [ids[1], ids[2], ids[3]])
        #expect(desk.store.dashboard?.total.expense == 136)
        // The file of the days before has the purchase of one of them.
        let earlier = try await desk.give(paypal([("10.09.2025", -13)], name: "earlier.csv"))
        #expect(leftOut(earlier) == [ids[0], ids[1], ids[3]])
        // The amounts match, but nothing in the file says that this is the money for it: the line doesn't say so either.
        #expect(try line(ids[2], in: desk).hasPrefix("Own transfers"))
    }

    @Test func aMonthMissingInsideOneZip() async throws {
        let desk = try await Desk()
        let first = try await desk.give(bank([("15.02.2025", 35), ("16.02.2025", 44)]))
        let ids = try #require(first.results.first?.newIDs)
        let january = paypal([("31.01.2025", -35)], name: "january.csv"), march = paypal([("15.03.2025", -55)], name: "march.csv")
        #expect(try await desk.give(january, march).paypalNotices.isEmpty)
        #expect(desk.store.dashboard?.total.expense == 169)
        let together = try await desk.give(ImportFile.zip([(january.name, january.data), (march.name, march.data)]))
        #expect(leftOut(together) == [ids[1]])
        #expect(desk.store.dashboard?.total.expense == 90)
    }

    /// PayPal's file has the whole purchase; the bank only parts of it. They are named, and rightly don't count. A deposit that
    /// names its purchase makes a pair whatever the purchase cost.
    @Test func instalmentsAndAPartFromTheBalance() async throws {
        let desk = try await Desk()
        let first = try await desk.give(bank([("15.07.2025", 30), ("15.08.2025", 30), ("16.09.2025", 50), ("17.09.2025", 60)]))
        let ids = try #require(first.results.first?.newIDs)
        let result = try await desk.give(paypal([("15.07.2025", -60), ("16.09.2025", -80), ("17.09.2025", -95), ("17.09.2025", 60)]))
        #expect(leftOut(result) == [ids[0], ids[1], ids[2]])
        #expect(desk.store.dashboard?.total.expense == 235)
    }

    /// Following the notice: the payment counts, leaves the list and takes no matched payment of the same shop along.
    @Test func givingItACategoryCountsOnlyThisPayment() async throws {
        let desk = try await Desk()
        let first = try await desk.give(PhoneTest.vrBank([
            ("16.09.2025", "PayPal Europe", "Ihr Einkauf bei Fiktivladen", -2000),
            ("18.09.2025", "PayPal Europe", "Ihr Einkauf bei Fiktivladen", -3100),
        ]))
        let ids = try #require(first.results.first?.newIDs)
        let result = try await desk.give(paypal([("15.09.2025", -20)], shop: "Fiktivladen"))
        #expect(leftOut(result) == [ids[1]] && desk.store.dashboard?.total.expense == 20)

        let change = try await desk.store.switchCategory(ids: [ids[1]], to: "Groceries")
        let question = try #require(change.followUp)
        _ = try await question.apply(.all)
        #expect(desk.store.dashboard?.total.expense == 51)
        #expect(desk.imports.banner?.paypalNotices.isEmpty == true)
        #expect(try await desk.phone.payment(ids[0])?.category == CategoryCatalog.ownTransfers)

        // The purchase arrives after all: now it counts twice, and the other notice says so.
        let later = try await desk.give(paypal([("17.09.2025", -31)], name: "later.csv", shop: "Fiktivladen"))
        #expect(later.paypalNotices == [PaypalNotice(kind: .mayCountTwice, ids: [ids[1]])])
    }

    /// Both kinds in one import, each with its own payments, in the same order every time.
    @Test func bothKindsStandSideBySide() async throws {
        let desk = try await Desk()
        let ids = try await desk.sorted([("16.09.2025", 20)])
        let more = try await desk.give(bank([("16.09.2025", 45)], text: "Another order"))
        let other = try #require(more.results.first?.newIDs.first)
        let result = try await desk.give(paypal([("15.09.2025", -20)]))
        #expect(result.paypalNotices == [PaypalNotice(kind: .mayCountTwice, ids: Set(ids)),
                                         PaypalNotice(kind: .leftOut, ids: [other])])
        // The next result carries both over, and a file with the purchase takes its payment out.
        let next = try await desk.give(paypal([("16.09.2025", -45)], name: "later.csv"))
        #expect(next.paypalNotices == [PaypalNotice(kind: .mayCountTwice, ids: Set(ids))])
        desk.imports.close()
        #expect(desk.imports.banner == nil)
    }

    @Test func aChoiceByHandAndMoneyInAreNotNamed() async throws {
        let desk = try await Desk()
        let first = try await desk.give(PhoneTest.vrBank([("16.09.2025", "PayPal Europe", "Fictional order", -2000),
                                                          ("16.09.2025", "PayPal Europe", "Fictional order", -2100),
                                                          ("16.09.2025", "PayPal Europe", "Fictional credit", 2200)]))
        let ids = try #require(first.results.first?.newIDs)
        try await desk.phone.ledger.setCategory(ids[0], category: CategoryCatalog.ownTransfers, source: .single)
        try await desk.phone.ledger.setCategory(ids[1], category: CategoryCatalog.savings, source: .manual)
        let result = try await desk.give(paypal([("15.09.2025", -50)]))
        #expect(result.paypalNotices.isEmpty)
        // Its row says what it is all the same.
        #expect(try line(ids[0], in: desk) == "No match in PayPal’s file: doesn’t count")
    }

    /// A PayPal import switched off or deleted gives the payments back to the totals and empties the notice.
    @Test func withoutThePaypalFileThePaymentsCountAgain() async throws {
        let desk = try await Desk()
        try await desk.give(bank([("16.09.2025", 31)]))
        let result = try await desk.give(paypal([("15.09.2025", -20)]))
        #expect(leftOut(result).count == 1)
        let id = try #require(result.results.first?.attemptID)
        try await desk.phone.setImportLeftOut(id, to: true)
        await desk.store.reloadAfterTransactionChange()
        #expect(desk.store.dashboard?.total.expense == 31)
        #expect(desk.imports.banner?.paypalNotices.isEmpty == true)
    }

    @Test func withoutAnAnswerTheRowsKeepTheirOrdinaryLine() async throws {
        let row = Transaction(id: "b", date: "2025-09-16", day: 16, month: "2025-09", amount: -20, categoryName: "Own transfers",
                              tags: [], place: "PayPal", city: "", categoriesIn: [], incomeBuckets: [],
                              accountName: "Fictional Bank", paypalTopUp: true)
        let own = Aresium.Category(name: "Own transfers", icon: "ArrowLeftRight", color: "#767b80", kind: .transfer)
        #expect(NotCountedPayment(transaction: row, category: own).line(language: .english) == "Own transfers, Fictional Bank")
        #expect(!PaypalNotice.Kind.leftOut.applies(to: row))
    }
}
