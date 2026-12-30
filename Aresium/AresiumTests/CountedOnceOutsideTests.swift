import Foundation
import Testing
@testable import Aresium

/// A purchase paid with PayPal stands in PayPal's file and, as a debit, in the bank's. It counts once, whichever file came first
/// and however the person sorted it, until the person lets the bank's payment count too. Everything here is made up. What a
/// test expects are the payments that count, written out by hand and added up by `sums`, never what the app shows.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct CountedOnceOutsideTests {
    private typealias B = OutsideBooking

    private nonisolated static let groceries = "Groceries", hobbies = "Hobbies", household = "Household"
    private nonisolated static let unsorted = CategoryName.uncategorised, transfers = "Own transfers"
    private nonisolated static let ids = [groceries: "groceries", hobbies: "hobbies", household: "household", "Cash": "cash",
                                          transfers: CategoryCatalog.ownTransfers, "Savings & investing": CategoryCatalog.savings]

    // MARK: the files

    /// A row of PayPal's file.
    private nonisolated struct P: Hashable {
        let day: String
        let cents: Int
        let shop: String
        var type = "Allgemeine Zahlung"
        /// The purchase that a deposit names.
        var of: String?
        /// Tells equal rows of one day apart.
        var number = 0
        var status = "Abgeschlossen"

        var isPurchase: Bool { type == "Allgemeine Zahlung" }

        var id: String { "MADEUP-\(type.prefix(9))-\(day)-\(cents)-\(shop)-\(number)" }

        /// The money PayPal took from the bank for this purchase: all of it, or this part.
        func paid(_ part: Int? = nil, on later: String? = nil) -> P {
            P(day: later ?? day, cents: part ?? -cents, shop: shop, type: "Bankgutschrift auf PayPal-Konto", of: id, number: number)
        }
    }

    private nonisolated static func buy(_ day: String, _ cents: Int, _ shop: String = "Quarz Atelier", number: Int = 0) -> P {
        P(day: day, cents: cents, shop: shop, number: number)
    }

    private nonisolated static func debit(_ day: String, _ cents: Int, _ shop: String = "Quarz Atelier") -> B {
        B(day, cents, "PayPal Europe S.a.r.l. et Cie S.C.A", "Ihr Einkauf bei \(shop)", "EUR")
    }

    private nonisolated static func german(_ cents: Int) -> String {
        (cents < 0 ? "-" : "") + "\(abs(cents) / 100)," + String(format: "%02d", abs(cents) % 100)
    }

    private nonisolated static func paypal(_ rows: [P], name: String = "paypal.csv") -> ImportFile {
        let header = "Datum,Uhrzeit,Zeitzone,Name,Typ,Status,Währung,Brutto,Gebühr,Netto,Transaktionscode,Zugehöriger Transaktionscode,Auswirkung auf Guthaben"
        let lines = rows.sorted { $0.day < $1.day }.map { row in
            let day = row.day.split(separator: "-").reversed().joined(separator: ".")
            return [day, "12:00:00", "Europe/Berlin", row.isPurchase ? row.shop : "", row.type, row.status, "EUR", "\"\(german(row.cents))\"",
                    "\"0,00\"", "\"\(german(row.cents))\"", row.id, row.of ?? "", row.cents < 0 ? "Debit" : "Credit"].joined(separator: ",")
        }
        return ImportFile(name: name, data: Data((([header] + lines).joined(separator: "\n") + "\n").utf8))
    }

    /// `balances`: what the bank prints beside each row.
    private nonisolated static func bank(_ rows: [B], balances: [B: Int] = [:], name: String = "bank.csv") -> ImportFile {
        let header = "IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung"
        let lines = rows.map { row in
            [OutsideFiles.iban, row.germanDay, row.germanDay, row.shop, "Lastschrift", row.text, german(abs(row.cents)), "EUR",
             row.cents < 0 ? "S" : "H", balances[row].map { german($0) } ?? ""].joined(separator: ";")
        }
        return ImportFile(name: name, data: Data((([header] + lines).joined(separator: "\n") + "\n").utf8))
    }

    // MARK: what counts

    /// A payment that counts, in each of its categories.
    private nonisolated struct E {
        let month: String, cents: Int, categories: [String]
        init(_ month: String, _ cents: Int, _ categories: String...) { (self.month, self.cents, self.categories) = (month, cents, categories) }
    }

    /// The sums of these payments: by month and in all, by side, and by category of each side.
    private nonisolated static func sums(_ entries: [E]) -> [String] {
        var sums: [String: Int] = [:]
        for entry in entries {
            let side = entry.cents < 0 ? "spent" : "income"
            for time in [entry.month, "all"] {
                sums["\(time) \(side)", default: 0] += abs(entry.cents)
                for category in entry.categories { sums["\(time) \(side) \(category)", default: 0] += abs(entry.cents) }
            }
        }
        return sums.filter { $0.value != 0 }.map { "\($0.key) \($0.value)" }.sorted()
    }

    private nonisolated static func sums(_ dashboard: Dashboard) -> [String] {
        func cents(_ value: Double) -> Int { Int((value * 100).rounded()) }
        func lines(_ time: String, _ totals: Totals) -> [(String, Int)] {
            [("\(time) income", cents(totals.income)), ("\(time) spent", cents(totals.expense))]
                + totals.incomeBuckets.map { ("\(time) income \($0.name)", cents($0.total)) }
                + totals.categories.map { ("\(time) spent \($0.name)", cents($0.total)) }
        }
        return (lines("all", dashboard.total) + dashboard.byMonth.flatMap { lines($0.key, $0.value.totals) })
            .filter { $0.1 != 0 }.map { "\($0.0) \($0.1)" }.sorted()
    }

    /// What each account changed by in each month, and the bank's balance at its end; without the ones where nothing changed.
    private static func accounts(_ dashboard: Dashboard) throws -> [String] {
        let projection = try #require(dashboard.accounts)
        try #require(projection.error == nil)
        return projection.months.flatMap { month, point in
            point.rows.compactMap { row -> String? in
                if row.accountId == "paypal" { return row.changeCents == 0 ? nil : "\(month) PayPal \(row.changeCents)" }
                return "\(month) bank \(row.changeCents) balance \(row.balanceCents.map(String.init) ?? "unknown")"
            }
        }.sorted()
    }

    // MARK: the person

    @MainActor
    private struct Desk {
        let phone: PhoneBackend
        let store: DashboardStore
        let imports: ImportStore

        init(_ phone: PhoneBackend) {
            self.phone = phone
            store = DashboardStore(phone: phone, showsCurrency: false)
            imports = ImportStore(dashboard: store, background: PhoneActivity(), bannerScheduler: ImportTestTimer().schedule, batchSleep: {})
        }

        static func open(chosen: [String] = ["groceries", "hobbies", "household"], defaults: UserDefaults? = nil) async throws -> Desk {
            let phone = try await PhoneCountingTests.backend(chosen: chosen, defaults: defaults)
            _ = try await phone.setHomeCurrency(.euro)
            return Desk(phone)
        }

        /// The next start of the app, with this engine.
        func restarted(version: String = "counting-test", defaults: UserDefaults = PhoneTest.defaults()) async throws -> Desk {
            let next = PhoneBackend(ledger: phone.ledger, engine: phone.engine, defaults: defaults, engineVersion: { version })
            next.today = { "2025-10-30" }
            try await next.load()
            let desk = Desk(next)
            await desk.reload()
            return desk
        }

        /// This backup in a new store.
        func restored(_ data: Data? = nil) async throws -> Desk {
            let desk = try await Desk.open(chosen: [])
            let backup = if let data { data } else { try await phone.export().encoded() }
            try await desk.phone.restore(backup)
            return desk
        }

        /// The screen shows what the store has now. A load that is still running is waited for, as a second one starts none.
        func reload() async {
            await waitForState { !store.isLoading }
            await store.reload(language: .english)
        }

        /// The files arrive in one go, and a window is answered with Yes. Returns the result.
        @discardableResult
        func take(_ files: ImportFile...) async throws -> ImportBanner {
            imports.debugImport(files)
            await imports.pendingImportsFinished()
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
            return banner
        }

        private func payment(paypal: Bool, _ day: String, _ cents: Int, shop: String? = nil) async throws -> LedgerPayment {
            let found = try await phone.ledger.payments().filter {
                ($0.source == "paypal") == paypal && $0.bookingDate.hasPrefix(day) && Int(($0.amountValue * 100).rounded()) == cents
                    && (shop == nil || $0.counterparty == shop)
            }
            try #require(found.count == 1, "\(found.count) payments of \(day) \(cents)")
            return found[0]
        }
        func payment(_ row: B) async throws -> LedgerPayment { try await payment(paypal: false, row.day, row.cents) }
        func payment(_ row: P) async throws -> LedgerPayment {
            try await payment(paypal: true, row.day, row.cents, shop: row.isPurchase ? row.shop : nil)
        }
        func id(_ row: B) async throws -> String { try await payment(row).id }
        func id(_ row: P) async throws -> String { try await payment(row).id }

        /// `groceries single hobbies`: the stored category, whose choice it is, and the extra categories.
        private static func words(_ payment: LedgerPayment) -> String {
            ([payment.category ?? "-", "\(payment.categorySource)"] + payment.extraCategories.sorted()).joined(separator: " ")
        }
        func stored(_ row: B) async throws -> String { Self.words(try await payment(row)) }
        func stored(_ row: P) async throws -> String { Self.words(try await payment(row)) }
        /// Of every payment, or of one side's.
        func stored(paypal: Bool? = nil) async throws -> [String] {
            try await phone.ledger.payments().filter { paypal == nil || ($0.source == "paypal") == paypal }
                .map { "\($0.bookingDate.prefix(10)) \($0.amount) \(Self.words($0)) \($0.ownName ?? "")" }.sorted()
        }

        /// The person gives one payment this category.
        func sort(_ row: B, _ category: String, tags: [String] = [], as source: CategorySource = .single) async throws {
            try await sort(id(row), category, tags: tags, as: source)
        }
        func sort(_ row: P, _ category: String, tags: [String] = [], as source: CategorySource = .single) async throws {
            try await sort(id(row), category, tags: tags, as: source)
        }
        private func sort(_ id: String, _ category: String, tags: [String], as source: CategorySource) async throws {
            try await phone.ledger.setCategory(id, category: #require(CountedOnceOutsideTests.ids[category]),
                                               extras: tags.map { try #require(CountedOnceOutsideTests.ids[$0]) }, source: source)
            try await phone.refresh()
            await reload()
        }

        private func record(_ name: String) async throws -> LedgerImport {
            try #require(try await phone.ledger.importRecords().first { $0.fileName == name }, "no import \(name)")
        }
        func delete(_ name: String) async throws {
            let id = try await record(name).id
            try await phone.deleteImport(id, plan: try await phone.deletionPlan(id))
        }
        /// Every import of this file: its payments count as long as one of them does.
        func leaveOut(_ name: String, _ isLeftOut: Bool) async throws {
            _ = try await record(name)
            for record in try await phone.ledger.importRecords() where record.fileName == name {
                try await phone.setImportLeftOut(record.id, to: isLeftOut)
            }
        }

        func dashboard() async throws -> Dashboard {
            await reload()
            return try #require(store.dashboard)
        }
        func sums() async throws -> [String] { CountedOnceOutsideTests.sums(try await dashboard()) }

        /// Everything the store has, without the day.
        func everything() async throws -> LedgerExport { try await phone.ledger.export(on: .distantPast) }

        /// The person lets this payment count too.
        @discardableResult
        func countToo(_ row: B, in category: String? = nil) async throws -> BatchChangeResult {
            let id = try await id(row)
            await reload()
            return try #require(try await store.countToo(id, in: category), "it is refused")
        }
    }

    // MARK: a household

    /// Three purchases with their debits, one of them paid in the next month, and payments that have nothing to do with it.
    private nonisolated static let buyA = buy("2025-08-11", -2_000), debitA = debit("2025-08-13", -2_000)
    private nonisolated static let buyB = buy("2025-08-30", -4_510, "Tavrix Papier"), debitB = debit("2025-09-02", -4_510, "Tavrix Papier")
    private nonisolated static let buyC = buy("2025-09-18", -3_330), debitC = debit("2025-09-19", -3_330)
    private nonisolated static let kontor = B("2025-08-14", -1_240, "Nimbo Kontor", "Einkauf", "EUR")
    private nonisolated static let salary = B("2025-08-28", 150_000, "Lumen Works", "Zahlung August", "EUR")
    /// More than ten days after PayPal's file.
    private nonisolated static let later = debit("2025-10-20", -1_890, "Fern Kerzen")
    /// Paid from PayPal's balance, on the file's first and last day.
    private nonisolated static let first = buy("2025-08-01", -111, "Mira Blumen"), last = buy("2025-09-30", -222, "Mira Blumen")

    private nonisolated static let bankRows = [debitA, kontor, salary, debitB, debitC, later]
    /// From 1000.00 euros: 980.00, 967.60, 2467.60, 2422.50, 2389.20, 2370.30.
    private nonisolated static let printed = [debitA: 98_000, kontor: 96_760, salary: 246_760, debitB: 242_250, debitC: 238_920, later: 237_030]
    private nonisolated static let bankFile = bank(bankRows, balances: printed)
    private nonisolated static let paypalFile = paypal([first, buyA, buyA.paid(), buyB, buyB.paid(), buyC, buyC.paid(), last])

    private nonisolated static let others = [E("2025-08", -1_240, unsorted), E("2025-08", 150_000, unsorted), E("2025-10", -1_890, unsorted)]
    private nonisolated static let edges = [E("2025-08", -111, unsorted), E("2025-09", -222, unsorted)]
    /// Only the bank's file: the debits count, B's in September.
    private nonisolated static func byBank(_ a: String = groceries, _ b: String = hobbies, _ c: String = groceries) -> [E] {
        [E("2025-08", -2_000, a), E("2025-09", -4_510, b), E("2025-09", -3_330, c)] + others
    }
    /// Both files: the purchases count, B's in August.
    private nonisolated static func once(_ a: String = groceries, _ b: String = hobbies, _ c: String = groceries) -> [E] {
        [E("2025-08", -2_000, a), E("2025-08", -4_510, b), E("2025-09", -3_330, c)] + others + edges
    }

    /// The bank's file, its three debits sorted by hand.
    private static func sortedDesk(defaults: UserDefaults? = nil) async throws -> Desk {
        let desk = try await Desk.open(defaults: defaults)
        try await desk.take(bankFile)
        try await desk.sort(debitA, groceries)
        try await desk.sort(debitB, hobbies)
        try await desk.sort(debitC, groceries)
        #expect(try await desk.sums() == sums(byBank()))
        return desk
    }

    /// And PayPal's.
    private static func fullDesk(defaults: UserDefaults? = nil) async throws -> Desk {
        let desk = try await sortedDesk(defaults: defaults)
        try await desk.take(paypalFile)
        #expect(try await desk.sums() == sums(once()))
        return desk
    }

    /// The small ledger adds up as on paper. August: 20.00 + 45.10 + 12.40 + 1.11 = 78.61. September: 33.30 + 2.22 = 35.52.
    /// October: 18.90. Together 133.03.
    @Test func theSmallLedgerAddsUp() {
        #expect(Self.sums(Self.once()) == [
            "2025-08 income 150000", "2025-08 income Uncategorised 150000", "2025-08 spent 7861", "2025-08 spent Groceries 2000",
            "2025-08 spent Hobbies 4510", "2025-08 spent Uncategorised 1351",
            "2025-09 spent 3552", "2025-09 spent Groceries 3330", "2025-09 spent Uncategorised 222",
            "2025-10 spent 1890", "2025-10 spent Uncategorised 1890",
            "all income 150000", "all income Uncategorised 150000", "all spent 13303", "all spent Groceries 5330", "all spent Hobbies 4510",
            "all spent Uncategorised 3463",
        ])
    }

    // MARK: 1 · every way to sort, both orders

    nonisolated enum Way: CaseIterable, Sendable { case quickSort, oneByOne, alsoTheOthers, renamed, receipts, learnedRule }

    /// The person sorts these payments: A and C into Groceries, B into Hobbies. `rest`: a file that arrives when A is sorted.
    private static func sort(_ way: Way, a: String, in desk: Desk, rest: ImportFile?, find: (Desk) async throws -> (b: String, c: String)) async throws {
        let phone = desk.phone, store = desk.store
        await desk.reload()
        if way == .learnedRule {
            _ = try await store.switchCategory(ids: [a], to: groceries, learnImmediately: true)
            try await desk.take(#require(rest))
        } else if let rest { try await desk.take(rest) }
        let (b, c) = try await find(desk)
        await desk.reload()
        switch way {
        case .quickSort:
            let flow = QuickSortFlow(store: store)
            await flow.prepare()
            while let card = flow.card {
                if card.ids.contains(a) || card.ids.contains(c) { await card.sort(groceries) }
                else if card.ids.contains(b) { await card.sort(hobbies) }
                else { flow.skip() }
                try #require(card.saveError == nil, "\(card.saveError ?? "")")
            }
        case .oneByOne:
            for (id, category) in [(a, groceries), (b, hobbies), (c, groceries)] {
                await desk.reload()
                let editor = store.transactionDetailStore(for: try #require(store.dashboard?.transactions.first { $0.id == id }))
                await editor.load()
                editor.beginRecategorisation()
                editor.select(category)
                await editor.save()
                try #require(editor.saveError == nil, "\(editor.saveError ?? "")")
                await editor.answerFollowUp(.onlySelected)
            }
        case .alsoTheOthers:
            let change = try await store.switchCategory(ids: [a], to: groceries)
            let others = try #require(change.followUp, "it asks about the shop's other payment")
            #expect(others.ids == [c])
            _ = try await others.apply(.all)
            _ = try await store.switchCategory(ids: [b], to: hobbies)
        case .renamed:
            for id in [a, c] { _ = try await store.rename(ids: [id], to: "Mein Atelier", scope: .payments) }
            _ = try await store.rename(ids: [b], to: "Mein Papier", scope: .shops)
            _ = try await store.switchCategory(ids: [a, c], to: groceries, span: .allMonths)
            _ = try await store.switchCategory(ids: [b], to: hobbies)
        case .receipts:
            for (id, category) in [(a, "groceries"), (b, "hobbies"), (c, "groceries")] {
                let payment = try #require(try await phone.payment(id))
                let receipt = ReceiptDraft(date: String(payment.bookingDate.prefix(10)), shop: "Fiktivbeleg", total: -payment.amountValue, currency: "EUR",
                                           method: .card, category: category, categorySource: .single, rows: [], from: "text").receipt()
                try await phone.ledger.addReceipt(receipt)
                _ = try await phone.join(receipt: receipt, to: id)
                try #require(try await phone.ledger.receipt(joinedTo: id) != nil)
            }
        case .learnedRule:
            #expect(try await phone.payment(c)?.categorySource == .learned)
            _ = try await store.switchCategory(ids: [b], to: hobbies)
        }
    }

    /// Bank changes: August −20.00 − 12.40 + 1500.00 = 1467.60, September −45.10 − 33.30 = −78.40, October −18.90. PayPal's
    /// own rows: a purchase and its deposit are nothing together, so −1.11 and −2.22.
    private static let bankAccount = ["2025-08 bank 146760 balance 246760", "2025-09 bank -7840 balance 238920", "2025-10 bank -1890 balance 237030"]
    private static let bothAccounts = (bankAccount + ["2025-08 PayPal -111", "2025-09 PayPal -222"]).sorted()

    @Test(arguments: Way.allCases) func bankFirstSortedInEveryWay(_ way: Way) async throws {
        let desk = try await Desk.open()
        let isSplit = way == .learnedRule
        try await desk.take(isSplit ? Self.bank([Self.debitA, Self.kontor], balances: Self.printed, name: "first.csv") : Self.bankFile)
        try await Self.sort(way, a: try await desk.id(Self.debitA), in: desk, rest: isSplit ? Self.bankFile : nil) { desk in
            (try await desk.id(Self.debitB), try await desk.id(Self.debitC))
        }
        #expect(try await desk.sums() == Self.sums(Self.byBank()))
        #expect(try Self.accounts(try await desk.dashboard()) == Self.bankAccount)
        let before = try await desk.stored()
        desk.imports.close()

        let banner = try await desk.take(Self.paypalFile)
        #expect(try await desk.sums() == Self.sums(Self.once()))
        #expect(try Self.accounts(try await desk.dashboard()) == Self.bothAccounts)
        // What the person chose stays with the bank's payments. C's category came from a rule in two of the ways.
        let isC = { (line: String) in line.hasPrefix(Self.debitC.day) }, hasRule = before.contains { isC($0) && $0.contains("learned") }
        #expect(hasRule == [.alsoTheOthers, .learnedRule].contains(way))
        let after = try await desk.stored(paypal: false)
        #expect(after.filter { !hasRule || !isC($0) } == before.filter { !hasRule || !isC($0) })

        let notice = try #require(banner.paypalNotices.first)
        #expect(banner.paypalNotices.map(\.kind) == [.pairs])
        #expect(notice.ids == [try await desk.id(Self.debitA), try await desk.id(Self.debitB), try await desk.id(Self.debitC)])
        #expect(notice.message(language: .english)
                == "You paid for 3 purchases with PayPal. They are in your bank’s file too, so each counts once. Your categories stay.")

        try await desk.take(Self.paypalFile, Self.bankFile)
        #expect(try await desk.sums() == Self.sums(Self.once()), "the same files again change nothing")
        try await desk.leaveOut("paypal.csv", true)
        let byBank = Self.sums(Self.byBank()), isWhole = { (line: String) in line.split(separator: " ").count == 3 }
        #expect(try await desk.sums().filter(isWhole) == byBank.filter(isWhole), "switched off, every payment counts again")
        // A rule's category comes back with the next sort, the person's own ones are there at once.
        if hasRule { _ = try await desk.phone.sort() }
        #expect(try await desk.sums() == byBank)
        try await desk.leaveOut("paypal.csv", false)
        #expect(try await desk.sums() == Self.sums(Self.once()), "and on")
        for record in try await desk.phone.ledger.importRecords() where record.fileName == "paypal.csv" {
            try await desk.phone.deleteImport(record.id, plan: try await desk.phone.deletionPlan(record.id))
        }
        #expect(try await desk.sums() == Self.sums(Self.byBank()), "deleted")
    }

    @Test(arguments: Way.allCases) func paypalFirstSortedInEveryWay(_ way: Way) async throws {
        let desk = try await Desk.open()
        let isSplit = way == .learnedRule
        try await desk.take(isSplit ? Self.paypal([Self.first, Self.buyA, Self.buyA.paid()], name: "first.csv") : Self.paypalFile)
        try await Self.sort(way, a: try await desk.id(Self.buyA), in: desk, rest: isSplit ? Self.paypalFile : nil) { desk in
            (try await desk.id(Self.buyB), try await desk.id(Self.buyC))
        }
        let purchases = [E("2025-08", -2_000, Self.groceries), E("2025-08", -4_510, Self.hobbies), E("2025-09", -3_330, Self.groceries)] + Self.edges
        #expect(try await desk.sums() == Self.sums(purchases))
        let before = try await desk.stored()
        desk.imports.close()

        let banner = try await desk.take(Self.bankFile)
        #expect(try await desk.sums() == Self.sums(Self.once()), "the same as with the bank's file first")
        #expect(try Self.accounts(try await desk.dashboard()) == Self.bothAccounts)
        #expect(try await desk.stored(paypal: true) == before)
        #expect(banner.paypalNotices.map(\.kind) == [.pairs])
        #expect(banner.paypalNotices.first?.message(language: .english)
                == "You paid for 3 purchases with PayPal. They are in your bank’s file too, so each counts once.")
        #expect(banner.paypalNotices.first?.waits == false, "the person sorted none of the bank's payments")
    }

    // MARK: 2 · the category moves once

    @Test func thePurchaseTakesTheCategoryAndItsExtraOnesOnce() async throws {
        let storage = PhoneTest.storage(), defaults = PhoneTest.defaults()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        func start(_ version: String) async throws -> Desk {
            let ledger = try await Task.detached { try storage.open() }.value
            let phone = PhoneBackend(ledger: ledger, engine: try PhoneTest.engine(), defaults: defaults, engineVersion: { version })
            phone.today = { "2025-10-30" }
            try await phone.load()
            return Desk(phone)
        }
        let desk = try await start("one")
        for id in ["groceries", "hobbies", "household"] { try await desk.phone.choose(id) }
        _ = try await desk.phone.setHomeCurrency(.euro)
        try await desk.take(Self.bankFile)
        try await desk.sort(Self.debitA, Self.groceries, tags: [Self.household])
        try await desk.sort(Self.debitB, Self.hobbies, as: .manual)
        try await desk.take(Self.paypalFile)
        #expect(try await desk.stored(Self.buyA) == "groceries single household")
        #expect(try await desk.stored(Self.debitA) == "groceries single household", "the bank's payment keeps its own")
        #expect(try await desk.stored(Self.buyB) == "hobbies single")
        #expect(try await desk.stored(Self.debitB) == "hobbies manual")
        #expect(try await desk.stored(Self.buyC) == "- none", "nobody sorted the bank's payment for it")
        let first = [E("2025-08", -2_000, Self.groceries, Self.household), E("2025-08", -4_510, Self.hobbies), E("2025-09", -3_330, Self.unsorted)]
        #expect(try await desk.sums() == Self.sums(first + Self.others + Self.edges))

        // The person decides otherwise on both sides. Nothing that sorts again moves a category a second time.
        try await desk.sort(Self.buyA, Self.household)
        try await desk.sort(Self.debitB, Self.groceries)
        let decided = try await desk.stored()
        let end = Self.sums([E("2025-08", -2_000, Self.household), E("2025-08", -4_510, Self.hobbies), E("2025-09", -3_330, Self.unsorted)]
                            + Self.others + Self.edges)
        #expect(try await desk.sums() == end)
        try await desk.take(Self.paypalFile)
        try await desk.take(Self.bankFile)
        _ = try await desk.phone.sort()
        #expect(try await desk.stored() == decided)
        for version in ["one", "two"] {
            let next = try await start(version)
            #expect(try await next.stored() == decided, "a start with engine \(version)")
            #expect(try await next.sums() == end)
        }
    }

    @Test(arguments: [CategorySource.manual, .single, .left]) func neverOverAChoiceByHandAndNeverTheOtherWay(_ source: CategorySource) async throws {
        let desk = try await Desk.open()
        try await desk.take(Self.paypalFile)
        if source == .left {
            await desk.reload()
            _ = try await desk.store.leaveUnsorted(ids: [try await desk.id(Self.buyA)])
        } else { try await desk.sort(Self.buyA, Self.hobbies, as: source) }
        let chosen = try await desk.stored(Self.buyA)
        try await desk.take(Self.bankFile)
        #expect(try await !desk.stored(Self.debitA).contains("hobbies"), "the bank's payment gets nothing from the purchase")
        try await desk.sort(Self.debitA, Self.groceries)
        _ = try await desk.phone.sort()
        #expect(try await desk.stored(Self.buyA) == chosen)
        #expect(try await desk.stored(Self.debitA) == "groceries single")
        let shown = source == .left ? Self.unsorted : Self.hobbies
        #expect(try await desk.sums() == Self.sums(Self.once(shown, Self.unsorted, Self.unsorted)))
        try await desk.delete("paypal.csv")
        #expect(try await desk.sums() == Self.sums(Self.byBank(Self.groceries, Self.unsorted, Self.unsorted)))
    }

    /// A category that Aresium found by itself is no choice: the person's own one takes its place.
    @Test(arguments: [CategorySource.starter, .learned]) func overACategoryNobodyChose(_ source: CategorySource) async throws {
        let desk = try await Desk.open()
        try await desk.take(Self.bankFile, Self.paypalFile)
        try await desk.sort(Self.buyA, Self.hobbies, as: source)
        try await desk.sort(Self.debitA, Self.groceries)
        _ = try await desk.phone.sort()
        #expect(try await desk.stored(Self.buyA) == "groceries single")
    }

    /// A line that a rule sorted is no choice either: it hands over nothing.
    @Test(arguments: [CategorySource.starter, .learned]) func nothingFromACategoryNobodyChose(_ source: CategorySource) async throws {
        let desk = try await Desk.open()
        try await desk.take(Self.bankFile)
        try await desk.sort(Self.debitB, Self.hobbies, as: source)
        try await desk.take(Self.paypalFile)
        #expect(try await desk.stored(Self.buyB) == "- none")
        #expect(try await desk.sums() == Self.sums(Self.once(Self.unsorted, Self.unsorted, Self.unsorted)))
    }

    /// Two purchases of 20.00 euros a day apart, and two debits: either can be the other's.
    @Test func anEqualPairPassesOnOnlyWhatBothHave() async throws {
        let one = Self.buy("2025-08-11", -2_000), two = Self.buy("2025-08-12", -2_000, "Fern Kerzen")
        let lineOne = Self.debit("2025-08-13", -2_000), lineTwo = Self.debit("2025-08-14", -2_000, "Fern Kerzen")
        nonisolated struct Case { let one: [String], two: [String], given: String, sums: [E] }
        let cases = [
            Case(one: [Self.groceries], two: [Self.hobbies], given: "- none", sums: [E("2025-08", -4_000, Self.unsorted)]),
            Case(one: [Self.groceries], two: [], given: "- none", sums: [E("2025-08", -4_000, Self.unsorted)]),
            Case(one: [Self.groceries, Self.hobbies, Self.household], two: [Self.groceries, Self.household], given: "groceries single household",
                 sums: [E("2025-08", -4_000, Self.groceries, Self.household)]),
        ]
        for pair in cases {
            let desk = try await Desk.open()
            try await desk.take(Self.bank([lineOne, lineTwo]))
            for (line, choice) in [(lineOne, pair.one), (lineTwo, pair.two)] {
                if let category = choice.first { try await desk.sort(line, category, tags: Array(choice.dropFirst())) }
            }
            let banner = try await desk.take(Self.paypal([one, one.paid(), two, two.paid()]))
            #expect(try await [desk.stored(one), desk.stored(two)] == [pair.given, pair.given], "\(pair)")
            #expect(try await desk.sums() == Self.sums(pair.sums), "\(pair)")
            #expect(banner.paypalNotices.map(\.kind) == [.pairs])
            // One category goes on, or nothing does: then the sentence doesn't promise that it stays.
            #expect(banner.paypalNotices.first?.message(language: .english).contains("Your categories stay.") == (pair.given != "- none"), "\(pair)")
        }
    }

    /// Cash is no purchase: the payment stays out of the pair and counts, and the result names it.
    @Test func nothingMovesForCash() async throws {
        let desk = try await Desk.open(chosen: ["groceries", "hobbies", "household", "cash"])
        try await desk.take(Self.bankFile)
        try await desk.sort(Self.debitA, "Cash")
        let banner = try await desk.take(Self.paypalFile)
        #expect(try await desk.stored(Self.buyA) == "- none")
        // 133.03 with every purchase once, and the 20.00 of the cash.
        #expect(try await desk.sums().contains("all spent 15303"))
        #expect(try await desk.sums().contains("2025-08 spent 9861"))
        #expect(banner.paypalNotices.map(\.kind) == [.pairs, .mayCountTwice])
        #expect(banner.paypalNotices.last?.ids == [try await desk.id(Self.debitA)])
    }

    @Test(arguments: [transfers, "Savings & investing"]) func nothingMovesFromACategoryOutsideTheTotals(_ category: String) async throws {
        let desk = try await Desk.open()
        try await desk.take(Self.bankFile)
        try await desk.sort(Self.debitA, category)
        try await desk.take(Self.paypalFile)
        #expect(try await desk.stored(Self.buyA) == "- none")
        #expect(try await desk.sums() == Self.sums(Self.once(Self.unsorted, Self.unsorted, Self.unsorted)))
    }

    /// 50.00 euros that PayPal collected as 30.00 and 20.00: one purchase, two debits.
    @Test func aPurchaseCollectedInTwoParts() async throws {
        let purchase = Self.buy("2025-08-11", -5_000), big = Self.debit("2025-08-13", -3_000), small = Self.debit("2025-08-15", -2_000)
        for (second, given) in [(Self.groceries, "groceries single"), (Self.hobbies, "- none")] {
            let desk = try await Desk.open()
            try await desk.take(Self.bank([big, small]))
            try await desk.sort(big, Self.groceries)
            try await desk.sort(small, second)
            #expect(try await desk.sums() == Self.sums([E("2025-08", -3_000, Self.groceries), E("2025-08", -2_000, second)]))
            let banner = try await desk.take(Self.paypal([purchase, purchase.paid(3_000), purchase.paid(2_000, on: "2025-08-13")]))
            let category = given == "- none" ? Self.unsorted : Self.groceries
            #expect(try await desk.stored(purchase) == given)
            #expect(try await desk.sums() == Self.sums([E("2025-08", -5_000, category)]))
            let notice = try #require(banner.paypalNotices.first)
            #expect(notice.message(language: .english).hasPrefix("You paid for 1 purchase with PayPal."))
            #expect(notice.rows(in: try await desk.dashboard()).count == 2, "the list has both debits")

            try await desk.countToo(big)
            #expect(try await desk.sums() == Self.sums([E("2025-08", -5_000, category), E("2025-08", -3_000, Self.groceries)]))
        }
    }

    /// PayPal took 30.00 twice for 50.00 euros: nobody can tell which one was in vain, so all of it counts and is named.
    @Test func moreCollectedThanItCostCountsAsSorted() async throws {
        let purchase = Self.buy("2025-08-11", -5_000), one = Self.debit("2025-08-13", -5_000), two = Self.debit("2025-08-15", -5_000)
        let desk = try await Desk.open()
        try await desk.take(Self.bank([one, two]))
        for line in [one, two] { try await desk.sort(line, Self.groceries) }
        let banner = try await desk.take(Self.paypal([purchase, purchase.paid(), purchase.paid(on: "2025-08-13")]))
        #expect(try await desk.sums() == Self.sums([E("2025-08", -5_000, Self.groceries), E("2025-08", -5_000, Self.groceries), E("2025-08", -5_000, Self.unsorted)]))
        #expect(!banner.paypalNotices.contains { $0.kind == .pairs })
        #expect(banner.paypalNotices.contains { $0.kind == .mayCountTwice })
    }

    // MARK: which debit is the purchase's

    /// PayPal took the money on the 11th. The bank books it on that day or up to ten days later; another day is another payment.
    @Test(arguments: [("2025-08-10", false), ("2025-08-11", true), ("2025-08-21", true), ("2025-08-22", false)])
    func theBankBooksItWithinTenDays(day: String, isPair: Bool) async throws {
        let desk = try await Desk.open(), line = Self.debit(day, -2_000)
        try await desk.take(Self.bank([line]))
        try await desk.sort(line, Self.groceries)
        let banner = try await desk.take(Self.paypal([Self.first, Self.buyA, Self.buyA.paid(), Self.last]))
        let counted = [E("2025-08", -2_000, Self.groceries)] + (isPair ? [] : [E("2025-08", -2_000, Self.unsorted)])
        #expect(try await desk.sums() == Self.sums(counted + Self.edges))
        #expect(banner.paypalNotices.map(\.kind) == [isPair ? .pairs : .mayCountTwice])
    }

    /// Someone else pays from this account too, 20.00 euros again: one purchase in PayPal's file and two payments, so 40.00.
    @Test(arguments: [true, false]) func anotherPersonsEqualPaymentCounts(isOwnSorted: Bool) async throws {
        let own = Self.debit("2025-08-13", -2_000), other = Self.debit("2025-08-15", -2_000, "Fern Kerzen")
        let desk = try await Desk.open()
        try await desk.take(Self.bank([own, other]))
        if isOwnSorted { try await desk.sort(own, Self.groceries) }
        try await desk.sort(other, Self.hobbies)
        try await desk.take(Self.paypal([Self.first, Self.buyA, Self.buyA.paid(), Self.last]))
        #expect(try await desk.sums() == Self.sums([E("2025-08", -2_000, Self.unsorted), E("2025-08", -2_000, Self.hobbies)] + Self.edges))
    }

    /// PayPal charged a card for the purchase, so a direct debit of the same amount is for something else.
    @Test func aCardPaidForThePurchase() async throws {
        let desk = try await Desk.open(), card = P(day: Self.buyA.day, cents: 2_000, shop: "", type: "Allgemeine Gutschrift auf Kreditkarte", of: Self.buyA.id)
        try await desk.take(Self.bank([Self.debitA]))
        try await desk.sort(Self.debitA, Self.groceries)
        try await desk.take(Self.paypal([Self.first, Self.buyA, card, Self.last]))
        #expect(try await desk.sums() == Self.sums([E("2025-08", -2_000, Self.groceries), E("2025-08", -2_000, Self.unsorted)] + Self.edges))
    }

    /// PayPal's row of the money names no purchase: it is for an equal one of its day. And a pending one is as good as a completed one.
    @Test(arguments: [(nil, "Abgeschlossen", true), ("2025-08-12", "Abgeschlossen", false), (nil, "Ausstehend", true)] as [(String?, String, Bool)])
    func aRowOfTheMoneyThatNamesNoPurchase(day: String?, status: String, isPair: Bool) async throws {
        var deposit = Self.buyA.paid(on: day)
        deposit.status = status
        if status == "Abgeschlossen" { deposit.of = nil }
        let desk = try await Desk.open()
        try await desk.take(Self.bank([Self.debitA]))
        try await desk.sort(Self.debitA, Self.groceries)
        try await desk.take(Self.paypal([Self.first, Self.buyA, deposit, Self.last]))
        let counted = [E("2025-08", -2_000, Self.groceries)] + (isPair ? [] : [E("2025-08", -2_000, Self.unsorted)])
        #expect(try await desk.sums() == Self.sums(counted + Self.edges))
    }

    /// B's purchase, of August, no longer counts: its debit does, in September.
    @Test func aPurchaseMovedOutOfTheTotals() async throws {
        let desk = try await Self.fullDesk()
        try await desk.sort(Self.buyB, Self.transfers)
        #expect(try await desk.sums() == Self.sums(Self.byBank() + Self.edges))
        try await desk.sort(Self.buyB, Self.household)
        #expect(try await desk.sums() == Self.sums(Self.once(Self.groceries, Self.household)))
    }

    /// A friend paid 7.00 of A back. That hangs on the bank's payment, so it goes on counting, with 13.00, and is named.
    @Test func aPaymentThatWasPartlyPaidBack() async throws {
        let friend = B("2025-08-20", 700, "Mira Halbmond", "Anteil", "EUR"), desk = try await Desk.open()
        try await desk.take(Self.bank([Self.debitA, friend]))
        try await desk.sort(Self.debitA, Self.groceries)
        _ = try await desk.phone.setPayback(from: try await desk.id(friend), to: try await desk.id(Self.debitA), amount: 7)
        #expect(try await desk.sums() == Self.sums([E("2025-08", -1_300, Self.groceries)]))
        let banner = try await desk.take(Self.paypal([Self.first, Self.buyA, Self.buyA.paid(), Self.last]))
        #expect(try await desk.sums() == Self.sums([E("2025-08", -1_300, Self.groceries), E("2025-08", -2_000, Self.unsorted)] + Self.edges))
        #expect(banner.paypalNotices.map(\.kind) == [.mayCountTwice])
    }

    // MARK: 3 · "Count this one too"

    /// A counts beside its purchase: 20.00 euros more in August.
    private static func withA(_ category: String = groceries) -> [E] { once() + [E("2025-08", -2_000, category)] }

    nonisolated enum Later: CaseIterable, Sendable { case sort, ownCategory, shopsOthers, rename, sameFiles, anotherFile, backup, start, newEngine, untick }

    @Test(arguments: Later.allCases) func itCountsThroughEverythingThatComesLater(_ later: Later) async throws {
        var desk = try await Self.fullDesk()
        let rules = try await desk.phone.ledger.learned()
        let result = try await desk.countToo(Self.debitA)
        #expect(result.action == .countToo && result.changed.bankPayments == 1)
        #expect(try await desk.stored(Self.debitA) == "groceries apart")
        #expect(try await desk.sums() == Self.sums(Self.withA()))
        let a = try await desk.id(Self.debitA), store = desk.store
        var expected = Self.withA(), stored = "groceries apart"
        switch later {
        case .sort: _ = try await desk.phone.sort()
        case .ownCategory:
            let change = try await store.switchCategory(ids: [a], to: Self.household)
            #expect(change.followUp == nil, "it asks about no other payment")
            (expected, stored) = (Self.withA(Self.household), "household apart")
        case .shopsOthers:
            // Two more bank payments at the shop: one gets a category, and the answer is "All".
            let more = [Self.debit("2025-10-22", -700), Self.debit("2025-10-23", -800)]
            try await desk.take(Self.bank(more, name: "october.csv"))
            await desk.reload()
            let followUp = try #require(try await store.switchCategory(ids: [try await desk.id(more[0])], to: Self.household).followUp)
            #expect(followUp.ids == [try await desk.id(more[1])], "the one that counts too is a choice by hand")
            _ = try await followUp.apply(.all)
            expected += [E("2025-10", -700, Self.household), E("2025-10", -800, Self.household)]
        case .rename:
            _ = try await store.rename(ids: [a], to: "Mein Atelier", scope: .payments)
            #expect(try await desk.phone.payment(a)?.ownName == "Mein Atelier")
        case .sameFiles: try await desk.take(Self.paypalFile, Self.bankFile)
        case .anotherFile:
            try await desk.take(Self.bank([B("2025-10-22", -700, "Nimbo Eis", "Einkauf", "EUR")], name: "october.csv"))
            expected += [E("2025-10", -700, Self.unsorted)]
        case .backup: desk = try await desk.restored()
        case .start: desk = try await desk.restarted()
        case .newEngine: desk = try await desk.restarted(version: "a-new-engine")
        case .untick:
            _ = try await desk.phone.unchoose("groceries", moveTo: "household")
            (expected, stored) = (Self.once(Self.household, Self.hobbies, Self.household) + [E("2025-08", -2_000, Self.household)], "household apart")
        }
        #expect(try await desk.stored(Self.debitA) == stored)
        #expect(try await desk.sums() == Self.sums(expected))
        if later != .shopsOthers { #expect(try await desk.phone.ledger.learned() == rules, "it teaches nothing about the shop") }

        // And back.
        await desk.reload()
        _ = try #require(try await desk.store.countOnce(try await desk.id(Self.debitA)))
        #expect(try await desk.stored(Self.debitA) == stored.replacingOccurrences(of: "apart", with: "single"))
        let last = expected.lastIndex { $0.cents == -2_000 }.map { index in expected.enumerated().filter { $0.offset != index }.map(\.element) }
        #expect(try await desk.sums() == Self.sums(try #require(last)))
    }

    nonisolated enum End: CaseIterable, Sendable { case ownTransfers, savings, takenAway, countOnce }

    @Test(arguments: End.allCases) func theseEndIt(_ end: End) async throws {
        let desk = try await Self.fullDesk()
        try await desk.countToo(Self.debitA)
        let a = try await desk.id(Self.debitA)
        var expected = Self.once()
        await desk.reload()
        switch end {
        case .ownTransfers: _ = try await desk.store.switchCategory(ids: [a], to: Self.transfers)
        case .savings: _ = try await desk.store.switchCategory(ids: [a], to: "Savings & investing")
        case .takenAway:
            _ = try await desk.phone.unchoose("groceries", moveTo: nil)
            expected = Self.once(Self.unsorted, Self.hobbies, Self.unsorted)
        case .countOnce: _ = try await desk.store.countOnce(a)
        }
        #expect(try await desk.phone.payment(a)?.categorySource != .apart)
        #expect(try await desk.sums() == Self.sums(expected))
        _ = try await desk.phone.sort()
        try await desk.take(Self.paypalFile)
        #expect(try await desk.phone.payment(a)?.categorySource != .apart, "and it doesn't come back")
        #expect(try await desk.sums() == Self.sums(expected))
    }

    @Test func undoGivesExactlyTheStateBefore() async throws {
        let desk = try await Self.fullDesk(), a = try await desk.id(Self.debitA)
        let once = try await desk.everything()
        let counted = try await desk.countToo(Self.debitA), apart = try await desk.everything()
        #expect(apart != once)
        #expect(try await counted.undo.perform() == .undone)
        #expect(try await desk.everything() == once)
        #expect(try await desk.sums() == Self.sums(Self.once()))

        try await desk.countToo(Self.debitA)
        #expect(try await desk.everything() == apart)
        let back = try #require(try await desk.store.countOnce(a))
        #expect(try await desk.sums() == Self.sums(Self.once()))
        #expect(try await back.undo.perform() == .undone)
        #expect(try await desk.everything() == apart)
        #expect(try await desk.sums() == Self.sums(Self.withA()))

        // Too late: something else changed since.
        let late = try #require(try await desk.store.countOnce(a))
        try await desk.sort(Self.kontor, Self.household)
        let changed = try await desk.everything()
        #expect(try await late.undo.perform() == .unavailable)
        #expect(try await desk.everything() == changed)
    }

    /// PayPal's own rows, a receipt, a cash entry and a payment that isn't there.
    @Test func itIsRefusedForEverythingButABankPayment() async throws {
        let desk = try await Self.fullDesk(), phone = desk.phone
        let receipt = ReceiptDraft(date: "2025-10-03", shop: "Fiktiv Eis", total: 3, currency: "EUR", method: .card, category: "groceries",
                                   categorySource: .single, rows: [], from: "text").receipt()
        try await phone.ledger.addReceipt(receipt)
        let cash = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 4, date: "2025-10-04", what: "Quarz Eis", category: "groceries", currency: "EUR"))
        let before = try await desk.everything(), sums = try await desk.sums()
        for id in [try await desk.id(Self.buyA), try await desk.id(Self.buyA.paid()), try await desk.id(Self.first), receipt.id, cash.id, "nothing"] {
            for category in [nil, Self.groceries] {
                let result = try? await desk.store.countToo(id, in: category)
                #expect(result == nil, "\(id)")
                #expect(try await desk.everything() == before)
            }
        }
        #expect(try await desk.sums() == sums)
    }

    /// The screen was opened before something else changed.
    @Test func aStaleScreenChangesNothing() async throws {
        let desk = try await Self.fullDesk(), a = try await desk.id(Self.debitA)
        for counts in [true, false] {
            let dashboard = try await desk.dashboard()
            let shown = try #require(dashboard.ledgerRevision)
            let page = desk.store.transactionDetailStore(for: try #require(dashboard.transactions.first { $0.id == a }))
            await page.load()
            try await desk.phone.ledger.setCategory(try await desk.id(Self.kontor), category: counts ? "household" : "hobbies", source: .single)
            let before = try await desk.everything()
            let result = counts ? try? await desk.store.countToo(a, expectedRevision: shown) : try? await desk.store.countOnce(a, expectedRevision: shown)
            #expect(result == nil)
            #expect(try await desk.everything() == before)
            if counts { await page.countToo() } else { await page.countOnce() }
            #expect(try await desk.everything() == before)
            #expect(page.paybacks.undo?.message == "The payments changed meanwhile. Try again.", "it says so")
            // The page has the new state now, so a second tap is no longer a stale one.
            if counts { await page.countToo() } else { await page.countOnce() }
            #expect(try await desk.stored(Self.debitA) == (counts ? "groceries apart" : "groceries single"))
        }
        #expect(try await desk.sums().contains("2025-08 spent Groceries 2000"))
    }

    /// C has no category: the page asks for one before anything counts.
    @Test func withoutACategoryThePageAsksFirst() async throws {
        let desk = try await Desk.open()
        try await desk.take(Self.bankFile, Self.paypalFile)
        let once = Self.once(Self.unsorted, Self.unsorted, Self.unsorted)
        #expect(try await desk.sums() == Self.sums(once))
        let dashboard = try await desk.dashboard(), c = try await desk.id(Self.debitC)
        let page = desk.store.transactionDetailStore(for: try #require(dashboard.transactions.first { $0.id == c }))
        await page.load()
        let before = try await desk.everything()
        await page.countToo()
        #expect(page.showsRecategorisation && page.countsToo && page.saveError == nil)
        #expect(try await desk.everything() == before, "nothing counts yet")
        page.select(Self.hobbies)
        await page.save()
        #expect(page.saveError == nil)
        #expect(try await desk.stored(Self.debitC) == "hobbies apart")
        #expect(try await desk.sums() == Self.sums(once + [E("2025-09", -3_330, Self.hobbies)]))
        #expect(try await desk.phone.ledger.learned().isEmpty)
    }

    @Test func aPaymentWithAReceiptNoLongerFollowsIt() async throws {
        let desk = try await Desk.open(), phone = desk.phone
        try await desk.take(Self.bankFile)
        let a = try await desk.id(Self.debitA)
        let receipt = ReceiptDraft(date: "2025-08-13", shop: "Fiktivbeleg", total: 20, currency: "EUR", method: .card, category: "groceries",
                                   categorySource: .single, rows: [], from: "text").receipt()
        try await phone.ledger.addReceipt(receipt)
        _ = try await phone.join(receipt: receipt, to: a)
        try await desk.take(Self.paypalFile)
        #expect(try await desk.stored(Self.buyA) == "groceries single")
        let once = Self.once(Self.groceries, Self.unsorted, Self.unsorted)
        #expect(try await desk.sums() == Self.sums(once))
        try await desk.countToo(Self.debitA)
        #expect(try await desk.sums() == Self.sums(once + [E("2025-08", -2_000, Self.groceries)]))
        try await phone.setReceiptCategory(receipt.id, to: "hobbies")
        #expect(try await desk.stored(Self.debitA) == "groceries apart")
        #expect(try await desk.stored(Self.buyA) == "groceries single")
        #expect(try await desk.sums() == Self.sums(once + [E("2025-08", -2_000, Self.groceries)]))
        let again = try await desk.restored()
        #expect(try await again.sums() == Self.sums(once + [E("2025-08", -2_000, Self.groceries)]))
    }

    // MARK: 4 · PayPal's import comes and goes

    @Test func theBanksPaymentCountsWheneverThePurchaseDoesNot() async throws {
        let desk = try await Self.fullDesk()
        try await desk.delete("paypal.csv")
        #expect(try await desk.sums() == Self.sums(Self.byBank()))
        try await desk.take(Self.paypalFile)
        #expect(try await desk.sums() == Self.sums(Self.once()), "the purchases are new and take the categories over again")

        try await desk.leaveOut("paypal.csv", true)
        #expect(try await desk.sums() == Self.sums(Self.byBank()))
        try await desk.sort(Self.debitA, Self.household)
        #expect(try await desk.sums() == Self.sums(Self.byBank(Self.household)))
        try await desk.leaveOut("paypal.csv", false)
        #expect(try await desk.sums() == Self.sums(Self.once()), "the purchase had its category already")

        try await desk.delete("paypal.csv")
        #expect(try await desk.sums() == Self.sums(Self.byBank(Self.household)))
        try await desk.take(Self.paypalFile)
        #expect(try await desk.sums() == Self.sums(Self.once(Self.household)), "a new purchase takes the newer one")

        // Without the bank's file: the purchases, as they are sorted now.
        try await desk.delete("bank.csv")
        #expect(try await desk.sums() == Self.sums([E("2025-08", -2_000, Self.household), E("2025-08", -4_510, Self.hobbies),
                                                   E("2025-09", -3_330, Self.groceries)] + Self.edges))
        try await desk.take(Self.bankFile)
        #expect(try await desk.sums() == Self.sums(Self.once(Self.household)))
    }

    /// Sorted while PayPal's import is switched off: the purchase gets the category as soon as it is on again.
    @Test func sortedWhilePaypalWasSwitchedOff() async throws {
        let desk = try await Desk.open()
        try await desk.take(Self.paypalFile, Self.bankFile)
        #expect(try await desk.sums() == Self.sums(Self.once(Self.unsorted, Self.unsorted, Self.unsorted)))
        try await desk.leaveOut("paypal.csv", true)
        #expect(try await desk.sums() == Self.sums(Self.byBank(Self.unsorted, Self.unsorted, Self.unsorted)))
        try await desk.sort(Self.debitA, Self.groceries)
        try await desk.sort(Self.debitB, Self.hobbies)
        try await desk.sort(Self.debitC, Self.groceries)
        try await desk.leaveOut("paypal.csv", false)
        #expect(try await desk.sums() == Self.sums(Self.once()))
    }

    /// The one that counts too counts once while PayPal's import is gone, and twice again when it is back.
    @Test func aPaymentThatCountsTooWhilePaypalIsGone() async throws {
        let desk = try await Self.fullDesk()
        try await desk.countToo(Self.debitA)
        #expect(try await desk.sums() == Self.sums(Self.withA()))
        try await desk.leaveOut("paypal.csv", true)
        #expect(try await desk.sums() == Self.sums(Self.byBank()))
        try await desk.leaveOut("paypal.csv", false)
        #expect(try await desk.sums() == Self.sums(Self.withA()))
        try await desk.delete("paypal.csv")
        #expect(try await desk.sums() == Self.sums(Self.byBank()))
        #expect(try await desk.stored(Self.debitA) == "groceries apart")
        try await desk.take(Self.paypalFile)
        // The new purchase takes nothing from a payment that is another one's.
        #expect(try await desk.sums() == Self.sums(Self.once(Self.unsorted) + [E("2025-08", -2_000, Self.groceries)]))
    }

    /// The picker's numbers and the question before a category is unticked have a purchase and its debit as one payment.
    @Test func theCategoriesNumbersHaveAPairOnce() async throws {
        let desk = try await Self.fullDesk(), phone = desk.phone
        #expect(try await phone.categoryCounts()["groceries"] == 2)
        #expect(try await phone.paymentCount(in: "groceries") == 2)
        #expect(try await phone.paymentCount(in: "hobbies") == 1)
        // What goes with PayPal's import: nothing, as long as the bank's payment has the same category.
        func lost() async throws -> Int {
            let paypal = try #require(try await phone.ledger.importRecords().first { $0.fileName == "paypal.csv" })
            return try await phone.deletionPlan(paypal.id).categories
        }
        #expect(try await lost() == 0)
        try await desk.sort(Self.buyB, Self.groceries)
        #expect(try await lost() == 1)
        try await desk.sort(Self.first, Self.household)
        #expect(try await lost() == 2)
        #expect(try await phone.paymentCount(in: "hobbies") == 1, "only the debit has it: unticking takes it off that one")
        try await desk.countToo(Self.debitB)
        #expect(try await phone.paymentCount(in: "hobbies") == 1)
        #expect(try await phone.categoryCounts()["groceries"] == 3)
    }

    // MARK: 5 · backups

    @Test func aBackupThereAndBack() async throws {
        let desk = try await Self.fullDesk()
        try await desk.countToo(Self.debitA)
        _ = try await desk.phone.saveReceipt(ReceiptDraft(date: "2025-10-20", shop: "Fern Kerzen", total: 18.9, currency: "EUR", method: .card,
                                                          category: "household", categorySource: .single, rows: [], from: "text"))
        let sums = try await desk.sums(), stored = try await desk.stored(), export = try await desk.phone.export()
        #expect(export.schema == 16)
        let data = try export.encoded()
        #expect(try LedgerExport.decode(data).payments == export.payments, "this app reads its own export")
        let again = try await desk.restored(data)
        #expect(try await again.stored() == stored)
        #expect(try await again.sums() == sums)
        let everything = try await desk.everything().encoded()
        #expect(try await again.everything().encoded() == everything)
        let third = try await again.restored()
        #expect(try await third.sums() == sums)
        #expect(try await third.everything().encoded() == everything)
    }

    /// A backup from an app that counted both: the debits sorted by hand, the purchases not. Restored, everything counts once.
    @Test(arguments: [13, 14, 15]) func aBackupFromBefore(schema: Int) async throws {
        let desk = try await Self.fullDesk()
        for row in [Self.buyA, Self.buyB, Self.buyC] {
            try await desk.phone.ledger.setCategory(try await desk.id(row), category: nil, source: .none)
        }
        var old = try await desk.phone.export()
        if schema == 13 { old = old.beforeFileAccounts(schema: 13) } else { old.schema = schema }
        let read = try LedgerExport.decode(try old.encoded())
        #expect(read.schema == schema && read.payments.count == old.payments.count)
        let again = try await desk.restored(try old.encoded())
        #expect(try await again.sums() == Self.sums(Self.once()))
        #expect(try await again.stored(Self.debitA) == "groceries single")
        #expect(try await again.phone.export().schema == 16)
    }

    /// An older number with the new choice in it isn't from any app, and only a bank payment can have it.
    @Test func aBackupThatCantBeIsRefusedWhole() async throws {
        let desk = try await Self.fullDesk()
        try await desk.countToo(Self.debitA)
        var older = try await desk.phone.export(), wrong = older
        older.schema = 15
        let bought = try #require(wrong.payments.firstIndex { $0.source == "paypal" && $0.category == "groceries" })
        wrong.payments[bought].categorySource = .apart
        let before = try await desk.everything()
        for backup in [older, wrong] {
            let data = try backup.encoded()
            await #expect(throws: (any Error).self) { try await desk.phone.restore(data) }
            #expect(try await desk.everything() == before, "the store is as it was")
        }
        #expect(try await desk.sums() == Self.sums(Self.withA()))
    }

    // MARK: 6 · what is said

    /// How many purchases, how many of their debits sorted, and both sentences.
    @Test(arguments: [(1, 0), (1, 1), (3, 0), (3, 2)]) func theSentenceAfterAnImport(count: Int, sorted: Int) async throws {
        let shops = ["Quarz Atelier", "Tavrix Papier", "Fern Kerzen"]
        let purchases = (0..<count).map { Self.buy("2025-08-1\($0)", -1_100 * ($0 + 1), shops[$0]) }
        let lines = (0..<count).map { Self.debit("2025-08-2\($0)", -1_100 * ($0 + 1), shops[$0]) }
        let desk = try await Desk.open()
        try await desk.take(Self.bank(lines))
        for line in lines.prefix(sorted) { try await desk.sort(line, Self.groceries) }
        let banner = try await desk.take(Self.paypal(purchases.flatMap { [$0, $0.paid()] }))
        let notice = try #require(banner.paypalNotices.first)
        #expect(banner.paypalNotices.map(\.kind) == [.pairs])
        let english = count == 1 ? "You paid for 1 purchase with PayPal. It is in your bank’s file too, so it counts once."
            : "You paid for 3 purchases with PayPal. They are in your bank’s file too, so each counts once."
        let german = count == 1 ? "1 Einkauf hast du mit PayPal bezahlt. Er steht auch in der Datei deiner Bank, deshalb zählt er nur einmal."
            : "3 Einkäufe hast du mit PayPal bezahlt. Sie stehen auch in der Datei deiner Bank, deshalb zählt jeder nur einmal."
        #expect(notice.message(language: .english) == english + (sorted > 0 ? " Your categories stay." : ""))
        #expect(notice.message(language: .german) == german + (sorted > 0 ? " Deine Kategorien bleiben." : ""))
        #expect(notice.waits == (sorted > 0))
        let dashboard = try await desk.dashboard()
        #expect(notice.rows(in: dashboard).count == count, "the list has as many")
        #expect(desk.imports.visiblePaypalNotices(banner).map(\.ids) == [notice.ids])
        #expect(notice.guidance(language: .english) == "The purchase at PayPal counts, not the payment from your bank. Does one belong to a different purchase, for example because someone else pays from this account too? Then let it count.")
        #expect(notice.guidance(language: .german) == "Es zählt der Einkauf bei PayPal, nicht die Abbuchung bei deiner Bank. Gehört eine Abbuchung zu einem anderen Einkauf, etwa weil noch jemand über dieses Konto bezahlt? Dann lass sie mitzählen.")

        // Closed: the next file with another purchase names only that one.
        desk.imports.close()
        let more = Self.buy("2025-09-10", -900, "Quarz Laterne"), line = Self.debit("2025-09-12", -900, "Quarz Laterne")
        #expect(try await desk.take(Self.bank([line], name: "september.csv")).paypalNotices.isEmpty)
        let next = try await desk.take(Self.paypal([more, more.paid()], name: "september-paypal.csv"))
        #expect(next.paypalNotices.map(\.ids) == [[try await desk.id(line)]])
        #expect(next.paypalNotices.first?.message(language: .german) == "1 Einkauf hast du mit PayPal bezahlt. Er steht auch in der Datei deiner Bank, deshalb zählt er nur einmal.")
    }

    /// No record of the money: both count, and the result names them.
    @Test(arguments: [1, 2]) func theSentenceForPaymentsThatMayCountTwice(count: Int) async throws {
        let purchases = Array([Self.buyA, Self.buyC].prefix(count)), lines = Array([Self.debitA, Self.debitC].prefix(count))
        let desk = try await Desk.open()
        try await desk.take(Self.bank(lines))
        for line in lines { try await desk.sort(line, Self.groceries) }
        let banner = try await desk.take(Self.paypal([Self.first] + purchases + [Self.last]))
        let notice = try #require(banner.paypalNotices.first)
        #expect(banner.paypalNotices.map(\.kind) == [.mayCountTwice])
        #expect(notice.message(language: .english) == (count == 1 ? "1 payment may count twice: from your bank’s file and from PayPal’s."
                                                       : "2 payments may count twice: from your bank’s file and from PayPal’s."))
        #expect(notice.message(language: .german) == (count == 1 ? "1 Buchung zählt vielleicht doppelt: aus der Datei deiner Bank und aus der von PayPal."
                                                      : "2 Buchungen zählen vielleicht doppelt: aus der Datei deiner Bank und aus der von PayPal."))
        #expect(notice.rows(in: try await desk.dashboard()).count == count)
        let twice = purchases.map { E(String($0.day.prefix(7)), $0.cents, Self.unsorted) } + lines.map { E(String($0.day.prefix(7)), $0.cents, Self.groceries) }
        #expect(try await desk.sums() == Self.sums(twice + Self.edges))
    }

    /// 25.00 from PayPal to the bank: a move on both sides. Sorted as income, it counts as the person said and is named.
    @Test(arguments: [false, true]) func moneyMovedFromPaypalToTheBank(isIncome: Bool) async throws {
        let payout = P(day: "2025-08-20", cents: -2_500, shop: "", type: "Von Nutzer eingeleitete Abbuchung")
        let credit = B("2025-08-22", 2_500, "PayPal Europe S.a.r.l. et Cie S.C.A", "PayPal Auszahlung", "EUR")
        let desk = try await Desk.open(chosen: ["groceries", "hobbies", "salary"])
        try await desk.take(Self.bank([Self.debitA, credit]))
        if isIncome {
            await desk.reload()
            _ = try await desk.store.switchCategory(ids: [try await desk.id(credit)], to: "Salary & side jobs")
            #expect(try await desk.sums().contains("all income Salary & side jobs 2500"))
        }
        let banner = try await desk.take(Self.paypal([Self.first, Self.buyA, Self.buyA.paid(), payout, Self.last]))
        let counted = [E("2025-08", -2_000, Self.unsorted)] + Self.edges + (isIncome ? [E("2025-08", 2_500, "Salary & side jobs")] : [])
        #expect(try await desk.sums() == Self.sums(counted))
        #expect(banner.paypalNotices.map(\.kind) == (isIncome ? [.pairs, .mayCountTwice] : [.pairs]))
        #expect(banner.paypalNotices.first?.message(language: .english).hasPrefix("You paid for 1 purchase with PayPal.") == true, "the move is no purchase")
        #expect(banner.paypalNotices.first?.ids == [try await desk.id(Self.debitA)])
        if isIncome { #expect(banner.paypalNotices.last?.ids == [try await desk.id(credit)]) }
    }

    /// The store as an app that counted both left it: A and B by hand, C by nobody, and a fourth by hand in Own transfers. Its
    /// next start is the new app's.
    private static func updated(sorted: Int = 2, _ defaults: UserDefaults) async throws -> Desk {
        let fourth = buy("2025-08-15", -770, "Quarz Laterne"), line = debit("2025-08-17", -770, "Quarz Laterne")
        let desk = try await Desk.open()
        try await desk.take(bankFile, bank([line], name: "fourth.csv"), paypal([first, buyA, buyA.paid(), buyB, buyB.paid(), buyC, buyC.paid(), fourth, fourth.paid(), last]))
        try await desk.sort(debitA, groceries)
        if sorted > 1 { try await desk.sort(debitB, hobbies, as: .manual) }
        try await desk.sort(line, transfers)
        for row in [buyA, buyB, buyC, fourth] { try await desk.phone.ledger.setCategory(try await desk.id(row), category: nil, source: .none) }
        defaults.set("an-older-engine", forKey: PhoneBackend.learnedVersionKey)
        return try await desk.restarted(version: "this-engine", defaults: defaults)
    }

    @Test func theMonthScreenSaysItUntilItIsOpened() async throws {
        let defaults = PhoneTest.defaults(), desk = try await Self.updated(defaults)
        #expect(try await desk.sums() == Self.sums([E("2025-08", -2_000, Self.groceries), E("2025-08", -4_510, Self.hobbies), E("2025-09", -3_330, Self.unsorted),
                                                   E("2025-08", -770, Self.unsorted)] + Self.others + Self.edges))
        #expect(desk.store.monthRoot().notices == [.countedTwice(2)])
        let row = try #require(desk.store.monthRoot().notices.first)
        #expect(row.title(language: .english) == "2 payments counted twice" && row.title(language: .german) == "2 Zahlungen zählten doppelt")
        #expect(row.line(language: .english) == "Now each counts once. Some past months can show less spending.")
        #expect(row.line(language: .german) == "Jetzt zählt jede einmal. In manchen Monaten können deine Ausgaben dadurch niedriger sein.")
        #expect(row.action(language: .english) == "See payments" && row.action(language: .german) == "Buchungen ansehen")

        let next = try await desk.restarted(version: "this-engine", defaults: defaults)
        #expect(next.store.monthRoot().notices == [.countedTwice(2)], "it waits")
        let list = try #require(next.phone.countedTwice.notice(in: next.store.dashboard))
        let rows = list.rows(in: try #require(next.store.dashboard)).map(\.id)
        #expect(Set(rows) == [try await desk.id(Self.debitA), try await desk.id(Self.debitB)] && rows.count == 2, "its list has as many")
        next.phone.countedTwice.settle()
        #expect(next.store.monthRoot().notices.isEmpty)
        for version in ["this-engine", "a-later-engine"] {
            #expect(try await desk.restarted(version: version, defaults: defaults).store.monthRoot().notices.isEmpty, "never again")
        }
    }

    @Test func theMonthScreenForOnePayment() async throws {
        let row = try #require(try await Self.updated(sorted: 1, PhoneTest.defaults()).store.monthRoot().notices.first)
        #expect(row == .countedTwice(1))
        #expect(row.title(language: .english) == "1 payment counted twice" && row.title(language: .german) == "1 Zahlung zählte doppelt")
    }

    /// A new installation has never counted anything twice, not even when a later app has another engine; nor has a store that
    /// comes out of a backup, or one that had no PayPal file at the update.
    @Test func theMonthScreenSaysNothingOtherwise() async throws {
        let defaults = PhoneTest.defaults(), new = try await Self.fullDesk(defaults: defaults)
        await new.reload()
        #expect(new.store.monthRoot().notices.isEmpty)
        for version in ["counting-test", "a-later-engine"] {
            #expect(try await new.restarted(version: version, defaults: defaults).store.monthRoot().notices.isEmpty, "\(version)")
        }

        let old = PhoneTest.defaults()
        old.set("an-older-engine", forKey: PhoneBackend.learnedVersionKey)
        let empty = try await Desk.open(defaults: old)
        try await empty.phone.restore(try await new.phone.export().encoded())
        #expect(try await empty.sums() == Self.sums(Self.once()))
        #expect(empty.store.monthRoot().notices.isEmpty)

        let third = PhoneTest.defaults(), bankOnly = try await Self.sortedDesk()
        third.set("an-older-engine", forKey: PhoneBackend.learnedVersionKey)
        let updated = try await bankOnly.restarted(version: "this-engine", defaults: third)
        try await updated.take(Self.paypalFile)
        #expect(try await updated.sums() == Self.sums(Self.once()))
        #expect(updated.store.monthRoot().notices.isEmpty)
        #expect(try await updated.restarted(version: "this-engine", defaults: third).store.monthRoot().notices.isEmpty)
    }

    // MARK: 7 · without PayPal's file

    /// The same steps in a ledger without PayPal's file: the bank's payments count, nothing speaks of PayPal, and the export is
    /// one that an earlier app could have written, but for its number.
    @Test(arguments: Way.allCases) func withoutPaypalsFileNothingIsDifferent(_ way: Way) async throws {
        let defaults = PhoneTest.defaults(), desk = try await Desk.open(defaults: defaults)
        let isSplit = way == .learnedRule
        let first = try await desk.take(isSplit ? Self.bank([Self.debitA, Self.kontor], balances: Self.printed, name: "first.csv") : Self.bankFile)
        #expect(first.paypalNotices.isEmpty && first.results.map(\.added) == [isSplit ? 2 : 6])
        let unsorted = Self.byBank(Self.unsorted, Self.unsorted, Self.unsorted)
        if !isSplit { #expect(try await desk.sums() == Self.sums(unsorted)) }
        try await Self.sort(way, a: try await desk.id(Self.debitA), in: desk, rest: isSplit ? Self.bankFile : nil) { desk in
            (try await desk.id(Self.debitB), try await desk.id(Self.debitC))
        }
        #expect(try await desk.sums() == Self.sums(Self.byBank()))
        #expect(try Self.accounts(try await desk.dashboard()) == Self.bankAccount)
        #expect(desk.imports.banner?.paypalNotices.isEmpty != false && desk.store.monthRoot().notices.isEmpty)
        let shown = try #require(desk.store.dashboard)
        #expect(shown.pairs?.isEmpty != false && shown.transactions.allSatisfy { $0.paypalMark == nil && $0.paypalMatched == nil && $0.paypalTopUp != true })
        let a = try await desk.id(Self.debitA)
        #expect(desk.store.rowActions(for: try #require(shown.transactions.first { $0.id == a })).allSatisfy { $0 != .countToo && $0 != .countOnce })

        let export = try await desk.phone.export()
        var earlier = export
        earlier.schema = 15
        let text = String(decoding: try export.encoded(), as: UTF8.self)
        #expect(text.replacingOccurrences(of: "\"schema\" : 16", with: "\"schema\" : 15") == String(decoding: try earlier.encoded(), as: UTF8.self))
        #expect(!text.contains("apart"))
        for backup in [export, earlier] {
            let again = try await desk.restored(try backup.encoded())
            #expect(try await again.sums() == Self.sums(Self.byBank()))
            #expect(try await again.stored() == desk.stored())
        }
        let next = try await desk.restarted(version: "a-new-engine", defaults: defaults)
        #expect(try await next.sums() == Self.sums(Self.byBank()))
        #expect(next.store.monthRoot().notices.isEmpty)
    }
}

