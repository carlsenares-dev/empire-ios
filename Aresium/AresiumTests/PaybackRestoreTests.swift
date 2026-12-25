import Foundation
import SwiftData
import Testing
@testable import Aresium

private extension PhoneLedger {
    /// Puts links straight into the store, as an earlier version could leave them.
    func storeLinksForTest(_ links: [String: [LedgerPayback]]) throws {
        for (id, links) in links {
            let payment = try #require(try storedPayment(id))
            payment.paysBack = links
        }
        try saveChanges()
    }
}

/// A store can hold links that add up to more than their payment or purchase. Its backup restores with every link, and
/// the restored store counts as the old one did.
@MainActor
@Suite(.serialized)
struct PaybackRestoreTests {
    private static let account = "fictional-paybacks"
    private static let today = "2025-10-30", tomorrow = "2025-10-31"
    /// 1,100 of these add up to more than an `Int` of cents holds.
    private static let largest = "90071992547409.91", many = 1_100

    private func payment(_ id: String, _ amount: String, day: String = "2025-10-10", category: String? = "other",
                         sorted: CategorySource = .manual, from: String = "bank", name: String? = nil,
                         links: [LedgerPayback]? = nil, currency: String = "EUR") -> LedgerPayment {
        LedgerPayment(id: id, account: Self.account, source: from, externalId: "fictional-" + id, bookingDate: day,
                      amount: amount, currency: currency, text: "Fictional payment " + id,
                      counterparty: name ?? "Fictional " + id, category: category, categorySource: category == nil ? .none : sorted,
                      extraCategories: [], sequence: 0, paysBack: links)
    }

    private func link(_ to: String, _ amount: String) -> LedgerPayback { LedgerPayback(payment: to, amount: amount) }

    /// `wide` pays back more than it is, `trip` gets back more than it cost. `first` and `second` both pay `course`, and
    /// `second` also pays tomorrow's `later`: which of its links apply changes with the day. The sorting moves two
    /// linked purchases: `debit` becomes an own transfer beside its PayPal row and loses its link, `market` gets a category.
    private var overLimit: [LedgerPayment] {
        let rows = [
            payment("a", "-100.00", day: "2025-09-01", category: "groceries"), payment("b", "-100.00", day: "2025-09-02"),
            payment("wide", "60.00", day: "2025-09-05", category: "salary", links: [link("b", "40"), link("a", "40.0")]),
            payment("trip", "-30.00", day: "2025-10-01", category: "groceries"),
            payment("one", "50.00", day: "2025-10-02", links: [link("trip", "20.00")]),
            payment("two", "50.00", day: "2025-10-03", links: [link("trip", "20.5")]),
            payment("course", "-50.00", day: "2025-10-20"),
            payment("first", "40.00", day: "2025-10-21", links: [link("course", "40.00")]),
            payment("second", "40.00", day: "2025-10-22", links: [link("course", "40.00"), link("later", "30.00")]),
            payment("later", "-30.00", day: Self.tomorrow, category: "groceries"),
            payment("paypal", "-25.00", day: "2025-10-11", from: "paypal", name: "Fictional Books"),
            payment("debit", "-25.00", day: "2025-10-12", category: "groceries", sorted: .learned, name: "PayPal Europe"),
            payment("market", "-9.00", day: "2025-10-12", category: nil, name: "REWE Markt"),
            payment("moved", "20.00", day: "2025-10-13",
                    links: [link("debit", "15.00"), link("market", "12.00"), link("free", "10.00")]),
            payment("free", "-80.00", day: "2025-10-14"), payment("spare", "70.00", day: "2025-10-15")]
        // Numbered as an import does it, so payments of one day have an order.
        return rows.enumerated().map { index, row in
            var row = row
            row.sequence = index + 1
            return row
        }
    }

    private func file(_ payments: [LedgerPayment], schema: Int = 10) -> LedgerExport {
        LedgerExport(schema: schema, exported: Self.today, accounts: [LedgerAccount(id: Self.account, name: "Fictional Bank")],
                     payments: payments, categories: ["other", "groceries", "salary"].enumerated().map {
                         ChosenCategory(id: $0.element, order: $0.offset)
                     }, learned: [], layouts: [])
    }

