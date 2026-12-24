import Foundation
import Testing
@testable import Aresium

/// Which account a bank's file goes to, and when another account's payments are asked about: every case through the queue and
/// its window, as a person meets it. Every file is made up and read by the real engine.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportOverlapTests {
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking
    private typealias Old = Build47Store
    private static let iban = "iban:" + F.iban, n26 = "bank:n26:N26"

    /// A desk with the store of build 47.
    private static func old() async throws -> OutsideDesk {
        OutsideDesk(try await PhoneTest.backend(storage: Old.opened()))
    }

    /// One payment on each of these days, none like another.
    private static func daily(_ month: Int, _ days: ClosedRange<Int>, _ shop: String = "Quarz Kiosk", cents: Int = 1_000, code: String = "EUR") -> [B] {
        days.map { B(String(format: "2026-%02d-%02d", month, $0), -(cents + month * 100 + $0), "\(shop) \($0)", "Purchase", code) }
    }
    private static func daily(_ months: ClosedRange<Int>, _ days: ClosedRange<Int> = 1...10, code: String = "EUR") -> [B] {
        months.flatMap { daily($0, days, code: code) }
    }

    // MARK: a store from before

    @Test func aKnownBanksFilesGoOnInTheirAccount() async throws {
        let desk = try await Self.old(), bank = Old.Bank.n26
        let accounts = try await desk.phone.ledger.accounts().map(\.id)
        try await desk.takes(bank.table(bank.bookings(4...4), name: "april"), added: 10)
        try await desk.takes(bank.table(bank.bookings(1...12), name: "year"), added: 80, already: 40)
        #expect(try await desk.phone.ledger.accounts().map(\.id) == accounts)
        #expect(try await desk.lines(in: Self.n26) == bank.bookings(1...12).lines())
        // From now on the kind is written down.
        #expect(try await desk.phone.ledger.importRecords().first { $0.fileName == "year" }?.fileAccount == Self.n26)
    }

    /// The table and the statement of one account, stored as two: 40 payments of the whole statement are only in the table's.
    @Test(arguments: [ImportAnswers.Overlap.Answer.leaveOut, .other]) func oneAccountStoredAsTwo(_ answer: ImportAnswers.Overlap.Answer) async throws {
        let desk = try await Self.old(), bank = Old.Bank.vr, before = try await desk.lines(in: Self.iban)
        let window = try await desk.asks(F.camt(bank.bookings(1...6), number: Old.ibans[0], name: "all"), shared: 40, of: 120)
        #expect(window.overlap?.beginsAccount == false && window.overlap?.number == Old.ibans[0])
        #expect(window.question?.account == nil, "its number says the account")
        #expect(await desk.say(answer, in: window))
        let result = try #require(desk.result(of: "all"))
        #expect(result.added == (answer == .other ? 40 : 0) && result.already == 80)
        #expect(result.leftOut.map(\.count) == (answer == .other ? [] : [40]))
        #expect(try await desk.lines(in: Self.iban) == (answer == .other ? bank.bookings(1...6).lines() : before))
        // A longer statement: what was left out is still only there.
        let more = bank.bookings(1...6) + bank.bookings(7...7)
        if answer == .leaveOut {
            let next = try await desk.asks(F.camt(more, number: Old.ibans[0], name: "more"), shared: 40, of: 140)
            #expect(await desk.say(.leaveOut, in: next))
        } else { await desk.give(F.camt(more, number: Old.ibans[0], name: "more")) }
        #expect(desk.imports.question == nil && desk.result(of: "more")?.added == 20)
    }

    @Test func aTableOverTheStatementsDaysToo() async throws {
        let desk = try await Self.old(), bank = Old.Bank.c24, before = try await desk.lines()
        let window = try await desk.asks(bank.table(bank.bookings(1...6), name: "half a year"), shared: 30, of: 60)
        #expect(window.question?.account != nil, "without a number it can be another account's")
        #expect(await desk.say(.leaveOut, in: window))
        #expect(desk.result(of: "half a year")?.added == 0)
        #expect(try await desk.lines() == before)

        let name = try #require(try await desk.phone.ledger.accounts().first { $0.id == "iban:" + Old.ibans[1] }).name
        let other = try await OutsideDesk.open(nil)
        try await other.phone.restore(try await desk.phone.export().encoded())
        for desk in [desk, other] {
            let entry = try #require(try await desk.phone.ledger.importList().first { $0.record.fileName == "half a year" })
            let facts = ImportPresentation.facts(entry, language: .english)
            #expect(facts.last?.value == "0 new, 30 already there\n30 left out: they are in “\(name)”.", "\(facts)")
        }
        #expect(ImportWording.differences(try #require(desk.imports.banner).results, language: .german)
                == ["30 weggelassen: Sie stehen in „\(name)“."])
    }

    /// Tables without headings share one id there. One with other columns is another bank's.
    @Test func aTableWithoutHeadingsIsKnownByItsColumns() async throws {
        let desk = try await Self.old(), bank = Old.Bank.bare
        try await desk.phone.saveLayout(Self.five)
        try await desk.take(bank.table(bank.bookings(2...2), name: "same"), rows: "EUR")
        try await desk.take(Self.bare(Self.daily(2, 11...15), name: "other"), rows: "EUR")
        #expect(try await desk.lines(in: "layout:;") == bank.bookings(1...2).lines())
        #expect(try await desk.lines(in: "layout:;|#5") == Self.daily(2, 11...15).lines())
    }
    private static let five = CsvLayout(separator: ";", header: [], columnCount: 5, dateFormat: "YYYY-MM-DD", numberFormat: "en",
                                        columns: .init(date: 1, amount: 4, counterparty: [2], text: [3]))
    private static func bare(_ bookings: [B], name: String) -> ImportFile {
        ImportFile(name: name, data: F.data(bookings.map { ["7", $0.day, $0.shop, $0.text, $0.amount] }))
    }

    // MARK: whose file

    /// The statement and the table take turns. What the statement's account lacks is asked about each time it comes again.
    @Test func aTableAndStatementsInTurn() async throws {
        let desk = try await OutsideDesk.open("EUR")
        try await desk.takes(F.bank(Self.daily(1...1), name: "table 1"), added: 10)
        try await desk.takes(F.camt(Self.daily(2...2), name: "statement 2"), added: 10)
        try await desk.takes(F.bank(Self.daily(3...3), name: "table 3"), added: 10)
        #expect(await desk.say(.leaveOut, in: try await desk.asks(F.camt(Self.daily(3...3), name: "statement 3"), shared: 10, of: 10)))
        try await desk.takes(F.camt(Self.daily(4...4), name: "statement 4"), added: 10)
        #expect(await desk.say(.leaveOut, in: try await desk.asks(F.camt(Self.daily(3...4), name: "both"), shared: 10, of: 20)))
        #expect(try await desk.lines() == Self.daily(1...4).lines())
    }

    /// The file is from the statement's account, which was stored under its number: the next ones go there without a word.
    @Test func aStatementThenAKnownBanksTable() async throws {
        let desk = try await OutsideDesk.open("EUR")
        try await desk.takes(F.camt(Self.daily(1...3), name: "statement"), added: 30)
        let window = try await desk.asks(F.bank(Self.daily(3...4), name: "table"), shared: 10, of: 20)
        #expect(window.overlap?.beginsAccount == true && window.overlap?.adds == 10 && window.overlap?.number == nil)
        #expect(window.account == nil && !window.canConfirm, "the answer comes first")
        #expect(await desk.say(.sameAccount, in: window))
        #expect(desk.result(of: "table")?.added == 10 && desk.result(of: "table")?.already == 10)
        try await desk.takes(F.bank(Self.daily(5...5), name: "may"), added: 10)
        #expect(try await desk.phone.ledger.accounts().map(\.id) == [Self.iban])
        #expect(try await desk.lines() == Self.daily(1...5).lines())
        #expect(try await desk.phone.ledger.importMarks().isEmpty)
    }

    /// A year of a giro account, and a card with three payments that look the same. The card's account keeps the bank's id.
    private static func giro() -> [B] {
        (1...12).flatMap { month in
            [B(String(format: "2026-%02d-28", month), -490, "Quarz Bank", "Fee", "EUR")]
                + (1...27).map { B(String(format: "2026-%02d-%02d", month, $0), -(20_000 + month * 100 + $0), "Lumen Works \($0)", "Bill", "EUR") }
        }
    }
    @Test func aCardBesideAGiroAccount() async throws {
        let desk = try await OutsideDesk.open("EUR"), giro = Self.giro()
        try await desk.takes(F.camt(giro, name: "giro"), added: giro.count)
        let same = giro.filter { $0.cents == -490 }.prefix(3)
        let card = Self.daily(1...12, 1...16) + same
        try await desk.takes(F.bank(card, name: "card"), added: card.count)
        let accounts = try await desk.phone.ledger.accounts().map(\.id)
        #expect(accounts.count == 2 && accounts.contains { $0.hasPrefix("bank:") })
        try await desk.takes(Old.n26(Self.daily(1...3, 17...20), name: "another bank"), added: 12)
        // The card's file comes again with three more that look like the giro's. The rest speaks against it, though the card has it.
        let more = card + giro.filter { $0.cents == -490 }.dropFirst(3).prefix(3)
        try await desk.takes(F.bank(more, name: "card again"), added: 3, already: card.count)
    }

    @Test func aFileOfNothingButFees() async throws {
        let desk = try await OutsideDesk.open("EUR"), giro = Self.giro(), fees = giro.filter { $0.cents == -490 }
        try await desk.takes(F.camt(giro, name: "giro"), added: giro.count)
        let window = try await desk.asks(F.bank(fees, name: "fees"), shared: 12, of: 12)
        #expect(await desk.say(.other, in: window))
        #expect(desk.result(of: "fees")?.added == 12)
        #expect(try await desk.lines(in: Self.iban) == giro.lines())
        #expect(try await desk.phone.ledger.accounts().map(\.id).contains { $0.hasPrefix("bank:") })
    }

    /// Changed columns make a bank's table one of its own: the overlap and what follows stay in the bank's account.
    @Test func changedColumnsStayInTheAccount() async throws {
        let desk = try await OutsideDesk.open("EUR"), january = Self.daily(1...1, 1...20)
        try await desk.takes(Old.n26(january, name: "january"), added: 20)
        let layout = CsvLayout(separator: ",", header: ["Booking Date", "Value Date", "Partner Name", "Partner Iban", "Type", "Payment Reference", "Amount (EUR)"],
                               dateFormat: "YYYY-MM-DD", numberFormat: "en", columns: .init(date: 0, amount: 6, counterparty: [2], text: [4, 5]))
        let more = Array(january.suffix(10)) + Self.daily(2...2)
        let attempt = ImportAttempt(file: Old.n26(more, name: "more"), choice: ImportChoice(rows: "EUR", layout: layout))
        let result = try #require(try await desk.phone.importFiles(attempts: [desk.phone.confirming(attempt)]).first)
        #expect(result.added == 10 && result.already == 10 && result.accountID == Self.n26)
        #expect(try await desk.phone.ledger.importRecords().first { $0.fileName == "more" }?.fileAccount?.hasPrefix("layout:") == true)
        try await desk.takes(Old.n26(Self.daily(3...3), name: "march"), added: 10)
        #expect(try await desk.phone.ledger.accounts().map(\.id) == [Self.n26])
    }

    /// Two banks the engine recognises can write the same headings.
    @Test func twoBanksWithTheSameHeadings() async throws {
        let desk = try await OutsideDesk.open("EUR"), engine = desk.phone.engine
        for (month, id) in [(1, "bank:one"), (2, "bank:two"), (3, "bank:one")] {
            let read = try await engine.readBankFile(Old.n26(Self.daily(month...month)).data, layouts: [], options: ReadBasis().options())
            let file = ReadFile(file: read, name: "\(month)", attemptID: UUID(), basis: try await desk.phone.ledger.readBasis(), choice: ImportChoice(),
                                check: try read.checkedCurrencies(), account: LedgerAccount(id: id, name: id), firstHome: .decided(.euro))
            guard case let .saved(added, account) = try await desk.phone.ledger.add(file) else { Issue.record("\(month) asks"); return }
            #expect(added.added == 10 && account == id)
        }
    }

    /// Two people at one bank whose files don't show a number.
    @Test func twoAccountsAtOneBank() async throws {
        let desk = try await OutsideDesk.open("EUR")
        try await desk.takes(Old.n26(Self.daily(1, 1...20), name: "january"), added: 20)
        let theirs = Self.daily(1, 3...14, "Lumen Garden", cents: 50_000)
        let window = try await desk.stops(Old.n26(theirs, name: "their january"))
        #expect(window.overlap == nil && desk.choices(window).canChangeAccount)
        window.changeAccount(to: .new("Theirs"))
        await window.settled()
        try await desk.yes(window)
        let second = try #require(try await desk.phone.ledger.accounts().first { $0.name == "Theirs" }).id
        #expect(second.hasPrefix("acct:"), "the bank's own id is taken")
        try await desk.takes(Old.c24(Self.daily(2, 1...10), name: "another bank"), added: 10)
        await desk.give(Old.n26(Self.daily(2, 11...20), name: "february"))
        let next = try await desk.window()
        #expect(next.account?.question.chosen == nil && !next.canConfirm && next.overlap == nil)
        await desk.pick(account: .stored(second), in: next)
        try await desk.yes(next)
        #expect(try await desk.lines(in: second) == (theirs + Self.daily(2, 11...20)).lines())
    }

    // MARK: which payments are asked about

    /// Only what counts is compared: the import from January to March is left out.
    @Test func paymentsOutsideTheNumbersAreNotAskedAbout() async throws {
        let desk = try await OutsideDesk.open("EUR")
        try await desk.takes(F.bank(Self.daily(1...3), name: "first"), added: 30)
        try await desk.takes(F.bank(Self.daily(4...4), name: "april"), added: 10)
        try await desk.leaveOut("first")
        _ = try await desk.asks(F.camt(Self.daily(1...4), name: "statement"), shared: 10, of: 40)
    }

    /// The file's own account has them, too, but outside the numbers.
    @Test func ownPaymentsOutsideTheNumbersDoNotHelp() async throws {
        let desk = try await OutsideDesk.open("EUR"), rows = Self.daily(1, 1...3)
        try await desk.takes(F.bank(rows, name: "table"), added: 3)
        #expect(await desk.say(.other, in: try await desk.asks(F.camt(rows, name: "statement"), shared: 3, of: 3)))
        await desk.give(F.camt(rows, name: "again"))
        #expect(desk.imports.question == nil && desk.result(of: "again")?.already == 3)
        try await desk.leaveOut("statement")
        try await desk.leaveOut("again")
        #expect(await desk.say(.leaveOut, in: try await desk.asks(F.camt(rows, name: "third"), shared: 3, of: 3)))
        #expect(desk.result(of: "third")?.added == 0)
    }

    /// Two equal purchases on one day: the statement's account has one of them, the table's the other. A row its own account has
    /// takes no payment of the other one.
    @Test func equalPurchasesOnOneDayAreComparedOneToOne() async throws {
        let desk = try await OutsideDesk.open("EUR"), rows = Self.daily(1, 1...3), more = Self.daily(1, 5...6)
        try await desk.takes(F.camt(rows, name: "first"), added: 3)
        #expect(await desk.say(.other, in: try await desk.asks(F.bank(rows + more, name: "table"), shared: 3, of: 5)))
        #expect(await desk.say(.leaveOut, in: try await desk.asks(F.camt(rows + rows + more, name: "all"), shared: 5, of: 8)))
        #expect(desk.result(of: "all")?.added == 0 && desk.result(of: "all")?.already == 3)
    }

    /// What stays out isn't added, so nothing is said about its twins in another currency either.
    @Test func whatIsLeftOutHasNoTwins() async throws {
        let desk = try await OutsideDesk.open("EUR"), rows = Self.daily(1, 1...3)
        try await desk.takes(F.camt(Self.daily(1, 1...3, "Lumen Works", code: "USD"), name: "dollars"), added: 3)
        try await desk.takes(F.bank(rows, name: "table"), added: 3)
        #expect(await desk.say(.leaveOut, in: try await desk.asks(F.camt(rows, name: "euros"), shared: 3, of: 3)))
        #expect(desk.result(of: "euros")?.sameDayOtherCurrency == 0 && desk.result(of: "euros")?.leftOut.map(\.count) == [3])
    }

    /// Days the statement's account has are filled with the table's payments: once they are left out nothing speaks against the
    /// file, and it is stored without a second question.
    @Test func whatIsLeftOutDoesNotStopTheRest() async throws {
        let desk = try await OutsideDesk.open("EUR"), ends = Self.daily(1, 1...1) + Self.daily(1, 28...28)
        try await desk.takes(F.camt(ends, name: "ends"), added: 2)
        try await desk.takes(F.bank(Self.daily(1, 5...14), name: "table"), added: 10)
        let window = try await desk.asks(F.camt(Self.daily(1, 1...28).filter { ends.contains($0) || ("2026-01-05"..."2026-01-14").contains($0.day) }
            + Self.daily(2...2), name: "all"), shared: 10, of: 22)
        #expect(await desk.say(.leaveOut, in: window))
        #expect(desk.result(of: "all")?.added == 10 && desk.result(of: "all")?.already == 2)
    }

    /// A date read from another column: its new days are those of another account. That it is read wrongly comes first.
    @Test(arguments: [2, 4]) func aRowReadDifferentlyStopsFirst(count: Int) async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: [FitTable.layout()])
        let rows = (1...count).map { FitRow("2026-03-0\($0)", -1_000 - $0, "Quarz Shop \($0)", valued: "2026-03-1\($0)") }.in("EUR")
        let new = (1...3).map { FitRow("2026-04-0\($0)", -2_000 - $0, "Quarz Shop \($0)", valued: "2026-04-1\($0)") }.in("EUR")
        try await desk.takes(FitTable.file(rows, name: "table"), added: count)
        let turned = FitReading.valueDate
        try await desk.takes(F.camt((rows + new).map(turned.read), name: "statement"), added: count + 3)
        let before = try await desk.phone.export()
        var attempt = ImportAttempt(file: FitTable.file(rows + new, name: "again"), choice: ImportChoice(layout: turned.turned(FitTable.layout())))
        func question() async throws -> FileQuestion {
            guard case let .question(question) = try await desk.phone.answer(for: attempt, with: attempt.choice) else { throw EngineError.invalidAnswer("") }
            return question
        }
        let first = try await question()
        #expect(first.stop?.readDifferently?.rows.count == count && first.overlap == nil && first.content == nil)
        #expect(first.stop?.allowsImport == (count == 2))
        // They can be other payments: then the other account is asked about.
        attempt.choice.answers = ImportAnswers(differentPayments: first.stop?.readDifferently)
        let next = try await question()
        #expect((next.overlap?.rows.count ?? 0) == (count == 2 ? 5 : 0) && (next.stop == nil) == (count == 2))
        #expect(try await desk.phone.export() == before)
    }

    // MARK: the file is from that account

    /// The account has one payment of a day and amount, the file two from two shops: the shop it has is known, the other new.
    @Test func ofTwoAlikeTheOneWithTheNameIsKnown() async throws {
        let desk = try await OutsideDesk.open("EUR"), more = Self.daily(1, 1...3)
        let one = B("2026-01-09", -700, "Quarz Kiosk", "Purchase", "EUR"), two = B("2026-01-09", -700, "Tavrix", "Purchase", "EUR")
        try await desk.takes(F.bank(more + [one], name: "table"), added: 4)
        #expect(await desk.say(.sameAccount, in: try await desk.asks(F.camt([two, one] + more, name: "statement"), shared: 4, of: 5)))
        #expect(desk.result(of: "statement")?.added == 1)
        #expect(try await desk.payments().filter { $0.amountValue == -7 }.compactMap(\.counterparty).sorted() == ["Quarz Kiosk", "Tavrix"])
    }

    /// A fee without a name, and a shop the statement writes another way: the same day and amount are enough now.
    @Test func otherNamesAreTheSamePayments() async throws {
        let desk = try await OutsideDesk.open("EUR"), rows = Self.daily(1, 1...3)
        let table = rows + [B("2026-01-08", -90, "", "", "EUR"), B("2026-01-09", -4_210, "Quarz Garden", "Seeds", "EUR")]
        let statement = rows + [B("2026-01-08", -90, "Quarz Bank", "Account fee", "EUR"), B("2026-01-09", -4_210, "QG*BERLIN 0042", "Card 77", "EUR")]
        try await desk.takes(F.bank(table, name: "table"), added: 5)
        let window = try await desk.asks(F.camt(statement, name: "statement"), shared: 5, of: 5)
        #expect(window.overlap?.adds == 0 && window.overlap?.pairs.count == 3)
        #expect(await desk.say(.sameAccount, in: window))
        #expect(desk.result(of: "statement")?.added == 0 && desk.result(of: "statement")?.already == 5)
        try await desk.takes(F.camt(statement, name: "again"), added: 0, already: 5)
        #expect(try await desk.lines() == table.lines())
    }

    // MARK: pounds and dollars

    @Test(arguments: ["GBP", "USD"]) func aNewFormatOfTheSameAccount(home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: [F.layout()])
        try await desk.take(F.table(Self.daily(1...3, code: home), name: "old"), to: .new("Mine"))
        let window = try await desk.asks(F.bank(Self.daily(1...4, code: home), name: "new"), shared: 30, of: 40)
        #expect(window.account == nil)
        #expect(await desk.say(.sameAccount, in: window), "it needs no account besides")
        #expect(desk.result(of: "new")?.added == 10)
        #expect(try await desk.phone.ledger.accounts().map(\.name) == ["Mine"])
        #expect(try await desk.lines() == Self.daily(1...4, code: home).lines().map { $0 })
    }

    @Test(arguments: ["GBP", "USD"]) func afterNoTheAccountIsPicked(home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: [F.layout()]), rows = Self.daily(1...1, code: home)
        try await desk.take(F.table(rows, name: "old"), to: .new("Mine"))
        let window = try await desk.asks(F.bank(rows, name: "new"), shared: 10, of: 10), before = try await desk.phone.export()
        #expect(await desk.say(.other, in: window) == false)
        #expect(window.overlap == nil && window.account?.question.chosen == nil && !window.canConfirm)
        #expect(try await desk.phone.export() == before)
        await desk.pick(account: .new("Joint"), in: window)
        try await desk.yes(window)
        let joint = try await desk.account("Joint")
        #expect(try await desk.lines(in: joint) == rows.lines() && joint.hasPrefix("bank:"))
    }

    @Test(arguments: ["GBP", "USD"]) func aNewKindOnNewDaysIsAskedAbout(home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: [F.layout()])
        try await desk.take(F.table(Self.daily(1...1, code: home), name: "old"), to: .new("Mine"))
        await desk.give(F.bank(Self.daily(2...2, code: home), name: "new"))
        let window = try await desk.window()
        #expect(window.overlap == nil && window.account?.question.chosen == nil && !window.canConfirm)
        await desk.pick(account: .stored(try await desk.account("Mine")), in: window)
        #expect(window.canConfirm)
        try await desk.yes(window)
        // Its kind is known by now: that account is proposed.
        await desk.give(F.bank(Self.daily(3...3, code: home), name: "march"))
        #expect(try await desk.window().account?.question.name == "Mine")
    }

    /// An account with an id of its own keeps taking its table after the change to euros, without a word.
    @Test func anAccountOfItsOwnInEuros() async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout()]), rows = Self.daily(1...2)
        try await desk.take(F.table([B("2026-05-05", -1)], name: "first"), to: .new("One"))
        try await desk.take(F.table(rows, name: "second"), to: .new("Two"))
        try await desk.deleteImport(of: "first")
        let account = try await desk.account("Two")
        #expect(account.hasPrefix("acct:"))
        _ = try await desk.phone.setHomeCurrency(.euro)
        try await desk.takes(F.table(rows + Self.daily(3...3), name: "euros"), added: 10, already: 20)
        #expect(try await desk.lines(in: account) == Self.daily(1...3).lines())
    }

    // MARK: an answer and what happens meanwhile

    enum Meanwhile: CaseIterable { case more, elsewhere, gone, replaced, restored }

    /// Answered, and interrupted before it was stored. By then the other account, the file's own or the whole store is different.
    @Test(arguments: Meanwhile.allCases, [ImportAnswers.Overlap.Answer.sameAccount, .other])
    func anAnswerThatNoLongerHolds(_ meanwhile: Meanwhile, answer: ImportAnswers.Overlap.Answer) async throws {
        let desk = try await OutsideDesk.open("EUR")
        try await desk.takes(F.bank(Self.daily(1...1), name: "table"), added: 10)
        let statement = F.camt(Self.daily(1...2), name: "statement")
        let window = try await desk.asks(statement, shared: 10, of: 20), other = try #require(window.overlap).account
        desk.work.intercept[.importFiles] = { throw CancellationError() }
        #expect(await desk.say(answer, in: window))
        #expect(desk.imports.canRetry)
        switch meanwhile {
        case .more: _ = try await desk.phone.importFiles([F.bank(Self.daily(2...2), name: "february")])
        case .elsewhere:
            let had = try await desk.rowsHad(byAll: other)
            let choice = ImportChoice(answers: ImportAnswers(overlaps: [.init(account: other, payments: had, answer: .other)]))
            let attempt = try await desk.phone.confirming(ImportAttempt(file: statement, choice: choice))
            #expect(try await desk.phone.importFiles(attempts: [attempt]).first?.added == 20)
        case .gone: try await desk.deleteImport(of: "table")
        case .replaced: try await Self.replaceTable(in: desk)
        case .restored:
            let backup = try await desk.phone.export().encoded()
            try await desk.deleteImport(of: "table")
            try await desk.phone.restore(backup)
        }
        let before = try await desk.phone.export()
        await desk.retry()
        let again = try await desk.window()
        #expect(try await desk.phone.export() == before)
        #expect(again.whatChanged != nil)
        let shared = switch meanwhile { case .more: 20; case .replaced, .restored: 10; case .elsewhere, .gone: 0 }
        #expect((again.overlap?.rows.count ?? 0) == shared, "the question comes again, not only its result")
        #expect(again.canConfirm == (shared == 0))
    }

    /// The table's account is made anew from other payments of the same days and amounts.
    private static func replaceTable(in desk: OutsideDesk) async throws {
        try await desk.deleteImport(of: "table")
        #expect(try await desk.phone.importFiles([F.bank(daily(1, 1...10, "Lumen Works"), name: "other table")]).first?.added == 10)
    }

    /// What was to be left out is gone, and other payments are in its place: they are shown and asked about, not left out.
    @Test func otherPaymentsInTheSamePlace() async throws {
        let desk = try await OutsideDesk.open("EUR")
        try await desk.takes(F.bank(Self.daily(1...1), name: "table"), added: 10)
        try await desk.takes(F.camt(Self.daily(7...7), name: "july"), added: 10)
        let window = try await desk.asks(F.camt(Self.daily(1...2), name: "statement"), shared: 10, of: 20), account = window.overlap?.account
        desk.work.intercept[.importFiles] = { throw CancellationError() }
        #expect(await desk.say(.leaveOut, in: window))
        try await Self.replaceTable(in: desk)
        let before = try await desk.phone.export()
        await desk.retry()
        let again = try await desk.window()
        #expect(try await desk.phone.export() == before)
        #expect(again.overlap?.account == account && again.overlap?.rows.count == 10 && again.whatChanged != nil)
    }

    /// A payment of the file's own account came with another amount. The window says so before anything is stored, also after the
    /// answer about the other account.
    @Test(arguments: [ImportAnswers.Overlap.Answer.leaveOut, .other]) func whatIsKeptIsSaidBeforeTheYes(_ answer: ImportAnswers.Overlap.Answer) async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: [FitTable.layout(hasReference: true)])
        let shared = (1...3).map { FitRow("2026-04-0\($0)", -2_000 - $0, "Quarz Shop \($0)", reference: "Q-1\($0)") }.in("EUR")
        func table(_ cents: Int, _ more: [FitRow], _ name: String) -> ImportFile {
            FitTable.file([FitRow("2026-03-01", cents, "Tavrix", reference: "Q-01")].in("EUR") + more, hasReference: true, name: name)
        }
        try await desk.takes(table(-1_000, [], "table"), added: 1)
        try await desk.takes(F.camt(shared.map(\.booking).map { B($0.day, $0.cents, $0.shop, $0.text, "EUR") }, name: "statement"), added: 3)
        let window = try await desk.asks(table(-1_250, shared, "again"), shared: 3, of: 4), before = try await desk.phone.export()
        #expect(await desk.say(answer, in: window) == false)
        #expect(try await desk.phone.export() == before)
        #expect(window.canConfirm && window.question?.content?.changedAmount == 1)
        #expect(FileCheckWording.notes(try #require(window.question), language: .english) == [ImportWording.changedAmount(1, language: .english)])
        try await desk.yes(window)
        let result = try #require(desk.result(of: "again"))
        #expect(result.changedAmount == 1 && result.added == (answer == .other ? 3 : 0) && result.leftOut.map(\.count) == (answer == .other ? [] : [3]))
    }

    /// The same rows in dollars and in pounds are other payments, though a table without a number of its own gives them the same ids.
    @Test func anotherCurrencyIsNotThere() async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout()])
        try await desk.take(F.table(Self.daily(1...1, code: "USD"), name: "dollars"), to: .new("Dollars"))
        await desk.give(F.table(Self.daily(1...1, code: "GBP"), name: "pounds"))
        let window = try await desk.window()
        await desk.pick(account: .new("Pounds"), in: window)
        #expect(window.overlap == nil && window.canConfirm)
        try await desk.yes(window)
        #expect(try await desk.lines(in: desk.account("Pounds")) == Self.daily(1...1, code: "GBP").lines())
    }

    /// Accounts are told apart by their names, so a second one of a kind that isn't named gets a name of its own, also where no
    /// window shows it.
    @Test func noTwoAccountsHaveOneName() async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: [F.layout(), FitTable.layout()])
        try await desk.takes(F.table(Self.daily(1...1), name: "one"), added: 10)
        try await desk.takes(FitTable.file([FitRow("2026-05-05", -1_250, "Tavrix")].in("EUR"), name: "two"), added: 1)
        let names = try await desk.phone.ledger.accounts().map(\.name).sorted()
        #expect(names.count == 2 && names[1] == names[0] + " 2", "\(names)")
    }

    /// Nothing changed meanwhile: Retry stores what was answered, once, and says the same again when its reply was lost.
    @Test func anAnswerThatStillHolds() async throws {
        let desk = try await OutsideDesk.open("EUR")
        try await desk.takes(F.bank(Self.daily(1...2), name: "table"), added: 20)
        try await desk.takes(F.camt(Self.daily(3...3), name: "march"), added: 10)
        let statement = F.camt(Self.daily(2...4), name: "statement"), window = try await desk.asks(statement, shared: 10, of: 30)
        // The answer alone stores nothing: the Yes to what it does belongs to it.
        let overlap = try #require(window.overlap), before = try await desk.phone.export()
        let answers = ImportAnswers(overlaps: [.init(account: overlap.account, payments: overlap.payments, answer: .leaveOut)])
        let alone = try #require(try await desk.phone.importFiles(attempts: [ImportAttempt(file: statement, choice: ImportChoice(answers: answers))]).first)
        #expect(alone.asks && alone.question?.content?.answers == answers)
        #expect(try await desk.phone.export() == before)
        desk.work.intercept[.importFiles] = { throw CancellationError() }
        #expect(await desk.say(.leaveOut, in: window))
        await desk.retry()
        let result = try #require(desk.result(of: "statement")), id = try #require(result.attemptID)
        #expect(result.added == 10 && result.already == 10 && result.leftOut.map(\.count) == [10])
        let (record, counts) = try #require(try await desk.phone.ledger.recordedImport(id))
        #expect(counts.leftOut == result.leftOut && record.leftOutPayments == result.leftOut && counts.added == 10)
        #expect(try await desk.lines() == Self.daily(1...4).lines())
    }

    /// The payments that stayed out are named before the account that has them is deleted, and on the import's page after it.
    @Test func deletingWhatOthersLeftOut() async throws {
        let desk = try await OutsideDesk.open("EUR")
        try await desk.takes(F.bank(Self.daily(1...6), name: "table"), added: 60)
        try await desk.takes(F.camt(Self.daily(7...7), name: "july"), added: 10)
        #expect(await desk.say(.leaveOut, in: try await desk.asks(F.camt(Self.daily(1...7), name: "statement"), shared: 60, of: 70)))
        let table = try #require(try await desk.phone.ledger.importRecords().first { $0.fileName == "table" })
        let names = Dictionary(uniqueKeysWithValues: try await desk.phone.ledger.accounts().map { ($0.id, $0.name) })
        let other = try #require(names[table.account])
        let plan = try await desk.phone.deletionPlan(table.id)
        #expect(ImportPresentation.deletion(plan, earlier: false, language: .english).items.first
                == "60 payments were left out of “statement” because they are here. Import that file again afterwards.")
        let statement = try #require(try await desk.phone.ledger.importRecords().first { $0.fileName == "statement" })
        #expect(try await desk.phone.deletionPlan(statement.id).missedBy.isEmpty, "nobody left anything out for that one")
        try await desk.phone.deleteImport(table.id, plan: plan)
        let next = try await OutsideDesk.open(nil)
        try await next.phone.restore(try await desk.phone.export().encoded())
        let entry = try #require(try await next.phone.ledger.importList().first { $0.record.fileName == "statement" })
        #expect(ImportPresentation.facts(entry, language: .english).last?.value.hasSuffix("60 left out: they are in “\(other)”.") == true)
        // The file again brings them.
        await next.give(F.camt(Self.daily(1...7), name: "again"))
        #expect(next.result(of: "again")?.added == 60 && next.imports.question == nil)
    }

    /// Only an import with payments that files left out says so, not one with others from the same days. It names just these files
    /// and counts each payment once; the same after a restore, and when its account goes with it.
    @Test func onlyTheFilesThatLeftTheseOutAreNamed() async throws {
        let first = try await OutsideDesk.open("EUR"), late = Self.daily(3, 1...10, "Lumen Works", cents: 5_000)
        for (name, rows) in [("winter", Self.daily(1...2)), ("march", Self.daily(3...3))] {
            try await first.takes(F.bank(rows, name: name), added: rows.count)
        }
        // Other payments on days the account has: that asks first.
        await first.give(F.bank(late, name: "late"))
        try await first.yes(try await first.window())
        #expect(first.result(of: "late")?.added == 10)
        try await first.takes(F.camt(Self.daily(7...7), name: "july"), added: 10)
        #expect(await first.say(.leaveOut, in: try await first.asks(F.camt(Self.daily(1...3), name: "quarter"), shared: 30, of: 30)))
        #expect(await first.say(.leaveOut, in: try await first.asks(F.camt(Self.daily(3...4), name: "spring"), shared: 10, of: 20)))
        let restored = try await OutsideDesk.open(nil)
        try await restored.phone.restore(try await first.phone.export().encoded())

        let both = "10 payments were left out of “spring” and “quarter” because they are here. Import those files again afterwards."
        for desk in [first, restored] {
            func plan(_ name: String) async throws -> ImportDeletionPlan {
                try await desk.phone.deletionPlan(try #require(try await desk.phone.ledger.importRecords().first { $0.fileName == name }).id)
            }
            func said(_ name: String) async throws -> [String] {
                ImportPresentation.deletion(try await plan(name), earlier: false, language: .english).items.filter { $0.contains("left out") }
            }
            #expect(try await said("winter") == ["20 payments were left out of “quarter” because they are here. Import that file again afterwards."])
            #expect(try await said("march") == [both])
            for name in ["late", "july", "quarter", "spring"] { #expect(try await said(name).isEmpty, "\(name)") }
            for name in ["late", "winter"] { try await desk.deleteImport(of: name) }
            #expect(try await said("march") == [both], "the account's last import")
            try await desk.deleteImport(of: "march")
            #expect(try await desk.phone.ledger.accounts().map(\.id) == [Self.iban])
        }
    }

    /// Another import has them too, but is left out itself: they stop counting with this one, and it says so.
    @Test func whatStopsCountingIsSaidToo() async throws {
        let desk = try await OutsideDesk.open("EUR"), rows = Self.daily(1...1)
        try await desk.takes(F.bank(rows, name: "table"), added: 10)
        try await desk.takes(F.bank(rows, name: "once more"), added: 0, already: 10)
        try await desk.takes(F.camt(Self.daily(7...7), name: "july"), added: 10)
        #expect(await desk.say(.leaveOut, in: try await desk.asks(F.camt(rows, name: "statement"), shared: 10, of: 10)))
        #expect(try await Self.missed("table", in: desk) == [], "the other import still has them")
        try await desk.leaveOut("once more")
        #expect(try await Self.missed("table", in: desk)
                == ["10 payments were left out of “statement” because they are here. Import that file again afterwards."])
    }

    /// Files of one name are told apart by when they came in, also when only one of them left something out.
    @Test func filesOfOneNameAreToldApart() async throws {
        let desk = try await OutsideDesk.open("EUR")
        try await desk.takes(F.bank(Self.daily(1...1), name: "table"), added: 10)
        try await desk.takes(F.camt(Self.daily(7...7), name: "bank.xml"), added: 10)
        #expect(await desk.say(.leaveOut, in: try await desk.asks(F.camt(Self.daily(1...1), name: "bank.xml"), shared: 10, of: 10)))
        let records = try await desk.phone.ledger.importRecords(), statement = try #require(records.first { $0.leftOutPayments != nil })
        let name = ImportNames(records).title(statement, language: .english)
        #expect(try await Self.missed("table", in: desk)
                == ["10 payments were left out of “\(name)” because they are here. Import that file again afterwards."])
    }

    /// A payment that was left out turns out to be a copy: what is left out then is the payment that stays.
    @Test func aCopyThatWasLeftOut() async throws {
        let desk = try await OutsideDesk.open("EUR"), rows = Self.daily(1, 1...3)
        let one = B("2026-01-09", -700, "", "River card", "EUR"), two = B("2026-01-09", -700, "", "Novel order", "EUR")
        try await desk.takes(F.bank(rows + [one], name: "table"), added: 4)
        try await desk.takes(F.bank([two], name: "second"), added: 1)
        try await desk.takes(F.camt(Self.daily(7...7), name: "july"), added: 10)
        #expect(await desk.say(.leaveOut, in: try await desk.asks(F.camt(rows + [two], name: "statement"), shared: 4, of: 4)))
        func leftOut() async throws -> [String] { try await desk.record("statement").leftOutPayments?.flatMap(\.payments) ?? [] }
        let mark = try #require(try await desk.phone.ledger.importMarks().first), kept = try #require(mark.candidates.first).id
        let first = try await leftOut()
        try #require(first.contains(mark.id) && !first.contains(kept))
        try await desk.phone.answerImportMark(mark.id, keeping: kept, plan: try await desk.phone.mergePlan(mark.id, keeping: kept))
        let then = try await leftOut()
        #expect(then.count == 4 && then.contains(kept) && !then.contains(mark.id))
        try await desk.deleteImport(of: "table")
        #expect(try await Self.missed("second", in: desk)
                == ["1 payment was left out of “statement” because it is here. Import that file again afterwards."])
    }

    /// What deleting this import says about the files that left out its payments, in the names of the whole history.
    private static func missed(_ name: String, in desk: OutsideDesk) async throws -> [String] {
        let records = try await desk.phone.ledger.importRecords(), record = try #require(records.first { $0.fileName == name })
        return ImportPresentation.deletion(try await desk.phone.deletionPlan(record.id), earlier: false, names: ImportNames(records), language: .english)
            .items.filter { $0.contains("left out of") }
    }

    // MARK: the window

    /// A table nobody knows: how it reads is confirmed first, then the question, each with a No of its own.
    @Test func anUnknownTableIsReadFirst() async throws {
        let desk = try await OutsideDesk.open("EUR"), rows = Self.daily(1...1)
        try await desk.takes(F.camt(rows, name: "statement"), added: 10)
        await desk.give(F.unknown(rows + Self.daily(2...2), name: "unknown.csv"))
        let window = try await desk.window()
        #expect(window.canContinue && !window.canConfirm && window.overlap == nil && window.canSayNo && window.account == nil)
        window.goOn()
        #expect(window.overlap?.rows.count == 10 && !window.canSayNo && window.canGoBack)
        window.back()
        await window.settled()
        #expect(window.canContinue && window.canSayNo)
        window.goOn()
        #expect(await desk.say(.sameAccount, in: window))
        #expect(desk.result(of: "unknown.csv")?.added == 10)
        try await desk.takes(F.unknown(Self.daily(3...3), name: "next.csv"), added: 10)
        #expect(try await desk.phone.ledger.accounts().count == 1)
    }

    @Test func theColumnCheckLeadsThereToo() async throws {
        let desk = try await OutsideDesk.open("EUR"), rows = Self.daily(1...1)
        try await desk.takes(F.camt(rows, name: "statement"), added: 10)
        await desk.give(F.unknown(rows, name: "unknown.csv"))
        let window = try await desk.window()
        while window.step != .columns { window.no(); await window.settled() }
        let columns = try #require(window.columns)
        #expect(columns.canContinue && !columns.canImport)
        window.goOn(from: columns)
        #expect(window.overlap?.rows.count == 10)
        window.back()
        #expect(window.step == .columns)
        window.goOn(from: columns)
        #expect(await desk.say(.other, in: window))
        #expect(desk.result(of: "unknown.csv")?.added == 10)
        #expect(try await desk.phone.ledger.accounts().count == 2)
    }

    /// Of the payments both have, those with two names are shown first. Capitals and spaces make no other name.
    @Test func thePaymentsWithTwoNamesComeFirst() async throws {
        let desk = try await OutsideDesk.open("EUR"), rows = Self.daily(1, 1...3)
        let table = rows + [B("2026-01-08", -4_210, "Quarz Garden", "Seeds", "EUR")]
        let statement = rows.map { B($0.day, $0.cents, $0.shop.uppercased().replacingOccurrences(of: " ", with: "  "), "Card", "EUR") }
            + [B("2026-01-08", -4_210, "QG*BERLIN 0042", "Card 77", "EUR")]
        try await desk.takes(F.bank(table, name: "table"), added: 4)
        let window = try await desk.asks(F.camt(statement, name: "statement"), shared: 4, of: 4), overlap = try #require(window.overlap)
        let shown = OverlapWords(overlap, language: .english).payments
        #expect(shown.map(\.title) == ["QG*BERLIN 0042", "QUARZ KIOSK 1", "QUARZ KIOSK 2"], "\(shown.map(\.title))")
        // Where both have one name there is nothing to say under the day.
        #expect(shown.map(\.detail) == ["“Quarz Garden” in “\(overlap.name)”", nil, nil], "\(shown.map(\.detail))")
        #expect(shown.map(\.day) == [8, 1, 2])
        #expect(OverlapWords(overlap, language: .german).payments[0].detail == "„Quarz Garden“ in „\(overlap.name)“")
    }

    /// Two accounts have payments of one file: the second question says that it is one more.
    @Test func aSecondAccountHasSomeToo() async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: [F.layout()])
        try await desk.takes(F.bank(Self.daily(1...1), name: "one"), added: 10)
        try await desk.takes(F.table(Self.daily(2, 1...6), name: "two"), added: 6)
        let window = try await desk.asks(F.camt(Self.daily(1...3), name: "statement"), shared: 10, of: 30), first = window.asks
        #expect(window.overlap?.isAnother == false)
        #expect(await desk.say(.other, in: window) == false)
        let second = try #require(window.overlap)
        #expect(second.isAnother && second.rows.count == 6)
        #expect(OverlapWords(second, language: .english).found == "For 6 of these 30, “\(second.name)” also has a payment with the same day and amount.")
        #expect(OverlapWords(second, language: .german).found == "Zu 6 von diesen 30 hat auch „\(second.name)“ eine Buchung mit gleichem Tag und Betrag.")
        #expect(window.asks != first, "it is read from its beginning")
    }

    /// The question about stored payments names the account the file goes to. What stays out is counted in its line afterwards.
    @Test func theFilesAccountIsNamed() async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout()]), rows = Self.daily(1...2, code: "GBP")
        try await desk.take(F.table(Self.daily(1...1, code: "GBP"), name: "one"), to: .new("Mine"))
        try await desk.take(F.bank(Self.daily(2, 1...8, code: "GBP"), name: "two"), to: .new("Table"))
        try await desk.take(F.camt(Self.daily(3...3, code: "GBP"), name: "three"), to: .new("Statement"))
        // Without a number it can be another account's: the line has its Change, and no counts before the answer.
        let window = try await desk.asks(F.table(rows, name: "table"), shared: 8, of: 20)
        #expect(window.overlap?.goesTo == "Mine" && window.account?.text(language: .english) == "Account: Mine")
        #expect(await desk.say(.leaveOut, in: window) == false)
        #expect(window.account?.text(language: .english) == "Account: Mine · 2 new, 10 already there, 8 left out")
        #expect(window.account?.text(language: .german) == "Konto: Mine · 2 neu, 10 schon da, 8 weggelassen")
        try await desk.skip()
        // Its number says which: a line without Change.
        let numbered = try await desk.asks(F.camt(rows, name: "statement"), shared: 10, of: 20)
        let own = try #require(try await desk.phone.ledger.accounts().first { $0.id == Self.iban })
        #expect(numbered.account == nil && numbered.overlap?.goesTo == own.name)
    }

    /// Under a file that doesn't fit, the next suggestion is offered only while there is one; No leads on after the last one too.
    @Test func theNextSuggestion() async throws {
        let desk = try await OutsideDesk.open("EUR")
        await desk.give(FitTable.file([FitRow("2026-03-02", -1_250, "Quarz Cafe"), FitRow("2026-03-04", -700, "Quarz Kiosk")].map { $0.in("EUR") }, name: "short"))
        let window = try await desk.window()
        try #require(window.count > 1)
        for number in 1...window.count {
            #expect(window.number == number && window.canSayNo && window.hasNextSuggestion == (number < window.count))
            let asked = window.asks
            window.no()
            await window.settled()
            #expect(window.asks != asked, "it is read from its beginning")
        }
        #expect(window.step == .columns && !window.hasNextSuggestion)
    }

    @Test func theWords() {
        func overlap(_ beginsAccount: Bool, number: String? = nil) -> ImportOverlap {
            ImportOverlap(account: "bank:vr", name: "VR Bank", payments: Dictionary(uniqueKeysWithValues: (0..<60).map { ($0, "stored-\($0)") }), count: 240,
                          goesTo: beginsAccount ? nil : "Card", adds: 180, pairs: [], number: number)
        }
        let english = OverlapWords(overlap(true, number: F.iban), language: .english)
        #expect(english.found == "For 60 of these 240, “VR Bank” has a payment with the same day and amount.")
        #expect(english.number == "The file’s account number: \(F.iban)")
        #expect(english.question == "Is this file from the same account? Not only the same bank.")
        #expect(english.yesDoes == "Adds 180 to “VR Bank”. Later files like this go there too.")
        #expect(english.noDoes == "Imports 240 into another account. If it is the same one after all, 60 count twice.")
        let german = OverlapWords(overlap(true), language: .german)
        #expect(german.found == "Zu 60 von diesen 240 hat „VR Bank“ eine Buchung mit gleichem Tag und Betrag." && german.number == nil)
        #expect(german.question == "Ist diese Datei vom selben Konto? Nicht nur von derselben Bank.")
        #expect(german.yesDoes == "180 kommen zu „VR Bank“, spätere Dateien dieser Art auch.")
        #expect(german.noDoes == "240 kommen in ein anderes Konto. Ist es doch dasselbe, zählen 60 doppelt.")
        let stored = OverlapWords(overlap(false), language: .german)
        #expect(stored.question == "Sind es dieselben Buchungen?" && stored.yesDoes == nil && stored.noDoes == nil)
        #expect(stored.yes == "Ja, diese 60 weglassen" && stored.no == "Nein, auch importieren")
        #expect(OverlapWords(overlap(false), language: .english).yes == "Yes, leave these 60 out")
    }
}