// MARK: - 8 · random steps

/// Made-up lives with these payments: files in any order, sorting, counting too and once, undo, deleting, switching, backups.
/// After every step the months, the categories and the accounts are what `Paper` works out.
extension CountedOnceOutsideTests {
    private nonisolated enum Row: String, CaseIterable, CustomStringConvertible {
        var description: String { rawValue }

        case first, buyA, buyB, buyC, last
        case debitA, kontor, stray, salary, debitB, debitC, later

        static let debits: [Row] = [.debitA, .debitB, .debitC]
        static let inBank: [Row] = [.debitA, .kontor, .stray, .salary, .debitB, .debitC, .later]

        var paypal: P? {
            switch self {
            case .first: CountedOnceOutsideTests.first
            case .buyA: CountedOnceOutsideTests.buyA
            case .buyB: CountedOnceOutsideTests.buyB
            case .buyC: CountedOnceOutsideTests.buyC
            case .last: CountedOnceOutsideTests.last
            default: nil
            }
        }
        var bank: B? {
            switch self {
            case .debitA: CountedOnceOutsideTests.debitA
            case .debitB: CountedOnceOutsideTests.debitB
            case .debitC: CountedOnceOutsideTests.debitC
            case .kontor: CountedOnceOutsideTests.kontor
            case .salary: CountedOnceOutsideTests.salary
            case .later: CountedOnceOutsideTests.later
            // Someone else's payment to PayPal: no file has its purchase.
            case .stray: CountedOnceOutsideTests.debit("2025-08-20", -2_770, "Fern Kerzen")
            default: nil
            }
        }
        var day: String { paypal?.day ?? bank?.day ?? "" }
        var cents: Int { paypal?.cents ?? bank?.cents ?? 0 }
        var month: String { String(day.prefix(7)) }
        var isToPaypal: Bool { [.debitA, .debitB, .debitC, .stray, .later].contains(self) }
        var purchase: Row? { [.debitA: .buyA, .debitB: .buyB, .debitC: .buyC][self] }

        /// What the bank prints beside it, from 1000.00 euros.
        var balance: Int { 100_000 + Self.inBank.prefix { $0 != self }.reduce(cents) { $0 + $1.cents } }
    }

