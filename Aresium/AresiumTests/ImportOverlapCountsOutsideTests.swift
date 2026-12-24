import Foundation
import Testing
@testable import Aresium

/// When a file is asked about because another account has its payments: at least three of them, and more than it doesn't have on days on
/// which it has something. Only payments that count now matter, on both sides. After each true answer every payment counts once.
/// Every file is made up, and what is there and what is missing is counted from its rows.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportOverlapCountsOutsideTests {
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    private static let number = "iban:" + F.iban

    /// One payment on each of these days of a month, each with an amount of its own.
    private static func month(_ month: Int, _ days: ClosedRange<Int>, _ code: String, shop: String = "Quarz Shop") -> [B] {
        days.map { B(String(format: "2026-%02d-%02d", month, $0), -(month * 1_000 + $0), "\(shop) \($0)", "Purchase", code) }
    }
    /// Other payments on the same days.
    private static func others(_ bookings: [B]) -> [B] { bookings.map { B($0.day, $0.cents - 40_000, "Tavrix Shop", "Order", $0.code) } }

    /// The desk with these payments in a table's account, which is called "Table"; `own`: what the statement's account has already.
    private static func desk(_ home: String, table: [B], own: [B] = []) async throws -> (desk: OutsideDesk, table: String) {
        let desk = try await OutsideDesk.open(home)
        if !own.isEmpty { #expect(try await desk.take(F.camt(own, name: "own.xml")).added == own.count) }
        let first = try await desk.take(F.bank(table, name: "table.csv"), to: .new("Table"))
        #expect(first.added == table.count)
        return (desk, try #require(first.accountID))
    }

    // MARK: how many

    nonisolated struct Count: Sendable, CustomTestStringConvertible {
        let there: Int, missing: Int
        var testDescription: String { "\(there) there, \(missing) missing" }
    }
    nonisolated static let counts: [Count] = [2, 3, 4, 12].flatMap { there in [-1, 0, 1].map { Count(there: there, missing: there + $0) } }
        + [Count(there: 2, missing: 0), Count(there: 3, missing: 0), Count(there: 3, missing: 1)]

    /// The file has rows of the other account, other rows on that account's days, and many on days it has nothing on, which say nothing.
    @Test(arguments: counts, ["EUR", "GBP"]) func atLeastThreeAndMoreThanMissing(_ count: Count, home: String) async throws {
        let shared = Self.month(3, 1...count.there, home), theirs = count.missing == 0 ? [] : Self.month(4, 1...count.missing, home)
        let file = shared + Self.others(theirs) + Self.month(6, 1...20, home), asks = count.there >= 3 && count.there > count.missing
        for own in [[], Self.month(1, 1...4, home)] {
            for isTheSame in asks ? [true, false] : [true] {
                let (desk, table) = try await Self.desk(home, table: shared + theirs, own: own), before = try await desk.phone.export()
                let window = try await desk.opens(F.camt(file, name: "file.xml"))
                #expect((window != nil) == asks, "with \(own.count) payments of its own")
                guard let window else {
                    #expect(desk.result(of: "file.xml")?.added == file.count && desk.result(of: "file.xml")?.leftOut == [])
                    #expect(try await desk.lines() == (own + shared + theirs + file).lines())
                    continue
                }
                let overlap = try #require(window.overlap)
                #expect(overlap.account == table)
                if home != "EUR" { #expect(overlap.name == "Table", "as the person called it") }
                #expect(overlap.rows == Set(0..<count.there) && overlap.count == file.count && overlap.beginsAccount == own.isEmpty)
                #expect(overlap.pairs.count == min(3, count.there) && overlap.number != nil)
                if own.isEmpty { #expect(overlap.adds == file.count - count.there) }
                #expect(!window.canConfirm && window.stop == nil)
                #expect(try await desk.phone.export() == before)

                #expect(await window.says(isTheSame ? (own.isEmpty ? .sameAccount : .leaveOut) : .other), "nothing else is open")
                await desk.imports.pendingImportsFinished()
                #expect(desk.imports.question == nil)
                let result = try #require(desk.result(of: "file.xml")), new = file.count - (isTheSame ? count.there : 0)
                #expect(result.added == new && result.already == (isTheSame && own.isEmpty ? count.there : 0))
                #expect(result.leftOut.map(\.count) == (isTheSame && !own.isEmpty ? [count.there] : []))
                #expect(result.accountID == (isTheSame && own.isEmpty ? table : Self.number))
                #expect(try await desk.countedLines() == (own + theirs + (isTheSame ? file : shared + file)).lines())
            }
        }
    }

    /// The same purchase three times in the file; the other account has it never, once, twice or three times, and `others` more of its rows.
    /// Each is compared once.
    @Test(arguments: 0...3, 0...3) func threeTimesTheSameRow(stored: Int, others: Int) async throws {
        let coffee = B("2026-03-05", -320, "Quarz Cafe", "Coffee", "EUR"), more = others == 0 ? [] : Self.month(3, 10...(9 + others), "EUR")
        let last = B("2026-03-28", -9_900, "Tavrix", "Map", "EUR"), file = Array(repeating: coffee, count: 3) + more
        let table = Array(repeating: coffee, count: stored) + more + [last], count = OutsideOverlap(file.lines(), other: table.lines())
        #expect(count.there == stored + others && count.missing == (stored == 0 ? 0 : 3 - stored))
        for own in [[], Self.month(1, 1...4, "EUR")] {
            let (desk, id) = try await Self.desk("EUR", table: table, own: own)
            let (asked, result) = try await desk.givesTruly(F.camt(file, name: "file.xml"), own.isEmpty ? [id] : [id, Self.number])
            let question: OutsideQuestion = own.isEmpty ? .sameAccount(id, found: count.there) : .samePayments(id, found: count.there)
            #expect(asked == (count.asks ? [question] : []))
            #expect(result.added == (count.asks ? 3 - stored : file.count))
            // Whoever isn't asked has the shared ones twice: they are too few.
            let all = count.asks ? own + [last] + file : own + table + file
            #expect(try await desk.countedLines() == all.lines())
        }
    }

    /// The other account has a purchase three times and the file once: one row is there, not three.
    @Test(arguments: [2, 3]) func onceInTheFileAndThreeTimesThere(others: Int) async throws {
        let coffee = B("2026-03-05", -320, "Quarz Cafe", "Coffee", "EUR"), file = [coffee] + Self.month(3, 10...(8 + others), "EUR")
        let (desk, id) = try await Self.desk("EUR", table: [coffee, coffee] + file)
        let (asked, result) = try await desk.givesTruly(F.camt(file, name: "file.xml"), [id])
        #expect(asked == (others == 3 ? [.sameAccount(id, found: 3)] : []))
        #expect(result.added == (others == 3 ? 0 : 2))
    }

    /// Rows the file's account has already are missing in the other one all the same, on its days: they speak for two accounts.
    @Test(arguments: [2, 3], ["EUR", "GBP"]) func whatItsOwnAccountHasIsMissing(known: Int, home: String) async throws {
        let theirs = Self.month(4, 1...known, home), own = Self.others(theirs), shared = Self.month(3, 1...3, home)
        let (desk, id) = try await Self.desk(home, table: shared + theirs, own: own)
        let (asked, result) = try await desk.givesTruly(F.camt(own + shared, name: "file.xml"), [id, Self.number])
        #expect(asked == (known == 2 ? [.samePayments(id, found: 3)] : []))
        #expect(result.already == known && result.added == (known == 2 ? 0 : 3))
    }

    /// What its own account has isn't there in the other one, so nothing is asked again about it.
    @Test func whatBothHaveIsNotAskedAbout() async throws {
        let shared = Self.month(3, 1...8, "EUR"), april = Self.month(4, 1...5, "EUR")
        let (desk, id) = try await Self.desk("EUR", table: shared + april)
        await desk.give(F.camt(shared, name: "march.xml"))
        let window = try await desk.window()
        #expect(await window.says(.other), "somebody imports them twice")
        await desk.imports.pendingImportsFinished()
        // Two and then three more that only the other one has.
        #expect(try await desk.givesTruly(F.camt(shared + april.prefix(2), name: "two.xml"), [id, Self.number]).asked == [])
        let (asked, result) = try await desk.givesTruly(F.camt(shared + april, name: "three.xml"), [id, Self.number])
        #expect(asked == [.samePayments(id, found: 3)] && result.already == 10 && result.added == 0)
        let left = try await desk.payments().filter { $0.account == id && april[2...].map(\.day).contains($0.bookingDate) }.map(\.id)
        #expect(result.leftOut == [LeftOutPayments(payments: left, account: id, name: try await desk.phone.ledger.account(id)?.name ?? "")])
        #expect(left.count == 3)
    }

    /// The same day and amount in another currency is another payment, and speaks for another account.
    @Test(arguments: ["EUR", "GBP"]) func anotherCurrencyIsAnotherPayment(home: String) async throws {
        let shared = Self.month(3, 1...4, home), abroad = Self.month(4, 1...4, home), foreign = abroad.map { B($0.day, $0.cents, $0.shop, $0.text, "USD") }
        let (none, _) = try await Self.desk(home, table: foreign)
        #expect(try await none.givesTruly(F.camt(abroad, name: "file.xml"), []).asked == [])
        let (desk, id) = try await Self.desk(home, table: shared + foreign)
        #expect(try await desk.givesTruly(F.camt(shared + abroad.prefix(3), name: "three.xml"), [id]).asked == [.sameAccount(id, found: 4)])
        let (other, _) = try await Self.desk(home, table: shared + foreign)
        #expect(try await other.givesTruly(F.camt(shared + abroad, name: "four.xml"), []).asked == [], "as many are missing as there")
    }

    // MARK: account numbers

    /// Files with different account numbers are different accounts, however much they share, also where the other one began with a table.
    @Test(arguments: ["EUR", "GBP"]) func twoNumbersAreTwoAccounts(home: String) async throws {
        let fees = (1...8).map { B("2026-0\($0)-03", -500, "Quarz Bank", "Monthly fee", home) }
        let (desk, id) = try await Self.desk(home, table: fees)
        #expect(try await desk.givesTruly(F.camt(fees, name: "mine.xml"), [id]).asked == [.sameAccount(id, found: 8)])
        let other = try await desk.givesTruly(F.mt940(fees, code: home, number: Build47Store.ibans[1], name: "other.sta"), [])
        #expect(other.asked == [] && other.result.added == 8 && other.result.accountID == "iban:" + Build47Store.ibans[1])
        #expect(try await desk.countedLines() == (fees + fees).lines())
        // A table without a number can be either's: the account that took such a table has it, and nothing is asked.
        #expect(try await desk.givesTruly(F.bank(fees, name: "again.csv"), [id]).result.already == 8)
    }

    // MARK: payments that don't count now

    nonisolated enum Gone: CaseIterable { case leftOut, deleted }

    /// The other account's import is left out or deleted: the file is all there is of these payments, and nobody is asked.
    @Test(arguments: Gone.allCases, ["EUR", "GBP"]) func anImportThatIsGone(_ gone: Gone, home: String) async throws {
        let shared = Self.month(3, 1...6, home)
        for own in [[], Self.month(1, 1...4, home)] {
            let (desk, id) = try await Self.desk(home, table: shared, own: own)
            if gone == .leftOut { try await desk.leaveOut("table.csv") } else { try await desk.deleteImport(of: "table.csv") }
            let (asked, result) = try await desk.givesTruly(F.camt(shared, name: "file.xml"), own.isEmpty ? [id] : [id, Self.number])
            #expect(asked == [] && result.added == 6 && result.leftOut.isEmpty)
            #expect(try await desk.countedLines() == (own + shared).lines())
        }
    }

    /// Of the other account's two imports one is left out: only what still counts is asked about, and what doesn't is in the file.
    @Test(arguments: [false, true], ["EUR", "GBP"]) func oneOfTwoImportsIsLeftOut(hasOwn: Bool, home: String) async throws {
        let february = Self.month(2, 1...6, home), march = Self.month(3, 1...6, home), own = hasOwn ? Self.month(1, 1...4, home) : []
        let (desk, id) = try await Self.desk(home, table: february, own: own)
        try await desk.take(F.bank(march, name: "march.csv"), to: .stored(id))
        try await desk.leaveOut("table.csv")
        let (asked, result) = try await desk.givesTruly(F.camt(february + march, name: "file.xml"), hasOwn ? [id, Self.number] : [id])
        let question: OutsideQuestion = hasOwn ? .samePayments(id, found: 6) : .sameAccount(id, found: 6)
        #expect(asked == [question])
        #expect(result.leftOut.map(\.count) == (hasOwn ? [6] : []) && result.added == (hasOwn ? 6 : 0))
        #expect(try await desk.countedLines() == (own + february + march).lines())
    }

    /// An import is left out, but another one has the same payments: they count, and are asked about.
    @Test func anotherImportStillHasThem() async throws {
        let march = Self.month(3, 1...6, "EUR"), (desk, id) = try await Self.desk("EUR", table: march)
        try await desk.take(F.bank(march + Self.month(4, 1...2, "EUR"), name: "longer.csv"))
        try await desk.leaveOut("table.csv")
        #expect(try await desk.givesTruly(F.camt(march, name: "file.xml"), [id]).asked == [.sameAccount(id, found: 6)])
        #expect(try await desk.countedLines() == (march + Self.month(4, 1...2, "EUR")).lines())
    }

    nonisolated enum OwnGone: CaseIterable { case leftOut, deleted, bothLeftOut }

    /// The statement's own copies don't count now, the table's do. The statement again would make them count twice, so it is asked about.
    /// Where the table's don't count either, nothing is asked, and they count once.
    @Test(arguments: OwnGone.allCases, ["EUR", "GBP"]) func itsOwnImportIsGone(_ gone: OwnGone, home: String) async throws {
        let shared = Self.month(3, 1...6, home), more = Self.month(4, 1...2, home), january = Self.month(1, 1...4, home)
        let desk = try await OutsideDesk.open(home)
        try await desk.take(F.camt(january, name: "january.xml"))
        try await desk.take(F.camt(shared, name: "march.xml"))
        if gone == .deleted { try await desk.deleteImport(of: "march.xml") } else { try await desk.leaveOut("march.xml") }
        let table = try await desk.take(F.bank(shared, name: "table.csv"), to: .new("Table")), id = try #require(table.accountID)
        #expect(table.added == 6)
        if gone == .bothLeftOut { try await desk.leaveOut("table.csv") }
        let (asked, result) = try await desk.givesTruly(F.camt(shared + more, name: "file.xml"), [id, Self.number])
        #expect(asked == (gone == .bothLeftOut ? [] : [.samePayments(id, found: 6)]))
        #expect(result.leftOut.map(\.count) == (gone == .bothLeftOut ? [] : [6]))
        #expect(try await desk.countedLines() == (january + shared + more).lines())
    }

    /// Payments the person sorted as moved between their own accounts are in no total, but they are that account's: the file is asked
    /// about, or they would come back as spending.
    @Test func paymentsSortedAsOwnTransfers() async throws {
        let moved = (1...5).map { B("2026-0\($0)-05", -30_000, "Alex Example", "Household money", "EUR") }
        let (desk, id) = try await Self.desk("EUR", table: moved)
        let transfers = try #require(try await desk.phone.dashboard(language: .english).categories.first { $0.name.contains("Own transfers") }).name
        for payment in try await desk.payments() { _ = try await desk.phone.switchCategory(id: payment.id, to: transfers) }
        #expect(try await desk.phone.dashboard(language: .english).total.expense == 0)
        #expect(try await desk.givesTruly(F.camt(moved, name: "file.xml"), [id]).asked == [.sameAccount(id, found: 5)])
        #expect(try await desk.countedLines() == moved.lines())
        #expect(try await desk.phone.dashboard(language: .english).total.expense == 0)
    }

    /// The table names no currency. Which payments are there depends on the one the person says they are in, and is asked after that.
    @Test func theCurrencyDecidesWhatIsThere() async throws {
        let rows = Self.month(3, 1...6, "USD"), open = rows.map { B($0.day, $0.cents, $0.shop, $0.text) }
        for isRight in [true, false] {
            let desk = try await OutsideDesk.open("GBP", layouts: [F.layout(hasCurrency: false)])
            let dollars = try #require(try await desk.take(F.camt(rows, name: "dollars.xml")).accountID)
            let window = try #require(try await desk.opens(F.table(open, hasCurrency: false, name: "open.csv")))
            #expect(window.overlap == nil, "in pounds nobody has them")
            await desk.pick(rows: "USD", in: window)
            #expect(window.overlap?.account == dollars && window.overlap?.rows.count == 6 && !window.canConfirm)
            if isRight {
                #expect(await window.says(.sameAccount))
            } else {
                await desk.pick(rows: "GBP", in: window)
                #expect(window.overlap == nil)
                await desk.pick(account: .new("Pounds"), in: window)
                try await desk.yes(window)
            }
            await desk.imports.pendingImportsFinished()
            let result = try #require(desk.result(of: "open.csv"))
            #expect(result.added == (isRight ? 0 : 6) && (result.accountID == dollars) == isRight)
            #expect(try await desk.lines() == (isRight ? rows : rows + rows.map { B($0.day, $0.cents, $0.shop, $0.text, "GBP") }).lines())
        }
    }

    // MARK: a file that doesn't fit its own account

    /// Rows its account has with another day come first. One or two of them can be other payments; then the question about the other
    /// account follows. Three can't, and nothing else is asked.
    @Test(arguments: ["EUR", "GBP"], [2, 3]) func aStopComesFirst(home: String, few: Int) async throws {
        let march = (1...8).map { FitRow("2026-03-0\($0)", -100 - $0, "Quarz Shop \($0)", valued: "2026-03-0\($0 + 1)") }.in(home)
        let april = (1...5).map { FitRow("2026-04-0\($0)", -900 - $0, "Tavrix Shop \($0)") }.in(home), other = FitReading.valueDate
        for answer in [ImportAnswers.Overlap.Answer.leaveOut, .other] {
            let desk = try await OutsideDesk.open(home, layouts: [FitTable.layout()])
            try await desk.take(FitTable.file(march, name: "march"), to: .new("Table"))
            let statement = try #require(try await desk.take(F.camt(april.map(other.read), name: "april.xml")).accountID)
            try await desk.phone.saveLayout(other.turned(FitTable.layout()))
            let before = try await desk.lines(), window = try #require(try await desk.opens(FitTable.file(Array(march.prefix(few)) + april, name: "file")))
            #expect(window.stop?.readDifferently?.rows.count == few && window.overlap == nil)
            if few == 3 {
                #expect(await window.importAnyway() == false)
                await window.settled()
                #expect(window.stop != nil && window.overlap == nil && !window.canConfirm)
                #expect(try await desk.lines() == before)
                continue
            }
            #expect(await window.importAnyway() == false, "these are different payments, and there is more to ask")
            let next = try await desk.window()
            #expect(next.overlap?.account == statement && next.overlap?.rows.count == 5 && next.overlap?.beginsAccount == false)
            // In pounds the line about the file's account comes last.
            #expect(await next.says(answer) == (home == "EUR"))
            if home != "EUR" {
                #expect(next.overlap == nil && next.account?.question.chosen != nil)
                try await desk.yes(next)
            }
            await desk.imports.pendingImportsFinished()
            let result = try #require(desk.result(of: "file")), isLeft = answer == .leaveOut
            #expect(result.added == (isLeft ? 2 : 7) && result.leftOut.map(\.count) == (isLeft ? [5] : []))
            #expect(try await desk.lines() == (before + (march.prefix(2) + (isLeft ? [] : april)).map(other.read).lines()).sorted())
        }
    }

    // MARK: more than one other account

    /// The same bank account came in as two tables, of which the second has two or three rows beyond the first one's, and its statement has
    /// its own account. What is left out for the first one counts for nothing after that: `left`, how many only the second one has. Three of
    /// them are asked about and left out as well; two are too few.
    @Test(arguments: [3, 2]) func twoOtherAccountsHaveThem(left: Int) async throws {
        let rows = Self.month(3, 1...10, "EUR"), first = Array(rows[0..<6]), second = Array(rows[4..<(6 + left)]), january = Self.month(1, 1...4, "EUR")
        let desk = try await OutsideDesk.open("EUR", layouts: [F.layout()])
        try await desk.take(F.camt(january, name: "january.xml"))
        let one = try #require(try await desk.take(F.bank(first, name: "one.csv")).accountID)
        let two = try #require(try await desk.take(F.table(second, name: "two.csv")).accountID)
        #expect(one != two, "two rows in common aren’t asked about")
        let (asked, result) = try await desk.givesTruly(F.camt(rows, name: "file.xml"), [one, two, Self.number])
        #expect(asked.first == .samePayments(one, found: 6), "the one with the most of them first")
        let isBoth = left == 3
        #expect(asked.dropFirst() == (isBoth ? [.samePayments(two, found: left)] : []))
        #expect(result.leftOut.map(\.account) == (isBoth ? [one, two] : [one]) && result.leftOut.map(\.count) == (isBoth ? [6, left] : [6]))
        #expect(result.added == (isBoth ? 1 : 4))
        // The two tables share two rows.
        #expect(try await desk.countedLines() == (january + rows + rows[4..<6] + (isBoth ? [] : rows[6..<8])).lines())
    }

    /// Two people's accounts have payments of the file, one of them the file's own: the answer about one says nothing about the other.
    @Test(arguments: ["EUR", "GBP"]) func oneIsTheSameAndOneIsNot(home: String) async throws {
        let rows = Self.month(3, 1...9, home), january = Self.month(1, 1...4, home), fees = Array(rows[5..<9])
        let desk = try await OutsideDesk.open(home, layouts: [F.layout()])
        try await desk.take(F.camt(january, name: "january.xml"))
        let mine = try #require(try await desk.take(F.bank(Array(rows[0..<5]), name: "mine.csv"), to: .new("Table")).accountID)
        let theirs = try #require(try await desk.take(F.table(fees, name: "theirs.csv"), to: .new("Theirs")).accountID)
        let (asked, result) = try await desk.givesTruly(F.camt(rows, name: "file.xml"), [mine, Self.number])
        #expect(asked == [.samePayments(mine, found: 5), .samePayments(theirs, found: 4)])
        #expect(result.leftOut.map(\.count) == [5] && result.leftOut.map(\.account) == [mine] && result.added == 4)
        #expect(try await desk.countedLines() == (january + rows + fees).lines())
    }
}