private extension OutsideDesk {
    /// Gives a file that is stored without a window.
    func takes(_ file: ImportFile, added: Int, already: Int = 0, at place: SourceLocation = #_sourceLocation) async throws {
        await give(file)
        #expect(imports.question == nil, "\(file.name) asks", sourceLocation: place)
        let result = try #require(result(of: file.name), sourceLocation: place)
        #expect(result.added == added && result.already == already && result.leftOut.isEmpty,
                "\(file.name): \(result.added) new, \(result.already) there", sourceLocation: place)
    }

    /// Gives a file that asks about another account's payments. Nothing is written yet.
    func asks(_ file: ImportFile, shared: Int, of count: Int, at place: SourceLocation = #_sourceLocation) async throws -> FileCheckModel {
        let before = try await phone.export()
        await give(file)
        let window = try await window()
        #expect(window.overlap?.rows.count == shared && window.overlap?.count == count,
                "\(window.overlap?.rows.count ?? 0) of \(window.overlap?.count ?? 0)", sourceLocation: place)
        #expect(!window.canConfirm, sourceLocation: place)
        #expect(try await phone.export() == before, sourceLocation: place)
        return window
    }

    /// The person answers. Returns whether that was all.
    func say(_ answer: ImportAnswers.Overlap.Answer, in window: FileCheckModel) async -> Bool {
        let isDone = await window.says(answer)
        if isDone { await imports.pendingImportsFinished() }
        return isDone
    }
}