    private nonisolated enum File: String, CaseIterable, CustomStringConvertible {
        var description: String { rawValue }

        case bankSummer = "bank-summer.csv", bankAutumn = "bank-autumn.csv"
        case paypalAugust = "paypal-august.csv", paypalSeptember = "paypal-september.csv", paypalBoth = "paypal-both.csv"

        var rows: [Row] {
            switch self {
            case .bankSummer: [.debitA, .kontor, .stray, .salary]
            case .bankAutumn: [.salary, .debitB, .debitC, .later]
            case .paypalAugust: [.first, .buyA, .buyB]
            case .paypalSeptember: [.buyB, .buyC, .last]
            case .paypalBoth: [.first, .buyA, .buyB, .buyC, .last]
            }
        }
        var isPaypal: Bool { rows.contains { $0.paypal != nil } }
        /// Its days and three more on both sides.
        var covered: ClosedRange<String>? {
            switch self {
            case .paypalAugust: "2025-07-29"..."2025-09-02"
            case .paypalSeptember: "2025-08-27"..."2025-10-03"
            case .paypalBoth: "2025-07-29"..."2025-10-03"
            default: nil
            }
        }
        var file: ImportFile {
            guard isPaypal else {
                let balances = Dictionary(uniqueKeysWithValues: rows.compactMap { row in row.bank.map { ($0, row.balance) } })
                return CountedOnceOutsideTests.bank(rows.compactMap(\.bank), balances: balances, name: rawValue)
            }
            let isPaidByBank = { (row: Row) in row != .first && row != .last }
            return CountedOnceOutsideTests.paypal(rows.flatMap { row in row.paypal.map { isPaidByBank(row) ? [$0, $0.paid()] : [$0] } ?? [] }, name: rawValue)
        }
    }