    private func empty(engine: AresiumEngine? = nil, day: String = PaybackRestoreTests.today) async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend(engine: engine)
        phone.today = { day }
        return phone
    }

    /// The old store: its payments without links came in as a backup, the links were put into the store itself.
    private func oldStore(_ payments: [LedgerPayment]) async throws -> PhoneBackend {
        let phone = try await empty()
        let clean = payments.map { payment in
            var payment = payment
            payment.paysBack = nil
            return payment
        }
        try await phone.ledger.restore(file(clean), catalog: #require(phone.catalog))
        try await phone.ledger.storeLinksForTest(Dictionary(uniqueKeysWithValues: payments.compactMap { payment in
            payment.paysBack.map { (payment.id, $0) }
        }))
        try await phone.refresh()
        return phone
    }

    private func links(_ payments: [LedgerPayment]) -> [String: [LedgerPayback]] {
        Dictionary(uniqueKeysWithValues: payments.compactMap { payment in payment.paysBack.map { (payment.id, $0) } })
    }

    private func links(_ phone: PhoneBackend) async throws -> [String: [LedgerPayback]] {
        links(try await phone.ledger.payments())
    }

    /// Everything the links change in what the app shows: totals, months, categories, and every payment's applied and
    /// dormant links as its page lists them.
    private func counted(_ phone: PhoneBackend) async throws -> [String: String] {
        let dashboard = try await phone.dashboard()
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        func text(_ value: some Encodable) throws -> String { String(decoding: try encoder.encode(value), as: UTF8.self) }
        var result = ["total": try text(dashboard.total), "months": try text(dashboard.byMonth),
                      "spend": try text(dashboard.spend), "income": try text(dashboard.income),
                      "transactions": try text(dashboard.transactions),
                      "ignored": try text(dashboard.paybacksIgnored ?? []),
                      "suspended": try text((dashboard.suspendedPaybacks ?? []).map { $0.from + ">" + $0.to })]
        for payment in try await phone.ledger.countedPayments().rows where payment.bookingDate <= phone.today() {
            let detail = try await phone.transactionDetail(id: payment.id)
            result["page " + payment.id] = try text([detail.paidBackBy ?? [], detail.paysBack ?? []])
                + " \(detail.countedAmount) \(detail.paybackRest)"
        }
        return result
    }

    private func expectSame(_ one: PhoneBackend, _ other: PhoneBackend, _ comment: Comment) async throws {
        let left = try await counted(one), right = try await counted(other)
        #expect(left.keys.sorted() == right.keys.sorted(), comment)
        for key in left.keys.sorted() { #expect(left[key] == right[key], "\(comment): \(key)") }
    }

    // MARK: restoring

    @Test(arguments: 7...14)
    func linksOverAPaymentAndOverAPurchaseRestoreFromEverySchema(schema: Int) async throws {
        let source = try await oldStore(overLimit)
        var backup = try await source.export()
        #expect(backup.schema == LedgerExport.currentSchema)
        if schema < 14 { backup = backup.beforeFileAccounts(schema: schema) }
        if schema < 13 { backup = backup.beforeHomeCurrency(schema: schema) }
        if schema < 11 { backup = backup.beforeImportHistory(schema: schema) }
        if schema == 11 {
            for index in backup.payments.indices { backup.payments[index].balanceEvidence = nil }
        }
        let payer = [payment("out", "-100.00"), payment("in", "60.00", links: [link("out", "60.01")])]
        let purchase = [payment("out", "-30.00"), payment("in", "60.00", links: [link("out", "20.00")]),
                        payment("other-payer", "60.00", links: [link("out", "20.00")])]
        for (name, rows) in [("payer", payer), ("purchase", purchase)] where schema < 11 {
            let phone = try await empty(engine: source.engine)
            try await phone.restore(file(rows, schema: schema).encoded())
            #expect(try await links(phone) == links(rows), "\(name)")
        }
        let phone = try await empty(engine: source.engine)
        try await phone.restore(backup.encoded())
        #expect(phone.restoreRefreshProblem == nil)
        #expect(try await phone.ledger.payments().count == overLimit.count)
        try await source.sort()
        #expect(try await links(phone) == links(source))
        try await expectSame(phone, source, "schema \(schema)")
    }

    @Test func theLinksComeBackAsTheyWereWrittenAndInTheirOrder() async throws {
        let source = try await oldStore(overLimit)
        #expect(try await links(source) == links(overLimit))
        let phone = try await empty(engine: source.engine)
        // The sorting that follows a restore may drop links of a new transfer; before it, nothing has changed.
        phone.beforeSort = { throw CocoaError(.fileReadUnknown) }
        try await phone.restore(source.export().encoded())
        #expect(try await links(phone) == links(overLimit))
        #expect(try await links(phone)["wide"] == [link("b", "40"), link("a", "40.0")])
    }

    @Test func theRestoredStoreCountsTheSameTodayAndTomorrowSortedAtOnceOrLater() async throws {
        let source = try await oldStore(overLimit)
        let backup = try await source.export().encoded()
        let atOnce = try await empty(engine: source.engine), later = try await empty(engine: source.engine)
        later.beforeSort = { throw CocoaError(.fileReadUnknown) }
        try await atOnce.restore(backup)
        try await later.restore(backup)
        #expect(later.restoreRefreshProblem != nil)

        // Not sorted again yet: as the old store before its own sorting.
        for day in [Self.today, Self.tomorrow] {
            source.today = { day }
            later.today = { day }
            try await expectSame(later, source, "unsorted, \(day)")
        }
        // The example really moves with the day: `second` gives its course the 10 left, and tomorrow 30 to `later` too.
        source.today = { Self.today }
        #expect(try await source.dashboard().transactions.first { $0.id == "second" }?.paysBack == [PaymentLink(payment: "course", amount: 10)])
        source.today = { Self.tomorrow }
        #expect(try await source.dashboard().transactions.first { $0.id == "second" }?.paysBack
            == [PaymentLink(payment: "course", amount: 10), PaymentLink(payment: "later", amount: 30)])
        source.today = { Self.today }
        later.today = { Self.today }

        try await source.sort()
        later.beforeSort = nil
        try await later.load()
        // The sorting really moved something: a transfer without its link, and a category.
        #expect(try await source.payment("debit")?.category == CategoryCatalog.ownTransfers)
        #expect(try await source.payment("market")?.category == "groceries")
        #expect(try await links(source)["moved"] == [link("market", "12.00"), link("free", "10.00")])
        for day in [Self.today, Self.tomorrow] {
            for phone in [source, atOnce, later] { phone.today = { day } }
            try await expectSame(atOnce, source, "sorted at once, \(day)")
            try await expectSame(later, source, "sorted later, \(day)")
        }
        #expect(try await links(atOnce) == links(source))
        #expect(try await links(later) == links(source))
        // Counting as booked reads the same links.
        for phone in [source, atOnce] { phone.setSubtractPaybacks(false) }
        try await expectSame(atOnce, source, "counted as booked")
    }

    @Test func aSecondBackupOfTheRestoredStoreRestoresTheSame() async throws {
        let source = try await oldStore(overLimit)
        let once = try await empty(engine: source.engine), twice = try await empty(engine: source.engine)
        try await once.restore(source.export().encoded())
        let backup = try await once.export()
        try await twice.restore(backup.encoded())
        let again = try await twice.export()
        #expect(again.payments == backup.payments && again.imports == backup.imports && again.categories == backup.categories)
        try await expectSame(twice, once, "second restore")
    }

    @Test func aBackupWithinItsLimitsComesBackUnchanged() async throws {
        let rows = [payment("out", "-120.00", category: "groceries"),
                    payment("in", "60.00", day: "2025-10-11", links: [link("out", "60.00")])]
        let source = try await oldStore(rows)
        let backup = try await source.export()
        let phone = try await empty(engine: source.engine)
        try await phone.restore(backup.encoded())
        #expect(try await phone.export().payments == backup.payments)
        let dashboard = try await phone.dashboard()
        #expect(dashboard.total.expense == 60 && dashboard.total.income == 0 && dashboard.paybacksIgnored?.isEmpty != false)
    }

    // MARK: changing links afterwards

    @Test func newLinksInTheRestoredStoreKeepTheirLimits() async throws {
        let source = try await oldStore(overLimit)
        let phone = try await empty(engine: source.engine)
        try await phone.restore(source.export().encoded())
        let before = try await links(phone)

        // Nothing free on the payment in, nothing left on the purchase.
        await #expect(throws: PaybackError.payerLimit) { try await phone.setPayback(from: "wide", to: "free", amount: 1) }
        await #expect(throws: PaybackError.payerLimit) { try await phone.setPayback(from: "wide", to: "a", amount: 41) }
        await #expect(throws: PaybackError.expenseLimit) { try await phone.setPayback(from: "spare", to: "trip", amount: 1) }
        #expect(try await phone.paybackGroup(ids: ["trip"]) == nil)
        let free = try #require(try await phone.paybackGroup(ids: ["free"]))
        await #expect(throws: PaybackError.invalidPayment) { try await phone.setPaybacks(group: free, others: ["wide"]) }
        let spare = try #require(try await phone.paybackGroup(ids: ["spare"]))
        await #expect(throws: PaybackError.invalidPayment) { try await phone.setPaybacks(group: spare, others: ["trip"]) }

        // `a` has euros free, but it already has a link of a payment that is over its amount: writing checks the totals.
        await #expect(throws: PaybackError.unreadableLink) { try await phone.setPayback(from: "spare", to: "a", amount: 5) }
        await #expect(throws: PaybackError.unreadableLink) { try await phone.setPaybacks(group: spare, others: ["a"]) }
        #expect(try await links(phone) == before)

        // With one of its links removed, `wide` is within its amount and `a` can be linked.
        _ = try await phone.removePayback(from: "wide", to: "b")
        #expect(try await links(phone)["wide"] == [link("a", "40.0")])
        _ = try await phone.setPayback(from: "spare", to: "a", amount: 5)
        _ = try await phone.removePayback(from: "two", to: "trip")
        #expect(try await links(phone)["two"] == nil)
        #expect(try await phone.paybackState(for: "trip")?.rest == 10)
    }

    @Test func onlyARestoreSkipsTheTotals() throws {
        let payer = [payment("out", "-100.00"), payment("in", "60.00", links: [link("out", "60.01")])]
        let purchase = [payment("out", "-30.00"), payment("in", "60.00", links: [link("out", "20.00")]),
                        payment("other-payer", "60.00", links: [link("out", "20.00")])]
        for rows in [payer, purchase] {
            #expect(throws: LedgerError.self) { try Paybacks.validateStored(payments: rows, transferIDs: []) }
            #expect(throws: LedgerError.self) { try Paybacks.validateStored(payments: rows, transferIDs: [], touching: ["out"]) }
            #expect(throws: Never.self) { try Paybacks.validateStored(payments: rows, transferIDs: [], checkingTotals: false) }
        }
    }

    // MARK: very large files

    @Test func bothPagesOpenWithManyOfTheLargestLinks() async throws {
        var rows = [payment("purchase", "-10.00", day: "2025-09-01"), payment("free", "-5.00", day: "2025-09-01"),
                    payment("payer", "10.00", day: "2025-09-02",
                            links: (0..<Self.many).map { link("out-\($0)", Self.largest) })]
        for index in 0..<Self.many {
            rows.append(payment("out-\(index)", "-1.00", day: "2025-09-03"))
            rows.append(payment("in-\(index)", "1.00", day: "2025-09-04", links: [link("purchase", Self.largest)]))
        }
        let phone = try await empty()
        try await phone.restore(file(rows).encoded())
        #expect(phone.restoreRefreshProblem == nil)
        for id in ["purchase", "payer"] {
            let detail = try await phone.transactionDetail(id: id)
            let shown = PaybackSectionContent(detail: detail, state: try await phone.paybackState(for: id), language: .english)
            #expect(shown.links.count == Self.many && shown.action == nil)
            #expect(shown.links.count { $0.dormant == true } == Self.many - 10)
            #expect(detail.paybackRest == 0 && detail.countedAmount == 0)
            #expect(detail.paysBackTotal == (id == "payer" ? Double(Int.max) / 100 : 0))
        }
        for id in ["out-0", "in-0"] {
            #expect(try await phone.transactionDetail(id: id).paybackRest == 0)
            #expect(try await phone.paybackState(for: id)?.rest == 0)
        }
        await #expect(throws: PaybackError.payerLimit) { try await phone.setPayback(from: "payer", to: "free", amount: 1) }
    }

    @Test func addingUpTheLargestLinksStopsAtTheLargestNumber() throws {
        let euros = try #require(Double(Self.largest))
        let cents = try #require(Paybacks.cents(euros))
        #expect(Paybacks.total([0.1, 0.2, 5]) == 530)
        #expect(Paybacks.total(Array(repeating: euros, count: 1_000)) == cents * 1_000)
        #expect(Paybacks.total(Array(repeating: euros, count: Self.many)) == .max)
        // The note beside a total adds up the same links over payments, months and categories.
        var dashboard = try Dashboard.sample()
        dashboard.transactions = (0..<Self.many).map { index in
            Transaction(id: "in-\(index)", date: "2025-0\(index % 2 + 1)-01", day: 1, month: "2025-0\(index % 2 + 1)", amount: euros,
                        categoryName: "Other", tags: [], place: "Fictional", city: "", categoriesIn: [], incomeBuckets: ["Other"],
                        paysBack: [PaymentLink(payment: "out", amount: euros), PaymentLink(payment: "out-2", amount: euros)])
        }
        let totals = PaybackTotals(dashboard: dashboard), most = Double(Int.max) / 100
        for category in [nil, "Other"] {
            #expect(totals.linked(side: .income, month: "2025-01", category: category) == most)
            #expect(totals.linked(side: .income, month: nil, category: category) == most)
            #expect(totals.linked(side: .income, months: ["2025-01", "2025-02"], category: category) == most)
        }
    }

    // MARK: still refused

    @Test func aMalformedLinkIsRefusedAlsoBesideLinksOverTheirPayment() async throws {
        let phone = try await empty()
        let over = [payment("wide", "10.00", links: [link("small", "20.00")]), payment("small", "-15.00")]
        let out = payment("out", "-50.00")
        func payer(_ links: [LedgerPayback], _ amount: String = "60.00", category: String = "other", currency: String = "EUR") -> LedgerPayment {
            payment("in", amount, category: category, links: links, currency: currency)
        }
        let one = [link("out", "20.00")]
        let malformed: [(String, [LedgerPayment])] = [
            ("missing", [out, payer([link("missing", "20.00")])]),
            ("twice", [out, payer(one + one)]),
            ("itself", [out, payer([link("in", "20.00")])]),
            ("part of a cent", [out, payer([link("out", "0.001")])]),
            ("zero", [out, payer([link("out", "0.00")])]),
            ("negative", [out, payer([link("out", "-20.00")])]),
            ("not an amount", [out, payer([link("out", "1e3")])]),
            ("larger than the largest", [out, payer([link("out", "900719925474099.10")])]),
            ("payer is money out", [out, payer(one, "-60.00")]),
            ("target is money in", [payment("out", "50.00"), payer(one)]),
            ("payer in dollars", [out, payer(one, currency: "USD")]),
            ("target in dollars", [payment("out", "-50.00", currency: "USD"), payer(one)]),
            ("payer is a transfer", [out, payer(one, category: CategoryCatalog.savings)]),
            ("target is a transfer", [payment("out", "-50.00", category: CategoryCatalog.savings), payer(one)])
        ]
        for (name, rows) in malformed {
            for beside in [[], over] {
                await #expect(throws: LedgerError.self, "\(name)") { try await phone.restore(file(rows + beside).encoded()) }
                #expect(try await phone.ledger.summary().isEmpty, "\(name)")
            }
        }
        await #expect(throws: LedgerError.self) { try await phone.restore(file(over, schema: 6).encoded()) }
        #expect(try await phone.ledger.summary().isEmpty)
        // The same store takes the file once nothing is malformed.
        try await phone.restore(file(over).encoded())
        #expect(try await links(phone) == ["wide": [link("small", "20.00")]])
    }
}
