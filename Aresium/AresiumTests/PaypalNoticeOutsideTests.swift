import Foundation
import Testing
@testable import Aresium

/// A bank payment to PayPal that the person sorted by hand keeps counting when PayPal's file has a purchase of the same amount
/// but no deposit that ties the two together. The import's result names exactly these payments and changes none of them, and
/// keeps saying so until the person closes it. With the deposit the purchase counts instead, and the result says that.
/// Moving such a payment to Own transfers changes that payment alone. Everything here is made up; what a test expects is
/// worked out from its bookings.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct PaypalNoticeOutsideTests {
    private typealias B = OutsideBooking
    private typealias F = OutsideFiles

    // MARK: the files

    /// The bank's line for a purchase paid with PayPal.
    private static func toPaypal(_ day: String, _ cents: Int, _ shop: String = "Quarz Atelier", code: String = "EUR") -> B {
        B(day, cents, "PayPal Europe S.a.r.l. et Cie S.C.A", "Ihr Einkauf bei \(shop)", code)
    }

    /// PayPal's row for a purchase.
    private static func purchase(_ day: String, _ cents: Int, _ shop: String = "Quarz Atelier", code: String = "EUR") -> B {
        B(day, cents, shop, "", code)
    }

    /// Two small purchases on the first and the last day of a PayPal file, which no bank line has.
    private static func edges(_ first: String, _ last: String) -> [B] {
        [purchase(first, -111, "Lumen Blumen"), purchase(last, -222, "Lumen Blumen")]
    }

    /// PayPal's file. `funding`: money it took from the bank account for the purchase of that day at that shop, which its row
    /// names. A row has the same number in every file.
    private static func paypal(_ purchases: [B], funding: [B] = [], name: String = "paypal.csv") -> ImportFile {
        func row(_ booking: B, _ kind: String, _ number: String) -> (day: String, text: String) {
            let amount = booking.amount.replacingOccurrences(of: ".", with: ",")
            let cells = [booking.germanDay, booking.shop, kind, booking.code ?? "EUR", "\"\(amount)\"", "\"\(amount)\"",
                         "\(number)-\(booking.day)-\(abs(booking.cents))", booking.cents < 0 ? "Debit" : "Credit",
                         booking.cents < 0 ? "" : purchases.first { $0.day == booking.day && $0.shop == booking.shop }
                             .map { "MADEUP-BUY-\($0.day)-\(abs($0.cents))" } ?? ""]
            return (booking.day, cells.joined(separator: ","))
        }
        let rows = purchases.map { row($0, "Allgemeine Zahlung", "MADEUP-BUY") }
            + funding.map { row($0, "Bankgutschrift auf PayPal-Konto", "MADEUP-FUND") }
        let header = "Datum,Name,Typ,Währung,Brutto,Netto,Transaktionscode,Auswirkung auf Guthaben,Zugehöriger Transaktionscode"
        let lines = [header] + rows.sorted { $0.day < $1.day }.map { $0.text }
        return ImportFile(name: name, data: Data((lines.joined(separator: "\n") + "\n").utf8))
    }

    // MARK: the person

    /// A store in euros, the app's import and the dashboard it shows.
    @MainActor
    private struct Desk {
        let phone: PhoneBackend
        let store: DashboardStore
        let imports: ImportStore
        let work: PhoneWork

        static func open() async throws -> Desk {
            let phone = try await PhoneTest.backend(chosen: ["groceries", "hobbies"])
            _ = try await phone.setHomeCurrency(.euro)
            phone.today = { "2025-12-31" }
            let store = DashboardStore(phone: phone, showsCurrency: false)
            let imports = ImportStore(dashboard: store, background: PhoneActivity(),
                                      bannerScheduler: ImportTestTimer().schedule, batchSleep: {})
            return Desk(phone: phone, store: store, imports: imports, work: PhoneWork(phone))
        }

        /// The files arrive in one go; nobody answers anything.
        func give(_ files: [ImportFile]) async {
            imports.debugImport(files)
            await imports.pendingImportsFinished()
        }

        /// The files arrive in one go, and each window that opens is answered with Yes. Returns how many opened.
        @discardableResult
        func take(_ files: ImportFile...) async throws -> Int {
            await give(files)
            var windows = 0
            while let question = imports.question {
                windows += 1
                try #require(windows <= files.count, "a file asks twice")
                let window = imports.window(for: question, phone: phone)
                await window.settled()
                try #require(await window.yes(), "it can’t be confirmed: \(window.problem ?? "")")
                await imports.pendingImportsFinished()
            }
            let banner = try #require(imports.banner, "the import has no result")
            try #require(!banner.results.contains { $0.failed }, "a file was refused: \(banner.results.map(\.displayMessage))")
            return windows
        }

        func retry() async {
            await imports.importPendingFiles()
            await imports.pendingImportsFinished()
        }

        /// The bank's stored payment for this line.
        func stored(_ line: B) async throws -> LedgerPayment {
            let wanted = PaypalNoticeOutsideTests.text(line)
            return try #require(try await phone.ledger.payments().first {
                $0.source != "paypal" && PaypalNoticeOutsideTests.text($0) == wanted
            }, "the bank's line \(wanted) is not stored")
        }

        /// Gives these bank lines a category. By hand: `manual`, or `single` for this payment only.
        func sort(_ lines: [B], into category: String = "groceries", as source: CategorySource = .manual) async throws {
            for line in lines {
                let id = try await stored(line).id
                try await phone.ledger.setCategory(id, category: category, source: source)
            }
            try await phone.refresh()
            await store.reload()
        }

        func kinds() -> [PaypalNotice.Kind] { imports.banner?.paypalNotices.map(\.kind) ?? [] }

        /// The payments the last import's result names.
        func named() async throws -> [String] {
            let banner = try #require(imports.banner, "the import has no result")
            let payments = try await phone.ledger.payments()
            var lines: [String] = []
            for id in banner.paypalNotices.flatMap({ $0.ids }) {
                lines.append(PaypalNoticeOutsideTests.text(try #require(payments.first { $0.id == id }, "it names no stored payment")))
            }
            return lines.sorted()
        }

        /// The payments of the list the result leads to, as it is now.
        func listed() async throws -> [String] {
            await store.reload()
            let banner = try #require(imports.banner, "the import has no result")
            let dashboard = try #require(store.dashboard)
            return imports.visiblePaypalNotices(banner).flatMap { $0.rows(in: dashboard) }.map {
                "\($0.transaction.date) \(Int(($0.transaction.amount * 100).rounded()))"
            }.sorted()
        }

        /// PayPal's stored payment for this row.
        func storedPurchase(_ purchase: B) async throws -> LedgerPayment {
            let wanted = PaypalNoticeOutsideTests.text(purchase)
            return try #require(try await phone.ledger.payments().first {
                $0.source == "paypal" && PaypalNoticeOutsideTests.text($0) == wanted
            }, "PayPal's row \(wanted) is not stored")
        }

        /// Every stored payment but these, always in the same order.
        func payments(except ids: Set<String> = []) async throws -> [LedgerPayment] {
            try await phone.ledger.payments().filter { !ids.contains($0.id) }.sorted { $0.id < $1.id }
        }

        /// What was spent, in cents: in all months, or in one.
        func spending() async throws -> Int { Int((try await phone.dashboard().total.expense * 100).rounded()) }
        func spending(in month: String) async throws -> Int {
            let expense = try await phone.dashboard().byMonth[month]?.expense ?? 0
            return Int((expense * 100).rounded())
        }
    }

    /// A payment as a line to compare: its day and its cents.
    private static func text(_ booking: B) -> String { "\(booking.day) \(booking.cents)" }
    private static func text(_ payment: LedgerPayment) -> String {
        "\(payment.bookingDate.prefix(10)) \(Int((payment.amountValue * 100).rounded()))"
    }
    private static func texts(_ bookings: B...) -> [String] { bookings.map { text($0) }.sorted() }

    // MARK: the everyday case

    /// Two people pay from one bank account, and both PayPal lines are sorted by hand. Only one has its purchase in the file.
    @Test func thePurchaseInPaypalsFileCountsInsteadOfItsLine() async throws {
        let desk = try await Desk.open()
        let mine = Self.toPaypal("2025-08-12", -2_000), partners = Self.toPaypal("2025-08-20", -4_510, "Tavrix Buchladen")
        try await desk.take(F.bank([mine, partners, B("2025-08-14", -1_240, "Nimbo Markt", "Einkauf", "EUR")]))
        #expect(try await desk.named().isEmpty, "without PayPal's file nothing counts twice")
        for line in [mine, partners] { _ = try await desk.phone.switchCategory(id: try await desk.stored(line).id, to: "Groceries") }
        let before = [try await desk.stored(mine), try await desk.stored(partners)]
        #expect(before.allSatisfy { $0.category == "groceries" && [.manual, .single].contains($0.categorySource) })
        #expect(try await desk.spending() == 2_000 + 4_510 + 1_240)

        try await desk.take(Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000), Self.purchase("2025-08-25", -999, "Fern Kerzen")],
                                        funding: [Self.purchase("2025-08-11", 2_000)]))
        #expect(try await desk.named() == Self.texts(mine))
        #expect(try await desk.listed() == Self.texts(mine), "the list has the same payment")
        #expect(desk.imports.question == nil, "it asks nothing")

        let after = [try await desk.stored(mine), try await desk.stored(partners)]
        #expect(after.map(\.id) == before.map(\.id) && after.map(\.category) == before.map(\.category))
        #expect(after.map(\.categorySource) == before.map(\.categorySource) && after.map(\.extraCategories) == before.map(\.extraCategories))
        #expect(try await desk.spending() == 4_510 + 1_240 + 2_000 + 999 + 111 + 222, "the purchase counts, its line doesn't")
        #expect(try await desk.storedPurchase(Self.purchase("2025-08-11", -2_000)).category == "groceries")

        let notices = try #require(desk.imports.banner).paypalNotices
        #expect(notices.map(\.kind) == [.pairs])
        let words = try #require(notices.first)
        #expect(Self.plain(words.message(language: .english))
                == "You paid for 1 purchase with PayPal. It is in your bank's file too, so it counts once. Your categories stay.")

        _ = try await desk.phone.switchCategory(id: before[0].id, to: "Own transfers")
        #expect(try await desk.spending() == 4_510 + 1_240 + 2_000 + 999 + 111 + 222, "its category changes nothing")
    }

    @Test(arguments: [CategorySource.manual, .single]) func bothKindsOfAChoiceByHandAreNamed(source: CategorySource) async throws {
        let desk = try await Desk.open(), line = Self.toPaypal("2025-08-12", -2_000)
        try await desk.take(F.bank([line]))
        try await desk.sort([line], as: source)
        try await desk.take(Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000)]))
        #expect(try await desk.named() == Self.texts(line))
        let stored = try await desk.stored(line)
        #expect(stored.category == "groceries" && stored.categorySource == source)
    }

    /// PayPal's file is there first: the bank's lines arrive as top-ups, which nobody sorted, and the purchase counts once.
    /// Sorting such a line by hand doesn't make it count, and no later import names it.
    @Test func paypalsFileFirstCountsThePurchaseToo() async throws {
        let desk = try await Desk.open(), line = Self.toPaypal("2025-08-12", -2_000)
        let paypal = Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000)], funding: [Self.purchase("2025-08-11", 2_000)])
        let bank = F.bank([line, B("2025-08-14", -1_240, "Nimbo Markt", "Einkauf", "EUR")])
        try await desk.take(paypal)
        #expect(try await desk.named().isEmpty)
        try await desk.take(bank)
        #expect(desk.kinds() == [.pairs])
        #expect(try await desk.named() == Self.texts(line))
        #expect(desk.imports.banner?.paypalNotices.first?.waits == false, "nothing the person sorted")
        #expect(try await desk.spending() == 2_000 + 1_240 + 111 + 222)
        desk.imports.close()

        try await desk.sort([line])
        #expect(try await desk.spending() == 2_000 + 1_240 + 111 + 222)
        for file in [bank, paypal] {
            try await desk.take(file)
            #expect(try await desk.named().isEmpty, "\(file.name) changed nothing")
        }
    }

    // MARK: again, and more files

    /// `isClosed`: the person closed the first result. Otherwise its notice is still open, with the same line once.
    @Test(arguments: [false, true]) func theSameFileAgainNamesNothingNew(isClosed: Bool) async throws {
        let desk = try await Desk.open(), line = Self.toPaypal("2025-08-12", -2_000)
        let paypal = Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000)])
        try await desk.take(F.bank([line]))
        try await desk.sort([line])
        try await desk.take(paypal)
        #expect(try await desk.named() == Self.texts(line))
        for file in [paypal, F.bank([B("2025-10-02", -1_240, "Nimbo Markt", "Einkauf", "EUR")], name: "october.csv")] {
            if isClosed { desk.imports.close() }
            try await desk.take(file)
            #expect(try await desk.listed() == (isClosed ? [] : Self.texts(line)), "\(file.name)")
        }
        #expect(try await desk.stored(line).category == "groceries")
    }

    /// The next PayPal file holds August again and September too: only September's line is new. August's is there as long as
    /// the first result was not closed.
    @Test(arguments: [false, true]) func aLongerFileNamesOnlyTheNewLines(isClosed: Bool) async throws {
        let desk = try await Desk.open()
        let august = Self.toPaypal("2025-08-12", -2_000), september = Self.toPaypal("2025-09-12", -4_510, "Tavrix Buchladen")
        let first = Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000)]
        try await desk.take(F.bank([august, september]))
        try await desk.sort([august, september])
        try await desk.take(Self.paypal(first, name: "first.csv"))
        #expect(try await desk.named() == Self.texts(august))
        if isClosed { desk.imports.close() }
        try await desk.take(Self.paypal(first + Self.edges("2025-09-01", "2025-09-30") + [Self.purchase("2025-09-11", -4_510, "Tavrix Buchladen")], name: "second.csv"))
        #expect(try await desk.listed() == (isClosed ? Self.texts(september) : Self.texts(august, september)))
    }

    /// Several files in one go: one notice for all of them, also when a file between them asks something first.
    @Test(arguments: [false, true]) func severalFilesGiveOneNotice(oneAsks: Bool) async throws {
        let desk = try await Desk.open()
        let august = Self.toPaypal("2025-08-12", -2_000), september = Self.toPaypal("2025-09-12", -4_510, "Tavrix Buchladen")
        try await desk.take(F.bank([august, september]))
        try await desk.sort([august, september])
        let between = F.bank([B("2025-09-25", -310, "Quarz Kiosk", "Snack", oneAsks ? nil : "EUR")], name: "between.csv")
        let windows = try await desk.take(Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000)], name: "august.csv"), between,
                                          Self.paypal(Self.edges("2025-09-01", "2025-09-30") + [Self.purchase("2025-09-11", -4_510, "Tavrix Buchladen")], name: "september.csv"))
        #expect(windows == (oneAsks ? 1 : 0))
        #expect(try await desk.named() == Self.texts(august, september))
        #expect(desk.imports.banner?.paypalNotices.count == 1)
    }

    /// A ZIP with August and October: the line of September, which no file has, is not named.
    @Test func aZipWithoutOneMonth() async throws {
        let desk = try await Desk.open()
        let august = Self.toPaypal("2025-08-12", -2_000), september = Self.toPaypal("2025-09-15", -3_300, "Fern Kerzen")
        let october = Self.toPaypal("2025-10-14", -4_510, "Tavrix Buchladen")
        try await desk.take(F.bank([august, september, october]))
        try await desk.sort([august, september, october])
        let files = [Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000)]),
                     Self.paypal(Self.edges("2025-10-01", "2025-10-31") + [Self.purchase("2025-10-13", -4_510, "Tavrix Buchladen")])]
        try await desk.take(.zip([("august.csv", files[0].data), ("october.csv", files[1].data)], name: "paypal.zip"))
        #expect(try await desk.named() == Self.texts(august, october))
    }

    // MARK: which purchase is the same

    nonisolated struct Nearby: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let day: String
        var cents = -2_000
        var code = "EUR"
        let isNamed: Bool
    }
    /// PayPal's purchase beside a bank line of 20.00 euros on 30 September 2025. September has 30 days and August 31.
    nonisolated static let nearby: [Nearby] = [
        Nearby(testDescription: "46 days before", day: "2025-08-15", isNamed: false),
        Nearby(testDescription: "45 days before", day: "2025-08-16", isNamed: true),
        Nearby(testDescription: "the same day", day: "2025-09-30", isNamed: true),
        Nearby(testDescription: "3 days after", day: "2025-10-03", isNamed: true),
        Nearby(testDescription: "4 days after", day: "2025-10-04", isNamed: false),
        Nearby(testDescription: "one cent more", day: "2025-09-29", cents: -2_001, isNamed: false),
        Nearby(testDescription: "one cent less", day: "2025-09-29", cents: -1_999, isNamed: false),
        Nearby(testDescription: "another currency", day: "2025-09-29", code: "USD", isNamed: false),
    ]

    /// The other line has its purchase in every case, so the import always has something to name.
    @Test(arguments: nearby) func theSamePurchaseHasTheAmountTheCurrencyAndADayNearby(_ nearby: Nearby) async throws {
        let desk = try await Desk.open()
        let line = Self.toPaypal("2025-09-30", -2_000), other = Self.toPaypal("2025-09-10", -3_550, "Tavrix Buchladen")
        try await desk.take(F.bank([line, other]))
        try await desk.sort([line, other])
        try await desk.take(Self.paypal(Self.edges("2025-08-01", "2025-10-31") + [Self.purchase("2025-09-09", -3_550, "Tavrix Buchladen"),
                                                                                  Self.purchase(nearby.day, nearby.cents, code: nearby.code)]))
        #expect(try await desk.named() == (nearby.isNamed ? Self.texts(line, other) : Self.texts(other)))
    }

    /// Two lines of one amount and one such purchase: one line is named, the nearer one where only the amounts speak.
    /// `isFunded`: PayPal's file also has the money it took from the bank for this purchase, which is still one purchase.
    @Test(arguments: [false, true]) func onePurchaseNamesOneOfTwoLines(isFunded: Bool) async throws {
        let desk = try await Desk.open()
        let near = Self.toPaypal("2025-09-10", -2_000), far = Self.toPaypal("2025-09-20", -2_000)
        try await desk.take(F.bank([near, far]))
        try await desk.sort([near, far])
        try await desk.take(Self.paypal(Self.edges("2025-09-01", "2025-09-30") + [Self.purchase("2025-09-09", -2_000)],
                                        funding: isFunded ? [Self.purchase("2025-09-09", 2_000)] : []))
        let named = try await desk.named()
        #expect(isFunded ? named == Self.texts(near) || named == Self.texts(far) : named == Self.texts(near))
        #expect(desk.kinds() == [isFunded ? .pairs : .mayCountTwice])
    }

    /// The purchase belongs to a line nobody sorted, which leaves the totals: the line sorted by hand is another payment.
    @Test func aPurchaseOfAnUnsortedLineNamesNoOther() async throws {
        let desk = try await Desk.open()
        let unsorted = Self.toPaypal("2025-09-10", -2_000), sorted = Self.toPaypal("2025-09-20", -2_000)
        try await desk.take(F.bank([unsorted, sorted]))
        try await desk.sort([sorted], as: .single)
        try await desk.take(Self.paypal(Self.edges("2025-09-01", "2025-09-30") + [Self.purchase("2025-09-09", -2_000)]))
        #expect(try await desk.named().isEmpty)
        #expect(try await desk.spending() == 2_000 + 2_000 + 111 + 222, "the unsorted line is out, the sorted one and the purchase count")
    }

    /// 30.00 paid with 10.00 of PayPal's balance and 20.00 from the bank: the file has the 20.00 as money it took from there.
    @Test func moneyPaypalTookFromTheBankIsACounterpart() async throws {
        let desk = try await Desk.open(), line = Self.toPaypal("2025-09-20", -2_000)
        try await desk.take(F.bank([line]))
        try await desk.sort([line])
        try await desk.take(Self.paypal(Self.edges("2025-09-01", "2025-09-30") + [Self.purchase("2025-09-19", -3_000)],
                                        funding: [Self.purchase("2025-09-19", 2_000)]))
        #expect(try await desk.named() == Self.texts(line))
        #expect(desk.kinds() == [.pairs])
        #expect(try await desk.spending() == 3_000 + 111 + 222)
    }

    /// A purchase of 120.00 paid in three instalments has no row of 40.00.
    @Test func instalmentsAreNotNamed() async throws {
        let desk = try await Desk.open()
        let instalments = ["2025-09-03", "2025-10-03", "2025-11-03"].map { Self.toPaypal($0, -4_000) }
        try await desk.take(F.bank(instalments))
        try await desk.sort(instalments)
        try await desk.take(Self.paypal(Self.edges("2025-09-01", "2025-11-30") + [Self.purchase("2025-09-02", -12_000)]))
        #expect(try await desk.named().isEmpty)
    }

    /// The file's first and last day belong to it; a line ten days after the last one is not covered by it.
    @Test func theFirstAndTheLastDayBelongToTheFile() async throws {
        let desk = try await Desk.open()
        let first = Self.toPaypal("2025-09-01", -2_000), last = Self.toPaypal("2025-09-30", -4_510, "Tavrix Buchladen")
        let later = Self.toPaypal("2025-10-10", -1_890, "Fern Kerzen")
        try await desk.take(F.bank([first, last, later]))
        try await desk.sort([first, last, later])
        try await desk.take(Self.paypal([Self.purchase("2025-09-01", -2_000), Self.purchase("2025-09-28", -1_890, "Fern Kerzen"),
                                         Self.purchase("2025-09-30", -4_510, "Tavrix Buchladen")]))
        #expect(try await desk.named() == Self.texts(first, last))
    }

    // MARK: which lines are never named

    nonisolated enum Excluded: String, CaseIterable, Sendable {
        case ownTransfers, savings, learnedRule, shopRule, unsorted, moneyBack, anotherShop, foreignCurrency
    }

    /// Each has its purchase of the same amount in PayPal's file and still doesn't count twice. The other line is named every
    /// time.
    @Test(arguments: Excluded.allCases) func theseLinesAreNotNamed(_ excluded: Excluded) async throws {
        let desk = try await Desk.open()
        let named = Self.toPaypal("2025-09-10", -3_550, "Tavrix Buchladen")
        let code = excluded == .foreignCurrency ? "USD" : "EUR"
        let line: B = switch excluded {
        case .moneyBack: B("2025-09-20", 2_000, "PayPal Europe S.a.r.l. et Cie S.C.A", "PayPal Auszahlung", "EUR")
        case .anotherShop: B("2025-09-20", -2_000, "Quarz Atelier", "Einkauf", "EUR")
        default: Self.toPaypal("2025-09-20", -2_000, code: code)
        }
        try await desk.take(F.bank([named, line]))
        try await desk.sort([named])
        switch excluded {
        case .ownTransfers: try await desk.sort([line], into: CategoryCatalog.ownTransfers)
        case .savings: try await desk.sort([line], into: CategoryCatalog.savings)
        case .learnedRule: try await desk.sort([line], as: .learned)
        case .shopRule: try await desk.sort([line], as: .starter)
        case .unsorted: break
        case .moneyBack, .anotherShop, .foreignCurrency: try await desk.sort([line])
        }

        try await desk.take(Self.paypal(Self.edges("2025-09-01", "2025-09-30") + [Self.purchase("2025-09-09", -3_550, "Tavrix Buchladen"),
                                                                                  Self.purchase("2025-09-19", -2_000, code: code)]))
        #expect(try await desk.named() == Self.texts(named))
        if [.ownTransfers, .savings, .learnedRule, .shopRule, .unsorted].contains(excluded) {
            #expect(try await desk.spending() == 3_550 + 3_550 + 2_000 + 111 + 222, "this purchase counts once")
        }
    }

    /// With a receipt or a repayment a line counts as much as one without. `isFunded`: only the repayment, whose link stands in
    /// two payments, still keeps it out of a pair.
    @Test(arguments: [false, true], [false, true]) func aReceiptOrARepaymentHidesNoLine(isRepaid: Bool, isFunded: Bool) async throws {
        let desk = try await Desk.open()
        let line = Self.toPaypal("2025-09-20", -2_000), friend = B("2025-09-22", 500, "Mira Halbmond", "Anteil", "EUR")
        try await desk.take(F.bank([line, friend]))
        let id = try await desk.stored(line).id
        if isRepaid {
            _ = try await desk.phone.setPayback(from: try await desk.stored(friend).id, to: id, amount: 5)
        } else {
            let receipt = ReceiptDraft(date: line.day, shop: "Quarz Atelier", total: 20, currency: "EUR", method: .card,
                                       category: nil, categorySource: .none, rows: [], from: "text").receipt()
            try await desk.phone.ledger.addReceipt(receipt)
            _ = try await desk.phone.join(receipt: receipt, to: id)
            try #require(try await desk.phone.ledger.receipt(joinedTo: id) != nil, "the receipt belongs to the line")
        }
        try await desk.sort([line])
        try await desk.take(Self.paypal(Self.edges("2025-09-01", "2025-09-30") + [Self.purchase("2025-09-19", -2_000)],
                                        funding: isFunded ? [Self.purchase("2025-09-19", 2_000)] : []))
        #expect(try await desk.named() == Self.texts(line))
        #expect(desk.kinds() == [isFunded && !isRepaid ? .pairs : .mayCountTwice])
    }

    /// The purchase of 9 August is in an earlier PayPal file, whose days end before the bank's line; the next file covers the
    /// line's day. An earlier file that is left out has no part in it.
    @Test(arguments: [false, true]) func aPaypalFileLeftOutHasNoPurchases(isLeftOut: Bool) async throws {
        let desk = try await Desk.open()
        let early = Self.toPaypal("2025-08-13", -2_000), late = Self.toPaypal("2025-08-20", -4_510, "Tavrix Buchladen")
        try await desk.take(F.bank([early, late]))
        try await desk.take(Self.paypal([Self.purchase("2025-08-05", -111, "Lumen Blumen"), Self.purchase("2025-08-09", -2_000)], name: "first.csv"))
        if isLeftOut {
            let record = try #require(try await desk.phone.ledger.importRecords().first { $0.fileName == "first.csv" })
            try await desk.phone.setImportLeftOut(record.id, to: true)
        }
        try await desk.sort([early, late])
        desk.imports.close()
        try await desk.take(Self.paypal(Self.edges("2025-08-12", "2025-09-30") + [Self.purchase("2025-08-19", -4_510, "Tavrix Buchladen")], name: "second.csv"))
        #expect(try await desk.named() == (isLeftOut ? Self.texts(late) : Self.texts(early, late)))
    }

    // MARK: an import that breaks off

    nonisolated enum Break: CaseIterable, Sendable { case beforeTheStart, notSaved, afterTheSave }

    /// The retried import still says what changed since before the first try, and says it once.
    @Test(arguments: Break.allCases) func aRetriedImportNamesTheLine(_ point: Break) async throws {
        let desk = try await Desk.open(), line = Self.toPaypal("2025-08-12", -2_000)
        let paypal = Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000)])
        try await desk.take(F.bank([line]))
        try await desk.sort([line])
        desk.imports.close()
        switch point {
        case .beforeTheStart: desk.work.intercept[.importFiles] = { throw CancellationError() }
        case .notSaved: await desk.phone.ledger.failNextSaveForTesting()
        case .afterTheSave: desk.phone.beforeSort = { throw CancellationError() }
        }
        await desk.give([paypal])
        desk.phone.beforeSort = nil
        try #require(desk.imports.canRetry, "the import broke off")
        #expect(try await desk.phone.ledger.payments().count == (point == .afterTheSave ? 4 : 1))

        await desk.retry()
        #expect(!desk.imports.canRetry)
        #expect(try await desk.phone.ledger.payments().count == 4)
        #expect(try await desk.named() == Self.texts(line))
        desk.imports.close()
        try await desk.take(paypal)
        #expect(try await desk.named().isEmpty)
    }

    /// Between the break and the retry the person moves the line to Own transfers: it counts once, so it isn't named.
    @Test(arguments: [Break.beforeTheStart, .afterTheSave]) func aLineCorrectedBeforeTheRetryIsNotNamed(_ point: Break) async throws {
        let desk = try await Desk.open()
        let corrected = Self.toPaypal("2025-08-12", -2_000), line = Self.toPaypal("2025-08-20", -4_510, "Tavrix Buchladen")
        try await desk.take(F.bank([corrected, line]))
        try await desk.sort([corrected, line])
        if point == .afterTheSave { desk.phone.beforeSort = { throw CancellationError() } }
        else { desk.work.intercept[.importFiles] = { throw CancellationError() } }
        await desk.give([Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000), Self.purchase("2025-08-19", -4_510, "Tavrix Buchladen")])])
        desk.phone.beforeSort = nil
        try #require(desk.imports.canRetry, "the import broke off")
        _ = try await desk.phone.switchCategory(id: try await desk.stored(corrected).id, to: "Own transfers")
        await desk.retry()
        #expect(!desk.imports.canRetry)
        #expect(try await desk.listed() == Self.texts(line))
    }

    /// A damaged file that waits for Retry goes first in the queue. The interrupted import behind it still names its line.
    @Test func aFileThatFailedEarlierHidesNoLine() async throws {
        let desk = try await Desk.open(), line = Self.toPaypal("2025-08-12", -2_000)
        try await desk.take(F.bank([line]))
        try await desk.sort([line])
        desk.imports.close()
        await desk.give([ImportFile(name: "damaged.zip", data: Data([0x50, 0x4B, 0x03, 0x04, 9, 9, 9]))])
        try #require(desk.imports.canRetry, "the damaged file waits")
        desk.phone.beforeSort = { throw CancellationError() }
        await desk.give([Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000)])])
        desk.phone.beforeSort = nil
        try #require(try await desk.phone.ledger.payments().count == 4, "PayPal's file was saved before the break")
        await desk.retry()
        #expect(try await desk.named() == Self.texts(line))
    }

    /// Two files, and the second breaks off before it is stored: between the first result and the retry's no line is lost.
    @Test func aBreakBetweenTwoFilesLosesNoLine() async throws {
        let desk = try await Desk.open()
        let august = Self.toPaypal("2025-08-12", -2_000), september = Self.toPaypal("2025-09-12", -4_510, "Tavrix Buchladen")
        try await desk.take(F.bank([august, september]))
        try await desk.sort([august, september])
        desk.imports.close()
        var files = 0
        desk.phone.beforeStore = {
            files += 1
            if files == 2 { throw CancellationError() }
        }
        await desk.give([Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000)], name: "august.csv"),
                         Self.paypal(Self.edges("2025-09-01", "2025-09-30") + [Self.purchase("2025-09-11", -4_510, "Tavrix Buchladen")], name: "september.csv")])
        desk.phone.beforeStore = nil
        try #require(desk.imports.canRetry, "the second file broke off")
        let first = try await desk.imports.banner == nil ? [] : desk.named()
        await desk.retry()
        let second = try await desk.named()
        #expect(second.contains(Self.text(september)))
        #expect(Set(first + second) == Set(Self.texts(august, september)))
    }

    // MARK: corrected afterwards

    /// A line moved out of the totals leaves the list. One moved to another spending category still counts twice and stays.
    @Test func aCorrectedLineLeavesTheList() async throws {
        let desk = try await Desk.open()
        let first = Self.toPaypal("2025-08-12", -2_000), second = Self.toPaypal("2025-08-20", -4_510, "Tavrix Buchladen")
        try await desk.take(F.bank([first, second]))
        try await desk.sort([first, second], as: .single)
        try await desk.take(Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000), Self.purchase("2025-08-19", -4_510, "Tavrix Buchladen")]))
        #expect(try await desk.listed() == Self.texts(first, second))

        _ = try await desk.phone.switchCategory(id: try await desk.stored(first).id, to: "Own transfers")
        _ = try await desk.phone.switchCategory(id: try await desk.stored(second).id, to: "Hobbies")
        #expect(try await desk.listed() == Self.texts(second))

        _ = try await desk.phone.switchCategory(id: try await desk.stored(second).id, to: "Savings & investing")
        #expect(try await desk.listed().isEmpty)
        let banner = try #require(desk.imports.banner)
        #expect(desk.imports.visiblePaypalNotices(banner).isEmpty, "nothing is left to look at")
    }

    // MARK: open until it is closed

    /// What brings the next result.
    nonisolated enum Next: CaseIterable, Sendable { case bankFile, cashEntry, retry }

    /// The next result, which has nothing to do with PayPal. `day`: a day in October.
    private func bring(_ next: Next, day: Int, to desk: Desk) async throws {
        let file = F.bank([B("2025-10-0\(day)", -310, "Quarz Kiosk", "Snack", "EUR")], name: "october-\(day).csv")
        switch next {
        case .bankFile: try await desk.take(file)
        case .cashEntry:
            _ = try await desk.phone.addCashEntry(CashEntryDraft(direction: .out, amount: 3, date: "2025-10-0\(day)", what: "Quarz Eis",
                                                                        category: "groceries", currency: "EUR"))
            desk.imports.showReceiptResult("Quarz Eis is saved")
        case .retry:
            desk.work.intercept[.importFiles] = { throw CancellationError() }
            await desk.give([file])
            try #require(desk.imports.canRetry, "the import broke off")
            await desk.retry()
            try #require(!desk.imports.canRetry)
        }
    }

    /// The notice goes on into each next result, without what was corrected meanwhile, and ends with its last payment.
    @Test(arguments: Next.allCases) func anOpenNoticeStaysUntilNothingIsLeft(_ next: Next) async throws {
        let desk = try await Desk.open()
        let first = Self.toPaypal("2025-08-12", -2_000), second = Self.toPaypal("2025-08-20", -4_510, "Tavrix Buchladen")
        try await desk.take(F.bank([first, second]))
        try await desk.sort([first, second])
        try await desk.take(Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000), Self.purchase("2025-08-19", -4_510, "Tavrix Buchladen")]))
        #expect(try await desk.listed() == Self.texts(first, second))
        try await bring(next, day: 1, to: desk)
        #expect(try await desk.listed() == Self.texts(first, second), "nobody closed it")

        try await desk.sort([first], into: CategoryCatalog.ownTransfers)
        try await bring(next, day: 2, to: desk)
        #expect(try await desk.listed() == Self.texts(second), "the corrected one is out")

        try await desk.sort([second], into: CategoryCatalog.ownTransfers)
        try await bring(next, day: 3, to: desk)
        #expect(try await desk.listed().isEmpty)
        let banner = try #require(desk.imports.banner)
        #expect(desk.imports.visiblePaypalNotices(banner).isEmpty, "the notice is gone")
    }

    @Test(arguments: Next.allCases) func aClosedNoticeDoesNotComeBack(_ next: Next) async throws {
        let desk = try await Desk.open(), line = Self.toPaypal("2025-08-12", -2_000)
        try await desk.take(F.bank([line]))
        try await desk.sort([line])
        try await desk.take(Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.purchase("2025-08-11", -2_000)]))
        // Closed in the result after its own, where it was still open.
        try await bring(next, day: 1, to: desk)
        #expect(try await desk.listed() == Self.texts(line))
        desk.imports.close()
        #expect(desk.imports.banner == nil)
        for day in 2...3 {
            try await bring(next, day: day, to: desk)
            let banner = try #require(desk.imports.banner)
            #expect(desk.imports.visiblePaypalNotices(banner).isEmpty)
        }
    }

    // MARK: the way out

    nonisolated enum Way: CaseIterable, Sendable { case page, selection }

    @MainActor
    private struct Moved {
        /// How many other payments the app asks about; nil: it asks nothing.
        let others: Int?
        let undo: BatchUndo
        /// The person answers that question with All.
        let all: @MainActor () async throws -> Void
    }

    /// The person moves this bank line to Own transfers, on its page or in a selection.
    private func takeOut(_ line: B, _ way: Way, in desk: Desk) async throws -> Moved {
        let id = try await desk.stored(line).id
        switch way {
        case .page:
            let result = try await desk.phone.switchCategory(id: id, to: "Own transfers")
            return Moved(others: result.followUp?.count, undo: try #require(result.undo), all: { _ = try await result.followUp?.apply(.all) })
        case .selection:
            let result = try await desk.store.switchCategory(ids: [id], to: "Own transfers")
            return Moved(others: result.followUp?.count, undo: result.undo, all: { _ = try await result.followUp?.apply(.all) })
        }
    }

    private static let shopLine = Self.toPaypal("2025-08-12", -2_000, "Fiktivladen")
    private static let shopPurchase = Self.purchase("2025-08-12", -2_000, "Fiktivladen")

    /// The bank's line for a purchase at Fiktivladen is sorted into Groceries by hand, then PayPal's file of August brings the
    /// purchase. Another bank line for this shop is in October, which no PayPal file covers. `isTaught`: the person let the
    /// shop's other payments go to Groceries too.
    private func shopDesk(isTaught: Bool, with others: [B] = []) async throws -> Desk {
        let desk = try await Desk.open()
        try await desk.take(F.bank([Self.shopLine, Self.toPaypal("2025-10-12", -1_500, "Fiktivladen")] + others))
        if isTaught {
            let result = try await desk.phone.switchCategory(id: try await desk.stored(Self.shopLine).id, to: "Groceries")
            try await result.followUp?.apply(.all)
        } else {
            try await desk.sort([Self.shopLine], as: .single)
        }
        try await desk.take(Self.paypal(Self.edges("2025-08-01", "2025-08-31") + [Self.shopPurchase]))
        #expect(try await desk.named() == Self.texts(Self.shopLine))
        await desk.store.reload()
        return desk
    }

    /// The twin is the same store without the move: the next purchase at the shop is sorted the same way in both.
    @Test(arguments: Way.allCases, [false, true]) func takingTheLineOutChangesOnlyThisLine(way: Way, isTaught: Bool) async throws {
        let desk = try await shopDesk(isTaught: isTaught), twin = try await shopDesk(isTaught: isTaught)
        let id = try await desk.stored(Self.shopLine).id
        let others = try await desk.payments(except: [id]), rules = try await desk.phone.ledger.learned()
        let purchase = try await desk.storedPurchase(Self.shopPurchase), spent = try await desk.spending(in: "2025-08")

        let moved = try await takeOut(Self.shopLine, way, in: desk)
        #expect(moved.others == nil, "it asks about no other payment")
        #expect(try await desk.stored(Self.shopLine).category == CategoryCatalog.ownTransfers)
        #expect(try await desk.payments(except: [id]) == others)
        #expect(try await desk.phone.ledger.learned() == rules, "no rule for the shop")
        #expect(try await desk.storedPurchase(Self.shopPurchase) == purchase, "PayPal's purchase stays where it is")
        #expect(try await desk.spending(in: "2025-08") == spent - 2_000, "and still counts")

        let next = Self.purchase("2025-09-11", -1_730, "Fiktivladen")
        var sorted: [String] = []
        for one in [desk, twin] {
            try await one.take(Self.paypal(Self.edges("2025-09-01", "2025-09-30") + [next], name: "september.csv"))
            let payment = try await one.storedPurchase(next)
            sorted.append("\(payment.category ?? "nothing") \(payment.categorySource)")
        }
        #expect(sorted[0] == sorted[1])
        #expect(try await desk.phone.ledger.learned() == twin.phone.ledger.learned())
        #expect(try await desk.stored(Self.shopLine).category == CategoryCatalog.ownTransfers, "the import leaves the correction alone")
    }

    @Test(arguments: Way.allCases, [false, true]) func undoRestoresEverything(way: Way, isTaught: Bool) async throws {
        let desk = try await shopDesk(isTaught: isTaught)
        let before = try await desk.phone.ledger.export(on: .distantPast), spent = try await desk.spending()
        let moved = try await takeOut(Self.shopLine, way, in: desk)
        #expect(try await desk.spending() == spent - 2_000)
        #expect(try await moved.undo.perform() == .undone)
        #expect(try await desk.phone.ledger.export(on: .distantPast) == before)
        #expect(try await desk.spending() == spent)
    }

    /// A selection with a payment at an ordinary shop: that shop's question, rule and other payment are the same as when it is
    /// moved without the PayPal line.
    @Test func anOrdinaryPaymentInTheSelectionActsAsAlways() async throws {
        let ordinary = B("2025-08-14", -1_240, "Nimbo Kontor", "Einkauf", "EUR"), sibling = B("2025-08-21", -860, "Nimbo Kontor", "Einkauf", "EUR")
        var questions: [String] = [], ends: [[String]] = [], rules: [[String: String]] = []
        for isMixed in [true, false] {
            let desk = try await shopDesk(isTaught: false, with: [ordinary, sibling])
            let line = try await desk.stored(Self.shopLine).id
            let chosen = try await desk.stored(ordinary).id, other = try await desk.stored(sibling).id
            let others = try await desk.payments(except: [line, chosen, other])
            let selected: Set<String> = isMixed ? [line, chosen] : [chosen]

            let result = try await desk.store.switchCategory(ids: selected, to: "Own transfers")
            #expect(result.changed.bankPayments == selected.count)
            let question = try #require(result.followUp, "it asks about the other payment at Nimbo Kontor")
            #expect(question.count == 1 && question.shopCount == 1)
            questions.append(question.question)
            _ = try await question.apply(.all)
            #expect(try await desk.stored(Self.shopLine).category == (isMixed ? CategoryCatalog.ownTransfers : "groceries"))
            #expect(try await desk.payments(except: [line, chosen, other]) == others, "nothing else at Fiktivladen moves")
            ends.append([try await desk.stored(ordinary), try await desk.stored(sibling)].map { "\($0.category ?? "nothing") \($0.categorySource)" })
            rules.append(try await desk.phone.ledger.learned())
        }
        #expect(questions[0] == questions[1] && ends[0] == ends[1] && rules[0] == rules[1])
    }

    /// PayPal's file has other days. The line still changes alone and teaches nothing: the file with its purchase can come
    /// later, and then the purchase counts.
    @Test(arguments: Way.allCases) func aLineOnOtherDaysChangesAloneToo(_ way: Way) async throws {
        let desk = try await Desk.open()
        let line = Self.toPaypal("2025-10-12", -2_000, "Fiktivladen"), other = Self.toPaypal("2025-10-20", -900, "Fiktivladen")
        try await desk.take(F.bank([line, other]))
        try await desk.sort([line], as: .single)
        try await desk.take(Self.paypal(Self.edges("2025-08-01", "2025-08-31")))
        await desk.store.reload()
        let untouched = try await desk.stored(other)
        let moved = try await takeOut(line, way, in: desk)
        #expect(moved.others == nil)
        #expect(try await desk.stored(line).category == CategoryCatalog.ownTransfers)
        #expect(try await desk.stored(other) == untouched)
        #expect(try await !desk.phone.ledger.learned().values.contains(CategoryCatalog.ownTransfers))
        let purchase = Self.purchase("2025-10-11", -2_000, "Fiktivladen")
        try await desk.take(Self.paypal(Self.edges("2025-10-01", "2025-10-31") + [purchase], name: "october.csv"))
        #expect(try await desk.storedPurchase(purchase).category != CategoryCatalog.ownTransfers)
    }

    // MARK: the words

    /// With straight apostrophes and ordinary spaces.
    private static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    private static func notice(_ count: Int) -> PaypalNotice {
        PaypalNotice(kind: .mayCountTwice, ids: Set((0..<count).map { "made-up-\($0)" }))
    }

    @Test(arguments: [1, 2, 5]) func theEnglishWords(count: Int) {
        let words = Self.plain(Self.notice(count).message(language: .english))
        if count == 1 {
            #expect(words == "1 payment may count twice: from your bank's file and from PayPal's.")
        } else {
            #expect(words == "\(count) payments may count twice: from your bank's file and from PayPal's.")
        }
    }

    @Test(arguments: [1, 2, 5]) func theGermanWords(count: Int) {
        let words = Self.plain(Self.notice(count).message(language: .german))
        #expect(words != Self.plain(Self.notice(count).message(language: .english)), "it has its German text")
        #expect(words.contains("PayPal") && (words.contains("doppelt") || words.contains("zweimal")))
        #expect(words.contains("zählen") == (count > 1), "one payment “zählt”, several “zählen”")
        if count == 1 { #expect(words.contains("zählt")) }
    }

    /// The only number is how many payments there are: no sum, in either language.
    @Test(arguments: [AppLanguage.english, .german], [1, 2, 5]) func theWordsHaveNoSum(language: AppLanguage, count: Int) {
        let words = Self.notice(count).message(language: language)
        #expect(words.split { !$0.isNumber }.map { String($0) } == ["\(count)"])
        #expect(!words.contains("€") && !words.contains("EUR"))
    }
}