    private nonisolated enum Step: Hashable {
        case load(File), delete(File), switchImport(File)
        /// By hand, for this payment alone.
        case sort(Row, String)
        case countToo(Row), moveApart(Row, String), countOnce(Row), ownTransfers(Row)
        case undo, backup, newEngine

        static let kinds: [[Step]] = [
            File.allCases.map { .load($0) }, File.allCases.map { .load($0) }, File.allCases.map { .delete($0) }, File.allCases.map { .switchImport($0) },
            [Row.debitA, .debitB, .debitC].flatMap { row in [groceries, hobbies].map { .sort(row, $0) } },
            [Row.buyA, .buyB, .kontor, .stray].flatMap { row in [groceries, household].map { .sort(row, $0) } },
            Row.debits.map { .countToo($0) }, Row.debits.map { .countToo($0) },
            Row.debits.flatMap { row in [hobbies, household].map { .moveApart(row, $0) } },
            Row.debits.map { .countOnce($0) }, Row.debits.map { .ownTransfers($0) }, [.undo], [.undo], [.backup], [.newEngine],
        ]
    }

    private nonisolated struct Choice: Equatable {
        enum By { case nobody, hand, apart }
        var category = unsorted
        var by = By.nobody
    }

    private nonisolated struct Paper {
        /// True: left out.
        var files: [File: Bool] = [:]
        var choices: [Row: Choice] = [:]
        var undo: [Row: Choice]?
        var hasDeletedBankFile = false
        /// While payments of the bank's are gone or left out, its balance is unknown or right.
        var hasGap: Bool { hasDeletedBankFile || files.contains { $0.value && !$0.key.isPaypal } }

        var stored: Set<Row> { Set(files.keys.flatMap(\.rows)) }
        var counted: Set<Row> { Set(files.keys.filter { files[$0] == false }.flatMap(\.rows)) }
        func choice(_ row: Row) -> Choice { choices[row] ?? Choice() }

        /// The purchase that this debit paid for, when both are there and the person doesn't let it count too.
        func partner(of row: Row) -> Row? {
            guard let purchase = row.purchase, counted.isSuperset(of: [row, purchase]), choice(row).by != .apart else { return nil }
            return purchase
        }

        /// The categories go from the debits to their purchases, which nobody sorted.
        var handedOver: Paper {
            var next = self
            for row in Row.debits {
                if let purchase = partner(of: row), choice(row).by == .hand, choice(row).category != transfers, choice(purchase).by == .nobody {
                    next.choices[purchase] = choice(row)
                }
            }
            return next
        }

        func permits(_ step: Step) -> Bool {
            switch step {
            case .load(let file): files[file] == nil
            case .delete(let file), .switchImport(let file): files[file] != nil
            case .sort(let row, let category): counted.contains(row) && choice(row).by != .apart && choice(row).category != category
            case .countToo(let row): partner(of: row) != nil
            case .moveApart(let row, let category): counted.contains(row) && choice(row).by == .apart && choice(row).category != category
            case .countOnce(let row): counted.contains(row) && choice(row).by == .apart
            // A payment in a pair offers no other category, and one nobody sorted is no choice to change.
            case .ownTransfers(let row): counted.contains(row) && partner(of: row) == nil && choice(row).by != .nobody && choice(row).category != transfers
            case .undo: undo != nil
            case .backup, .newEngine: !files.isEmpty
            }
        }

        /// Whether something new was sorted, so that the categories have gone over by the end of the step.
        mutating func apply(_ step: Step) -> Bool {
            let before = choices, previous = undo, known = stored
            var sorts = false
            undo = nil
            switch step {
            case .load(let file):
                files[file] = false
                sorts = stored != known
            case .delete(let file):
                files[file] = nil
                hasDeletedBankFile = hasDeletedBankFile || !file.isPaypal
                let rest = stored
                choices = choices.filter { rest.contains($0.key) }
            case .switchImport(let file):
                files[file]?.toggle()
                sorts = files[file] == false
            case .sort(let row, let category): choices[row] = Choice(category: category, by: .hand)
            case .countToo(let row):
                undo = before
                let old = choice(row).category
                choices[row] = Choice(category: [unsorted, transfers].contains(old) ? household : old, by: .apart)
            case .moveApart(let row, let category):
                undo = before
                choices[row] = Choice(category: category, by: .apart)
            case .countOnce(let row):
                undo = before
                choices[row]?.by = .hand
            case .ownTransfers(let row):
                undo = before
                choices[row] = Choice(category: transfers, by: .hand)
            case .undo: choices = previous ?? before
            case .backup: break
            case .newEngine: sorts = true
            }
            return sorts
        }

        var entries: [E] {
            counted.compactMap { row in
                let choice = choice(row)
                guard partner(of: row) == nil, choice.category != transfers else { return nil }
                let isCovered = files.contains { $0.value == false && $0.key.covered?.contains(row.day) == true }
                if row.isToPaypal, choice.by == .nobody, isCovered { return nil }
                return E(row.month, row.cents, choice.category)
            }
        }

        func accounts(_ months: [String]) -> [String] {
            let bank = Row.inBank.filter { counted.contains($0) }, paypal = [Row.first, .last].filter { counted.contains($0) }
            return months.flatMap { month -> [String] in
                func change(_ rows: [Row]) -> Int { rows.filter { $0.month == month }.reduce(0) { $0 + $1.cents } }
                let balance = bank.last { $0.month <= month }.map { String($0.balance) } ?? "unknown"
                return (bank.isEmpty ? [] : ["\(month) bank \(change(bank)) balance \(balance)"])
                    + (change(paypal) == 0 ? [] : ["\(month) PayPal \(change(paypal))"])
            }.sorted()
        }
    }

