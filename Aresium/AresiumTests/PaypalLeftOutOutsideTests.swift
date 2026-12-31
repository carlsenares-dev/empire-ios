import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct PaypalLeftOutOutsideTests {
    private typealias Booking = OutsideBooking

    private static let shop = "Alder Thread Studio"

    private static func debit(_ day: String, _ cents: Int, _ shop: String = shop, currency: String = "EUR") -> Booking {
        Booking(day, -cents, "PayPal Europe S.a.r.l. et Cie S.C.A", "Ihr Einkauf bei \(shop)", currency)
    }

    private static func purchase(_ day: String, _ cents: Int, _ shop: String = shop, currency: String = "EUR") -> Booking {
        Booking(day, -cents, shop, "", currency)
    }

    private static func edges(_ first: String = "2025-09-01", _ last: String = "2025-09-30") -> [Booking] {
        [purchase(first, 137, "Copper Reed Flowers"), purchase(last, 263, "Copper Reed Flowers")]
    }

    private static func bank(_ rows: [Booking], name: String = "current.csv") -> ImportFile {
        OutsideFiles.bank(rows, number: OutsideFiles.iban, name: name)
    }

    /// A deposit names the purchase of its day and shop.
    private static func paypal(_ purchases: [Booking], funding: [Booking] = [], name: String = "activity.csv") -> ImportFile {
        func row(_ booking: Booking, type: String, prefix: String) -> [String] {
            let amount = booking.amount.replacingOccurrences(of: ".", with: ",")
            return [booking.germanDay, booking.shop, type, booking.code ?? "EUR", amount, amount,
                    "\(prefix)-\(booking.day)-\(abs(booking.cents))", booking.cents < 0 ? "Debit" : "Credit",
                    booking.cents < 0 ? "" : purchases.first { $0.day == booking.day && $0.shop == booking.shop }
                        .map { "SALE-\($0.day)-\(abs($0.cents))" } ?? ""]
        }
        let header = ["Datum", "Name", "Typ", "Währung", "Brutto", "Netto", "Transaktionscode", "Auswirkung auf Guthaben",
                      "Zugehöriger Transaktionscode"]
        let rows = purchases.map { row($0, type: "Allgemeine Zahlung", prefix: "SALE") }
            + funding.map { row($0, type: "Bankgutschrift auf PayPal-Konto", prefix: "FUND") }
        return ImportFile(name: name, data: OutsideFiles.data([header] + rows.sorted { $0[0] < $1[0] }, separator: ","))
    }

    private struct Desk {
        let phone: PhoneBackend
        let store: DashboardStore
        let imports: ImportStore
        let work: PhoneWork

        @MainActor static func open(_ currency: HomeCurrency = .euro, engine: AresiumEngine? = nil) async throws -> Desk {
            let phone: PhoneBackend
            if let engine {
                phone = try await PhoneCountingTests.backend(chosen: ["groceries", "hobbies"], engine: engine)
            } else {
                phone = try await PhoneTest.backend(chosen: ["groceries", "hobbies"])
            }
            _ = try await phone.setHomeCurrency(currency)
            phone.today = { "2025-12-31" }
            let store = DashboardStore(phone: phone, showsCurrency: false)
            return Desk(phone: phone, store: store,
                        imports: ImportStore(dashboard: store, background: PhoneActivity(),
                                             bannerScheduler: ImportTestTimer().schedule, batchSleep: {}),
                        work: PhoneWork(phone))
        }

        @MainActor func give(_ files: [ImportFile]) async {
            imports.debugImport(files)
            await imports.pendingImportsFinished()
        }

        @MainActor func answer() async throws {
            let question = try #require(imports.question)
            let window = imports.window(for: question, phone: phone)
            await window.settled()
            try #require(await window.yes(), "\(window.problem ?? "")")
            await imports.pendingImportsFinished()
        }

        @MainActor func take(_ files: ImportFile...) async throws {
            await give(files)
            for _ in files where imports.question != nil { try await answer() }
            try checkResult()
        }

        @MainActor func checkResult() throws {
            try #require(imports.question == nil)
            try #require(!imports.canRetry)
            let banner = try #require(imports.banner)
            try #require(!banner.results.isEmpty)
            try #require(!banner.results.contains { $0.failed }, "\(banner.results.map(\.displayMessage))")
        }

        @MainActor func payment(_ booking: Booking, fromPaypal: Bool = false) async throws -> LedgerPayment {
            let payments = try await phone.ledger.payments()
            let matches = payments.filter {
                ($0.source == "paypal") == fromPaypal && $0.bookingDate.prefix(10) == booking.day
                    && $0.currency == booking.code && Self.cents($0.amountValue) == booking.cents
            }
            try #require(matches.count == 1, "\(booking.line())")
            return try #require(matches.first)
        }

        @MainActor func id(_ booking: Booking, fromPaypal: Bool = false) async throws -> String {
            try await payment(booking, fromPaypal: fromPaypal).id
        }

        @MainActor func sort(_ id: String, into category: String) async throws {
            try await phone.ledger.setCategory(id, category: category, source: .single)
            try await phone.refresh()
            await store.reload()
        }

        private static func cents(_ amount: Double) -> Int { Int((amount * 100).rounded()) }

        @MainActor func totals(_ expense: Int, income: Int = 0, months: [String: Int] = [:],
                               sourceLocation: SourceLocation = #_sourceLocation) async throws {
            await store.reload()
            let dashboard = try #require(store.dashboard, sourceLocation: sourceLocation)
            #expect(Self.cents(dashboard.total.expense) == expense, sourceLocation: sourceLocation)
            #expect(Self.cents(dashboard.total.income) == income, sourceLocation: sourceLocation)
            for (month, expected) in months {
                #expect(Self.cents(dashboard.byMonth[month]?.expense ?? 0) == expected, "\(month)", sourceLocation: sourceLocation)
            }
        }

        @MainActor func transaction(_ id: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> Transaction {
            try #require(store.dashboard?.transactions.first { $0.id == id }, "\(id)", sourceLocation: sourceLocation)
        }

        @MainActor func mark(_ id: String, _ matched: Bool?, topUp: Bool? = nil,
                             sourceLocation: SourceLocation = #_sourceLocation) throws {
            let row = try transaction(id, sourceLocation: sourceLocation)
            #expect((row.paypalTopUp == true) == (topUp ?? (matched != nil)), sourceLocation: sourceLocation)
            #expect(row.paypalMatched == matched, sourceLocation: sourceLocation)
        }

        @MainActor func notCounted(_ id: String) throws -> NotCountedPayment {
            let key = try #require(try transaction(id).nameKey)
            return try #require(store.namePage(key)?.notCounted.first { $0.id == id })
        }

        @MainActor func wording(_ id: String, matched: Bool, paired: Bool = false,
                                sourceLocation: SourceLocation = #_sourceLocation) throws {
            let row = try notCounted(id)
            // As for any payment that doesn't count: its category, named in the dashboard's language, and its account.
            let ordinary = "Own transfers" + (row.transaction.accountName.map { ", " + $0 } ?? "")
            let english = paired ? "The purchase in PayPal’s file counts"
                : matched ? ordinary : "No match in PayPal’s file: doesn’t count"
            let german = paired ? "Der Einkauf aus der PayPal-Datei zählt"
                : matched ? ordinary : "Kein Treffer in der PayPal-Datei: zählt nicht"
            #expect(row.line(language: .english) == english, sourceLocation: sourceLocation)
            #expect(row.line(language: .german) == german, sourceLocation: sourceLocation)
        }

        /// What the result names. `pairs`: the payments whose purchase counts instead; it doesn't name them.
        @MainActor func notices(pairs: Set<String>? = nil, mayCountTwice: Set<String> = [], leftOut: Set<String> = [], visibleOnly: Bool = false,
                                sourceLocation: SourceLocation = #_sourceLocation) throws {
            let banner = try #require(imports.banner, sourceLocation: sourceLocation)
            let dashboard = try #require(store.dashboard, sourceLocation: sourceLocation)
            var kinds: [PaypalNotice.Kind] = []
            if !mayCountTwice.isEmpty { kinds.append(.mayCountTwice) }
            if !leftOut.isEmpty { kinds.append(.leftOut) }
            func expectedIDs(_ kind: PaypalNotice.Kind) -> Set<String> {
                switch kind {
                case .mayCountTwice: mayCountTwice
                case .leftOut: leftOut
                }
            }
            if !visibleOnly {
                #expect(banner.paypalNotices.map(\.kind) == kinds, sourceLocation: sourceLocation)
                for notice in banner.paypalNotices {
                    #expect(notice.ids == expectedIDs(notice.kind), sourceLocation: sourceLocation)
                }
            }
            if let pairs {
                #expect(Set(dashboard.transactions.filter { $0.paypalMark == .purchaseCounts }.map(\.id)) == pairs, sourceLocation: sourceLocation)
            }
            let visible = imports.visiblePaypalNotices(banner)
            #expect(visible.map(\.kind) == kinds, sourceLocation: sourceLocation)
            for notice in visible {
                let rows = notice.rows(in: dashboard)
                let expected = expectedIDs(notice.kind)
                #expect(Set(rows.map(\.id)) == expected && rows.count == expected.count, sourceLocation: sourceLocation)
            }
        }
    }

    nonisolated enum Arrival: CaseIterable, Sendable { case bankFirst, paypalFirst, together }

    @Test(arguments: Arrival.allCases)
    func onePayPalAccountOnAJointBankAccount(_ order: Arrival) async throws {
        let desk = try await Desk.open()
        let matched = Self.debit("2025-09-12", 2_317)
        let missing = Self.debit("2025-09-19", 4_283, "Ivory Kite Books")
        let snack = Booking("2025-09-16", -719, "Marble Finch Cafe", "Lunch", "EUR")
        let pay = Booking("2025-09-25", 12_345, "Silver Spruce Works", "Salary", "EUR")
        let sale = Self.purchase("2025-09-11", 2_317)
        let bank = Self.bank([matched, missing, snack, pay])
        let paypal = Self.paypal(Self.edges() + [sale], funding: [Booking(sale.day, 2_317, Self.shop, "", "EUR")])

        switch order {
        case .bankFirst:
            try await desk.take(bank)
            try await desk.totals(2_317 + 4_283 + 719, income: 12_345)
            try desk.notices()
            try await desk.take(paypal)
        case .paypalFirst:
            try await desk.take(paypal)
            try await desk.totals(2_317 + 137 + 263)
            try desk.notices()
            try await desk.take(bank)
        case .together:
            try await desk.take(bank, paypal)
        }

        try await desk.totals(2_317 + 719 + 137 + 263, income: 12_345)
        let match = try await desk.id(matched), miss = try await desk.id(missing)
        let snackID = try await desk.id(snack), saleID = try await desk.id(sale, fromPaypal: true)
        try desk.notices(pairs: [match], leftOut: [miss])
        try desk.mark(match, true)
        try desk.mark(miss, false)
        try desk.mark(snackID, nil)
        try desk.mark(saleID, nil)
        try desk.wording(match, matched: true, paired: true)
        try desk.wording(miss, matched: false)
        let notice = try #require(desk.imports.banner?.paypalNotices.last)
        #expect(notice.message(language: .english).replacingOccurrences(of: "\u{00A0}", with: " ")
                == "Check 1 payment to PayPal")
        #expect(notice.message(language: .german).replacingOccurrences(of: "\u{00A0}", with: " ")
                == "Prüfe 1 Zahlung an PayPal")

        desk.imports.close()
        #expect(desk.imports.banner == nil)
        try await desk.take(paypal, bank)
        #expect(desk.imports.banner?.results.map(\.added) == [0, 0])
        try await desk.totals(2_317 + 719 + 137 + 263, income: 12_345)
        try desk.notices()
        try desk.wording(miss, matched: false)
    }

    @Test(arguments: [false, true])
    func onePurchaseExplainsOneOfTwoEqualDebits(hasFunding: Bool) async throws {
        let desk = try await Desk.open()
        let nearer = Self.debit("2025-09-12", 3_173)
        let farther = Self.debit("2025-09-21", 3_173, "Ivory Kite Books")
        let sale = Self.purchase("2025-09-11", 3_173)
        let funding = Booking(sale.day, 3_173, Self.shop, "", "EUR")
        try await desk.take(Self.bank([farther, nearer]),
                            Self.paypal(Self.edges() + [sale], funding: hasFunding ? [funding] : []))
        try await desk.totals(3_173 + 137 + 263)
        var near = try await desk.id(nearer), far = try await desk.id(farther)
        // With a deposit one of the two is in the pair; which one is the engine's to say.
        if hasFunding, desk.store.dashboard?.pairs?.map(\.bank) == [far] { swap(&near, &far) }
        try desk.notices(pairs: hasFunding ? [near] : [], leftOut: [far])
        try desk.mark(near, true)
        try desk.mark(far, false)
        try desk.wording(far, matched: false)
    }

    @Test func aCloserDebitCanTakeAnExistingMatch() async throws {
        let desk = try await Desk.open()
        let earlierImport = Self.debit("2025-09-22", 3_226)
        let laterImport = Self.debit("2025-09-13", 3_226)
        try await desk.take(Self.bank([earlierImport]), Self.paypal(Self.edges() + [Self.purchase("2025-09-12", 3_226)]))
        try await desk.totals(3_226 + 137 + 263)
        let displaced = try await desk.id(earlierImport)
        try desk.notices()
        try desk.mark(displaced, true)
        desk.imports.close()

        try await desk.take(Self.bank([laterImport], name: "extra.csv"))
        try await desk.totals(3_226 + 137 + 263)
        try desk.notices(leftOut: [displaced])
        try desk.mark(displaced, false)
        try desk.mark(try await desk.id(laterImport), true)
    }

    @Test func bankCoverageExtendsThreeDaysAtEachEnd() async throws {
        let desk = try await Desk.open()
        let dayBefore = Self.debit("2025-08-29", 2_100)
        let dayAfter = Self.debit("2025-10-03", 2_200)
        let outsideBefore = Self.debit("2025-08-28", 2_300)
        let outsideAfter = Self.debit("2025-10-04", 2_400)
        try await desk.take(Self.bank([outsideBefore, dayBefore, dayAfter, outsideAfter]), Self.paypal(Self.edges()))
        try await desk.totals(2_300 + 137 + 263 + 2_400,
                              months: ["2025-08": 2_300, "2025-09": 137 + 263, "2025-10": 2_400])
        let before = try await desk.id(dayBefore), after = try await desk.id(dayAfter)
        try desk.notices(leftOut: [before, after])
        try desk.mark(before, false)
        try desk.mark(after, false)
        try desk.mark(try await desk.id(outsideBefore), nil)
        try desk.mark(try await desk.id(outsideAfter), nil)
        let notice = try #require(desk.imports.banner?.paypalNotices.first)
        #expect(notice.message(language: .english).replacingOccurrences(of: "\u{00A0}", with: " ")
                == "Check 2 payments to PayPal")
        #expect(notice.message(language: .german).replacingOccurrences(of: "\u{00A0}", with: " ")
                == "Prüfe 2 Zahlungen an PayPal")
        #expect(notice.guidance(language: .english) == "They don’t count. Is a whole purchase missing? Tap its payment and choose a category.")
        #expect(notice.guidance(language: .german) == "Sie zählen nicht mit. Fehlt ein ganzer Einkauf? Tippe die Zahlung an und wähle eine Kategorie.")
    }

    nonisolated struct PurchaseDay: Sendable {
        let day: String
        let matches: Bool
    }

    nonisolated static let purchaseDays = [
        PurchaseDay(day: "2025-08-16", matches: true),  // 45 days before September 30
        PurchaseDay(day: "2025-08-15", matches: false),
        PurchaseDay(day: "2025-10-03", matches: true),  // 3 days after September 30
        PurchaseDay(day: "2025-10-04", matches: false),
    ]

    @Test(arguments: purchaseDays)
    func aCoveredDebitHasItsOwnWindowForAMatch(_ purchaseDay: PurchaseDay) async throws {
        let desk = try await Desk.open()
        let debit = Self.debit("2025-09-30", 5_161)
        try await desk.take(Self.bank([debit]),
                            Self.paypal(Self.edges("2025-08-01", "2025-10-31") + [Self.purchase(purchaseDay.day, 5_161)]))
        try await desk.totals(5_161 + 137 + 263)
        let id = try await desk.id(debit)
        try desk.notices(leftOut: purchaseDay.matches ? [] : [id])
        try desk.mark(id, purchaseDay.matches)
        try desk.wording(id, matched: purchaseDay.matches)
    }

    @Test(arguments: [false, true])
    func aMonthBetweenFilesOrInsideOneZip(zipped: Bool) async throws {
        let desk = try await Desk.open()
        let august = Self.debit("2025-08-17", 1_103)
        let september = Self.debit("2025-09-15", 2_207)
        let october = Self.debit("2025-10-17", 3_309)
        let first = Self.paypal(Self.edges("2025-08-01", "2025-08-31"), name: "august.csv")
        let last = Self.paypal(Self.edges("2025-10-01", "2025-10-31"), name: "october.csv")
        try await desk.take(Self.bank([august, september, october]))
        try await desk.totals(1_103 + 2_207 + 3_309)
        if zipped {
            try await desk.take(.zip([(first.name, first.data), (last.name, last.data)], name: "activity.zip"))
        } else {
            try await desk.take(first, last)
        }
        let gap = zipped ? 0 : 2_207
        try await desk.totals(2 * (137 + 263) + gap, months: ["2025-08": 400, "2025-09": gap, "2025-10": 400])
        let a = try await desk.id(august), s = try await desk.id(september), o = try await desk.id(october)
        try desk.notices(leftOut: zipped ? [a, s, o] : [a, o])
        try desk.mark(a, false)
        try desk.mark(s, zipped ? false : nil)
        try desk.mark(o, false)
    }

    @Test(arguments: [false, true])
    func partFromTheBalance(hasFunding: Bool) async throws {
        let desk = try await Desk.open()
        let debit = Self.debit("2025-09-16", 1_823)
        let sale = Self.purchase("2025-09-15", 4_719)
        let funding = Booking(sale.day, 1_823, Self.shop, "", "EUR")
        try await desk.take(Self.bank([debit]), Self.paypal(Self.edges() + [sale], funding: hasFunding ? [funding] : []))
        try await desk.totals(4_719 + 137 + 263)
        let id = try await desk.id(debit)
        try desk.notices(pairs: hasFunding ? [id] : [], leftOut: hasFunding ? [] : [id])
        try desk.mark(id, hasFunding)
        try desk.wording(id, matched: hasFunding, paired: hasFunding)
    }

    @Test(arguments: [false, true])
    func theWholePurchaseCountsAcrossThreeInstalments(firstFundingRow: Bool) async throws {
        let desk = try await Desk.open()
        let first = Self.debit("2025-09-15", 2_475)
        let second = Self.debit("2025-10-15", 2_475)
        let third = Self.debit("2025-11-15", 2_475)
        let sale = Self.purchase("2025-09-14", 7_425)
        let funding = Booking(sale.day, 2_475, Self.shop, "", "EUR")
        try await desk.take(Self.bank([first, second, third]),
                            Self.paypal(Self.edges("2025-09-01", "2025-11-30") + [sale],
                                        funding: firstFundingRow ? [funding] : []))
        try await desk.totals(7_425 + 137 + 263, months: ["2025-09": 7_425 + 137, "2025-10": 0, "2025-11": 263])
        let a = try await desk.id(first), b = try await desk.id(second), c = try await desk.id(third)
        try desk.notices(pairs: firstFundingRow ? [a] : [], leftOut: firstFundingRow ? [b, c] : [a, b, c])
        try desk.mark(a, firstFundingRow)
        try desk.mark(b, false)
        try desk.mark(c, false)
    }

    @Test func categorisingFromTheListCountsOnlyThatDebitAndUndoRestoresTheNotice() async throws {
        try await AppLanguage.$scoped.withValue(.english) {
            let desk = try await Desk.open()
            let matched = Self.debit("2025-09-14", 1_513)
            let missing = Self.debit("2025-09-22", 2_621)
            try await desk.take(Self.bank([matched, missing]),
                                Self.paypal(Self.edges() + [Self.purchase("2025-09-13", 1_513)]))
            let base = 1_513 + 137 + 263
            try await desk.totals(base)
            let match = try await desk.id(matched), miss = try await desk.id(missing)
            try desk.notices(leftOut: [miss])
            let banner = try #require(desk.imports.banner)
            let notice = try #require(desk.imports.visiblePaypalNotices(banner).first)
            let dashboard = try #require(desk.store.dashboard)
            let row = try #require(notice.rows(in: dashboard).first)
            let key = try #require(row.transaction.nameKey)
            #expect(Set(desk.store.namePage(key)?.notCounted.map(\.id) ?? []) == [match, miss])

            let change = try await desk.store.switchCategory(ids: [row.id], to: "Groceries")
            try await desk.totals(base + 2_621)
            try desk.notices(visibleOnly: true)
            #expect(desk.store.namePage(key)?.notCounted.map(\.id) == [match])
            try desk.mark(match, true)
            try desk.mark(miss, false, topUp: false)

            #expect(try await change.undo.perform() == .undone)
            try await desk.totals(base)
            try desk.notices(leftOut: [miss], visibleOnly: true)
            #expect(Set(desk.store.namePage(key)?.notCounted.map(\.id) ?? []) == [match, miss])
            try desk.mark(match, true)
            try desk.mark(miss, false)
        }
    }

    @Test func aLaterFileBringsTheMissingPurchase() async throws {
        let desk = try await Desk.open()
        let debit = Self.debit("2025-09-18", 6_271)
        try await desk.take(Self.bank([debit]), Self.paypal(Self.edges()))
        try await desk.totals(137 + 263)
        let id = try await desk.id(debit)
        try desk.notices(leftOut: [id])

        let lunch = Booking("2025-10-15", -317, "Marble Finch Cafe", "Lunch", "EUR")
        try await desk.take(Self.bank([lunch], name: "october.csv"))
        try await desk.totals(137 + 263 + 317)
        try desk.notices(leftOut: [id])

        try await desk.take(Self.paypal([Self.purchase("2025-09-17", 6_271)], name: "extra-paypal.csv"))
        try await desk.totals(137 + 263 + 317 + 6_271, months: ["2025-09": 137 + 263 + 6_271, "2025-10": 317])
        try desk.notices(visibleOnly: true)
        try desk.mark(id, true)
        try desk.wording(id, matched: true)
    }

    @Test(arguments: [CategoryCatalog.ownTransfers, CategoryCatalog.savings])
    func anEarlierChoiceToTakeADebitOutDoesNotNameIt(_ category: String) async throws {
        let desk = try await Desk.open()
        let chosen = Self.debit("2025-09-16", 4_153)
        let other = Self.debit("2025-09-21", 5_167)
        try await desk.take(Self.bank([chosen, other]))
        let chosenID = try await desk.id(chosen), otherID = try await desk.id(other)
        try await desk.sort(chosenID, into: category)
        try await desk.totals(5_167)

        try await desk.take(Self.paypal(Self.edges()))
        try await desk.totals(137 + 263)
        try desk.notices(leftOut: [otherID])
        try desk.mark(otherID, false)
        let stored = try await desk.payment(chosen)
        #expect(stored.category == category && stored.categorySource == .single)
    }

    @Test func aForeignDebitNeverEntersTheHomeTotalOrNotice() async throws {
        let desk = try await Desk.open()
        let foreign = Self.debit("2025-09-17", 2_929, currency: "GBP")
        let local = Self.debit("2025-09-18", 3_373)
        let foreignSale = Self.purchase("2025-09-17", 3_373, currency: "GBP")
        try await desk.take(Self.bank([foreign, local]))
        try await desk.totals(3_373)
        try await desk.take(Self.paypal(Self.edges() + [foreignSale]))
        try await desk.totals(137 + 263)
        let id = try await desk.id(local)
        try desk.notices(leftOut: [id])
        try desk.mark(id, false)
        let stillStored = try await desk.payment(foreign)
        #expect(stillStored.currency == "GBP")
    }

    @Test func matchingAndNoticesWorkWithPoundsAsHome() async throws {
        try await HomeTest.open("GB") {
            let desk = try await Desk.open(HomeTest.pounds)
            let yes = Self.debit("2025-09-15", 2_731, currency: "GBP")
            let no = Self.debit("2025-09-18", 3_443, currency: "GBP")
            let activity = ImportFile(name: "activity-gb.csv", data: Data("""
            Date,Time,Time zone,Name,Type,Status,Currency,Gross,Fee,Net,From Email Address,To Email Address,Transaction ID,Shipping Address,Address Status,Item Title,Item ID,Postage and Packaging Amount,Insurance Amount,VAT,Option 1 Name,Option 1 Value,Option 2 Name,Option 2 Value,Reference Txn ID,Invoice Number,Custom Number,Quantity,Receipt ID,Balance,Address Line 1,Address Line 2/District/Neighbourhood,Town/City,County,Postcode,Country,Contact Phone Number,Subject,Note,Country Code,Balance Impact
            14/09/2025,12:00:00,BST,Alder Thread Studio,General Payment,Completed,GBP,-27.31,0.00,-27.31,,,THREADSALE1,,,,,,,,,,,,,,,,,-27.31,,,,,,,,,,,Debit
            23/09/2025,12:00:00,BST,Copper Reed Flowers,General Payment,Completed,GBP,-4.47,0.00,-4.47,,,REEDSALE1,,,,,,,,,,,,,,,,,-31.78,,,,,,,,,,,Debit

            """.utf8))
            try await desk.take(Self.bank([yes, no]), activity)
            try await desk.totals(2_731 + 447)
            #expect(desk.store.dashboard?.homeCurrency.code == "GBP")
            let match = try await desk.id(yes), miss = try await desk.id(no)
            try desk.notices(leftOut: [miss])
            try desk.mark(match, true)
            try desk.mark(miss, false)
        }
    }

    @Test func excludingReadmittingAndDeletingPayPalChangesWhichRowsCount() async throws {
        let desk = try await Desk.open()
        let matched = Self.debit("2025-09-15", 2_319)
        let missing = Self.debit("2025-09-20", 2_831)
        let paypal = Self.paypal(Self.edges() + [Self.purchase("2025-09-14", 2_319)])
        try await desk.take(Self.bank([matched, missing]), paypal)
        try await desk.totals(2_319 + 137 + 263)
        let match = try await desk.id(matched), miss = try await desk.id(missing)
        try desk.notices(leftOut: [miss])

        let records = try await desk.phone.ledger.importRecords()
        let record = try #require(records.first { $0.fileName == paypal.name })
        try await desk.phone.setImportLeftOut(record.id, to: true)
        try await desk.totals(2_319 + 2_831)
        try desk.notices(visibleOnly: true)
        try desk.mark(match, nil)
        try desk.mark(miss, nil)

        try await desk.phone.setImportLeftOut(record.id, to: false)
        try await desk.totals(2_319 + 137 + 263)
        try desk.notices(leftOut: [miss], visibleOnly: true)
        try desk.mark(match, true)
        try desk.mark(miss, false)

        let plan = try await desk.phone.deletionPlan(record.id)
        try await desk.phone.deleteImport(record.id, plan: plan)
        try await desk.totals(2_319 + 2_831)
        try desk.notices(visibleOnly: true)
        try desk.mark(match, nil)
        try desk.mark(miss, nil)
        #expect(try await desk.phone.ledger.payments().count == 2)
    }

    nonisolated enum Interruption: CaseIterable, Sendable { case beforeSave, afterSave }

    @Test(arguments: Interruption.allCases)
    func retryComparesWithTheLedgerBeforeTheFirstAttempt(_ point: Interruption) async throws {
        let desk = try await Desk.open()
        let debit = Self.debit("2025-09-19", 4_761)
        let file = Self.paypal(Self.edges())
        try await desk.take(Self.bank([debit]))
        try await desk.totals(4_761)
        let id = try await desk.id(debit)
        desk.imports.close()

        switch point {
        case .beforeSave: await desk.phone.ledger.failNextSaveForTesting()
        case .afterSave: desk.phone.beforeSort = { throw CancellationError() }
        }
        await desk.give([file])
        desk.phone.beforeSort = nil
        try #require(desk.imports.canRetry)
        #expect(try await desk.phone.ledger.payments().count == (point == .beforeSave ? 1 : 3))

        await desk.imports.importPendingFiles()
        await desk.imports.pendingImportsFinished()
        try desk.checkResult()
        try await desk.totals(137 + 263)
        try desk.notices(leftOut: [id])
        try desk.mark(id, false)
        #expect(try await desk.phone.ledger.payments().count == 3)

        desk.imports.close()
        try await desk.take(file)
        try await desk.totals(137 + 263)
        try desk.notices()
    }

    @Test func aConfirmationAtTheStartOfASelectionKeepsBothLaterNoticeRows() async throws {
        let desk = try await Desk.open()
        let august = Self.debit("2025-08-18", 1_527)
        let october = Self.debit("2025-10-18", 2_631)
        try await desk.take(Self.bank([august, october]))
        try await desk.totals(1_527 + 2_631)
        let a = try await desk.id(august), o = try await desk.id(october)
        desk.imports.close()

        let asks = Self.bank([Booking("2025-09-16", -521, "Marble Finch Cafe", "Lunch", nil)], name: "currency.csv")
        let first = Self.paypal(Self.edges("2025-08-01", "2025-08-31"), name: "august.csv")
        let second = Self.paypal(Self.edges("2025-10-01", "2025-10-31"), name: "october.csv")
        await desk.give([asks, first, second])
        try #require(desk.imports.question != nil)
        #expect(try await desk.phone.ledger.payments().count == 2)
        try await desk.totals(1_527 + 2_631)
        try await desk.answer()
        try desk.checkResult()
        try await desk.totals(521 + 2 * (137 + 263), months: ["2025-08": 400, "2025-09": 521, "2025-10": 400])
        try desk.notices(leftOut: [a, o])
        try desk.mark(a, false)
        try desk.mark(o, false)
    }

    @Test func theTwoKindsNameDifferentDebitsInOneResult() async throws {
        let desk = try await Desk.open()
        let stillCounts = Self.debit("2025-09-15", 1_873)
        let missing = Self.debit("2025-09-20", 2_947)
        try await desk.take(Self.bank([stillCounts, missing]))
        let sorted = try await desk.id(stillCounts), left = try await desk.id(missing)
        try await desk.sort(sorted, into: "groceries")
        try await desk.totals(1_873 + 2_947)
        try await desk.take(Self.paypal(Self.edges() + [Self.purchase("2025-09-14", 1_873)]))
        try await desk.totals(2 * 1_873 + 137 + 263)
        try desk.notices(mayCountTwice: [sorted], leftOut: [left])
        try desk.mark(sorted, true, topUp: false)
        try desk.mark(left, false)
    }

    @Test func aDebitWithAJoinedReceiptCanStillBeLeftOutAndNamed() async throws {
        let desk = try await Desk.open()
        let debit = Self.debit("2025-09-20", 2_989)
        try await desk.take(Self.bank([debit]))
        let id = try await desk.id(debit)
        let receipt = ReceiptDraft(date: debit.day, shop: Self.shop, total: 29.89, currency: "EUR", method: .card,
                                   category: nil, categorySource: .none, rows: [], from: "text").receipt()
        try await desk.phone.ledger.addReceipt(receipt)
        _ = try await desk.phone.join(receipt: receipt, to: id)
        try #require(try await desk.phone.ledger.receipt(joinedTo: id) != nil)
        try await desk.totals(2_989)

        try await desk.take(Self.paypal(Self.edges()))
        try await desk.totals(137 + 263)
        try desk.notices(leftOut: [id])
        try desk.mark(id, false)
        #expect(try await desk.phone.ledger.receipt(joinedTo: id) != nil)
    }
}