    private nonisolated struct Difference: Error {
        let field: String, expected: [String], actual: [String]
    }

    private static func take(_ step: Step, _ paper: Paper, in desk: Desk, undo: BatchUndo?) async throws -> (Desk, BatchUndo?) {
        func id(_ row: Row) async throws -> String {
            if let bank = row.bank { try await desk.id(bank) } else { try await desk.id(try #require(row.paypal)) }
        }
        await desk.reload()
        switch step {
        case .load(let file):
            try await desk.take(file.file)
            desk.imports.close()
        case .delete(let file): try await desk.delete(file.rawValue)
        case .switchImport(let file): try await desk.leaveOut(file.rawValue, paper.files[file] == false)
        case .sort(let row, let category):
            if let bank = row.bank { try await desk.sort(bank, category) } else { try await desk.sort(try #require(row.paypal), category) }
        case .countToo(let row):
            let has = ![unsorted, transfers].contains(paper.choice(row).category)
            return (desk, try await desk.countToo(try #require(row.bank), in: has ? nil : household).undo)
        case .moveApart(let row, let category): return (desk, try await desk.store.switchCategory(ids: [try await id(row)], to: category).undo)
        case .countOnce(let row): return (desk, try #require(try await desk.store.countOnce(try await id(row)), "it is refused").undo)
        case .ownTransfers(let row): return (desk, try await desk.store.switchCategory(ids: [try await id(row)], to: transfers).undo)
        case .undo:
            let outcome = try await undo?.perform()
            guard outcome == .undone else { throw Difference(field: "undo", expected: ["undone"], actual: ["\(String(describing: outcome))"]) }
        case .backup: return (try await desk.restored(), nil)
        case .newEngine: return (try await desk.restarted(version: UUID().uuidString), nil)
        }
        return (desk, nil)
    }

    /// Takes the steps and compares after each. Returns the first difference and the step that brought it.
    private static func run(_ steps: [Step]) async -> (index: Int, difference: Difference)? {
        var paper = Paper(), index = 0
        do {
            var desk = try await Desk.open(), undo: BatchUndo?
            for step in steps {
                (desk, undo) = try await take(step, paper, in: desk, undo: undo)
                let sorts = paper.apply(step)
                if sorts { paper = paper.handedOver }
                let dashboard = try await desk.dashboard()
                let found = sums(dashboard)
                // Nothing says which other steps sort; when one did, the categories have gone over already.
                if !sorts, found != sums(paper.entries), found == sums(paper.handedOver.entries) { paper = paper.handedOver }
                guard found == sums(paper.entries) else { throw Difference(field: "sums", expected: sums(paper.entries), actual: found) }
                let accounts = try accounts(dashboard), months = dashboard.accounts.map { $0.months.keys.sorted() } ?? []
                let unknown = Set(accounts.filter { paper.hasGap && $0.hasSuffix(" unknown") })
                let expected = paper.accounts(months).map { line in
                    let without = line.replacing(/balance .*/, with: "balance unknown")
                    return unknown.contains(without) ? without : line
                }
                guard Set(months).isSuperset(of: paper.entries.map(\.month)), accounts == expected else {
                    throw Difference(field: "accounts", expected: expected, actual: accounts)
                }
                index += 1
            }
            return nil
        } catch let difference as Difference {
            return (index, difference)
        } catch {
            return (index, Difference(field: "a step fails", expected: [], actual: [String(reflecting: error)]))
        }
    }

    private nonisolated static func sequences() -> [[Step]] {
        var state: UInt64 = 0x5EED_2010
        func pick(_ count: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 32) % UInt64(count))
        }
        return (0..<40).map { _ in
            var paper = Paper()
            return (0..<(9 + pick(9))).map { _ in
                let kinds = Step.kinds.map { $0.filter { paper.permits($0) } }.filter { !$0.isEmpty }
                let kind = kinds[pick(kinds.count)], step = kind[pick(kind.count)]
                if paper.apply(step) { paper = paper.handedOver }
                return step
            }
        }
    }

    private nonisolated static func isPossible(_ steps: [Step]) -> Bool {
        var paper = Paper()
        return steps.allSatisfy { step in
            guard paper.permits(step) else { return false }
            if paper.apply(step) { paper = paper.handedOver }
            return true
        }
    }

    /// Without it a change to the steps or the seed could leave a situation out unseen.
    @Test func theRandomStepsReachEverySituation() {
        var kinds: Set<String> = [], situations: Set<String> = []
        for steps in Self.sequences() {
            var paper = Paper()
            for step in steps {
                kinds.insert(String("\(step)".prefix { $0 != "(" }))
                let apart = Row.debits.filter { paper.choice($0).by == .apart && paper.counted.contains($0) }
                if !apart.isEmpty {
                    if case .load = step { situations.insert("a file beside one that counts too") }
                    if case .delete = step { situations.insert("a deletion beside one that counts too") }
                    if case .switchImport = step { situations.insert("a switch beside one that counts too") }
                    if step == .backup { situations.insert("a backup with one that counts too") }
                    if step == .newEngine { situations.insert("a new engine with one that counts too") }
                }
                if paper.handedOver.choices != paper.choices { situations.insert("a category that goes over later") }
                let sorts = paper.apply(step)
                if sorts, paper.handedOver.choices != paper.choices { situations.insert("a category that goes over") }
                if sorts { paper = paper.handedOver }
            }
        }
        #expect(kinds == ["load", "delete", "switchImport", "sort", "countToo", "moveApart", "countOnce", "ownTransfers", "undo", "backup", "newEngine"])
        #expect(situations.count == 7, "\(situations.sorted())")
        #expect(Self.sequences().count >= 30)
    }

    /// A difference is reported with as few steps as still bring it.
    @Test func everyRandomLifeCountsWhatThePaperSays() async {
        var reported = 0
        for (number, all) in Self.sequences().enumerated() {
            guard var failure = await Self.run(all) else { continue }
            var steps = Array(all.prefix(failure.index + 1))
            for index in steps.indices.reversed() where steps.count > 1 && index < steps.count - 1 {
                var fewer = steps
                fewer.remove(at: index)
                if Self.isPossible(fewer), let found = await Self.run(fewer), found.index == fewer.count - 1, found.difference.field == failure.difference.field {
                    (steps, failure) = (fewer, found)
                }
            }
            let trace = steps.map { "\($0)" }.joined(separator: " → ")
            let expected = Set(failure.difference.expected), actual = Set(failure.difference.actual)
            Issue.record("Life \(number): \(trace)\n\(failure.difference.field)\nTrue: \(expected.subtracting(actual).sorted())\nActual: \(actual.subtracting(expected).sorted())")
            reported += 1
            if reported == 4 { return }
        }
    }
}
