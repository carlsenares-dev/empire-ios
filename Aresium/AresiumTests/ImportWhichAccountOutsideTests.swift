import Foundation
import Testing
@testable import Aresium

/// Which account a file goes to: the one that took a file of its kind, by its number, its bank or its columns; the person says it where
/// several did. No file lands in an account of another bank without a word, and an account keeps its name. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportWhichAccountOutsideTests {
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    private static let number = "iban:" + F.iban

    private static func month(_ month: Int, _ days: ClosedRange<Int>, _ code: String = "EUR", shop: String = "Quarz Shop") -> [B] {
        days.map { B(String(format: "2026-%02d-%02d", month, $0), -(month * 1_000 + $0 * 10), "\(shop) \($0)", "Purchase", code) }
    }

    // MARK: several accounts took one kind

    nonisolated enum Table: CaseIterable { case banksOwn, learnt, bare }
    private static func table(_ table: Table, _ bookings: [B], name: String) -> ImportFile {
        switch table {
        case .banksOwn: F.bank(bookings, name: name)
        case .learnt: F.table(bookings, name: name)
        case .bare: Build47Store.bare(bookings, name: name)
        }
    }

    /// Two people's accounts at one bank, whose tables show no number: from the second file of January on, each file asks which one it is
    /// from, in euros too, with nothing chosen. What is picked holds for that file, and nothing goes to the other one.
    @Test(arguments: Table.allCases, ["EUR", "GBP", "USD"]) func oneTableAndTwoAccounts(_ kind: Table, home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: [F.layout(), Build47Store.bareLayout])
        var stored = ["One": [B](), "Two": []], ids: [String: String] = [:]
        for month in 1...4 {
            for (name, cents) in [("One", 0), ("Two", -70_000)] {
                // Besides their own payments both have the same fee on the same day.
                let fee = B(String(format: "2026-%02d-20", month), -500, "Quarz Bank", "Fee", home)
                let rows = Self.month(month, 1...9, home, shop: name).map { B($0.day, $0.cents + cents, $0.shop, $0.text, home) } + [fee]
                await desk.give(Self.table(kind, rows, name: "\(name) \(month)"))
                if month == 1 && name == "One" {
                    if desk.imports.question != nil {
                        let window = try await desk.window()
                        await desk.pick(rows: home, account: .new(name), in: window)
                        try await desk.yes(window)
                    }
                } else {
                    let window = try await desk.window()
                    if month == 1 {
                        #expect(window.stop?.knownDays != nil || window.account?.question.chosen == nil, "most of it is new on the first one's days")
                    } else {
                        #expect(window.account?.question.chosen == nil && !window.canConfirm, "\(name) \(month): nobody can know it")
                        #expect(await window.yes() == false)
                    }
                    await desk.puts(into: ids[name].map(AccountPick.stored) ?? .new(name), rows: home, in: window)
                    #expect(window.question?.content?.newCount == 10, "\(name) \(month)")
                    try await desk.yes(window)
                }
                let result = try #require(desk.result(of: "\(name) \(month)"))
                #expect(result.added == 10 && result.already == 0, "\(name) \(month)")
                #expect(ids[name] == nil || ids[name] == result.accountID)
                ids[name] = result.accountID
                stored[name, default: []] += rows
            }
        }
        #expect(Set(ids.values).count == 2)
        for (name, id) in ids { #expect(try await desk.lines(in: id) == stored[name]?.lines(), "\(name)") }
    }

    /// Only the second account gets a made-up id, as the first one has the table's.
    @Test(arguments: ["EUR", "GBP"]) func aNewAccountHasItsKindAsItsId(home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: [F.layout()])
        let first = try await desk.take(F.table(Self.month(1, 1...9, home), name: "first"), to: .new("First"))
        let kind = try await desk.record("first").fileAccount
        #expect(kind == first.accountID && kind?.hasPrefix("layout:") == true)
        await desk.give(F.table(Self.month(1, 1...9, home, shop: "Tavrix Shop").map { B($0.day, $0.cents - 9, $0.shop, $0.text, home) }, name: "second"))
        let window = try await desk.window()
        await desk.puts(into: .new("Second"), in: window)
        try await desk.yes(window)
        let second = try #require(desk.result(of: "second")?.accountID)
        #expect(second.hasPrefix("acct:"))
        #expect(try await desk.record("second").fileAccount == kind, "its file is of the same kind")
        // A statement has a number of its own, whatever is made up.
        #expect(try await desk.take(F.camt(Self.month(5, 1...3, home), name: "statement")).accountID == Self.number)
    }

    // MARK: several kinds in one account

    /// The account of a table took the statement too, and then a table with other columns: from then on files of each kind go there, on days
    /// nobody has yet and without a question. In pounds the tables show the line, with that account chosen.
    @Test(arguments: ["EUR", "GBP", "USD"]) func threeKindsInOneAccount(home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: [F.layout()]), march = Self.month(3, 1...8, home)
        let mine = try #require(try await desk.take(F.bank(march, name: "bank"), to: .new("Holiday pot")).accountID)
        var all = march
        for (file, found) in [(F.camt(march + Self.month(4, 1...3, home), name: "camt"), 8), (F.table(march + Self.month(4, 1...5, home), name: "table"), 11)] {
            #expect(try await desk.givesTruly(file, [mine]).asked == [.sameAccount(mine, found: found)], "\(file.name)")
        }
        all += Self.month(4, 1...5, home)
        let builders: [(String, ([B], String) -> ImportFile)] = [
            ("bank", { F.bank($0, name: $1) }), ("camt", { F.camt($0, name: $1) }), ("table", { F.table($0, name: $1) }),
            ("mt940", { F.mt940($0, code: home, name: $1) }), ("numbered bank", { F.bank($0, number: F.iban, name: $1) }),
        ]
        for (index, (name, file)) in builders.enumerated() {
            let rows = Self.month(6 + index, 1...6, home), needsLine = home != "EUR" && (name == "bank" || name == "table")
            await desk.give(file(rows, name + " later"))
            #expect((desk.imports.question != nil) == needsLine, "\(name)")
            if desk.imports.question != nil {
                let window = try await desk.window()
                #expect(window.overlap == nil && window.account?.question.chosen == .stored(mine), "\(name)")
                try await desk.yes(window)
            }
            #expect(desk.result(of: name + " later")?.accountID == mine, "\(name)")
            all += rows
        }
        #expect(try await desk.lines() == all.lines())
        let accounts = try await desk.phone.ledger.accounts()
        #expect(accounts.map(\.id) == [mine])
        if home != "EUR" { #expect(accounts.first?.name == "Holiday pot", "the statement doesn't rename it") }
    }

    // MARK: two banks, one table

    /// The table of Postbank and of Deutsche Bank, which name themselves above it.
    private static func german(_ bank: String, _ bookings: [B], name: String) -> ImportFile {
        func cents(_ booking: B) -> String { booking.amount.replacingOccurrences(of: ".", with: ",") }
        let rows = bookings.map { booking in
            let (out, back) = booking.cents < 0 ? (cents(booking), "") : ("", cents(booking))
            return "\(booking.germanDay);\(booking.germanDay);Karte;\(booking.shop);\(booking.text);;;;;;;\(cents(booking));;;;\(out);\(back);\(booking.code ?? "EUR")"
        }
        let columns = ["Buchungstag", "Wert", "Umsatzart", "Begünstigter / Auftraggeber", "Verwendungszweck", "IBAN / Kontonummer", "BIC",
                       "Kundenreferenz", "Mandatsreferenz", "Gläubiger ID", "Fremde Gebühren", "Betrag", "Abweichender Empfänger",
                       "Anzahl der Aufträge", "Anzahl der Schecks", "Soll", "Haben", "Währung"]
        let head = ["Umsätze", "Konto;Filial-/Kontonummer;Währung", "\(bank) Giro;;EUR", "", columns.joined(separator: ";")]
        return ImportFile(name: name, data: Data(((head + rows).joined(separator: "\n") + "\n").utf8))
    }

    /// Each bank's files go to its own account, though the columns are the same; and so does a file whose columns the person changed, or it
    /// asks: it never goes to the other bank's account unseen.
    @Test func twoBanksWithOneTable() async throws {
        let desk = try await OutsideDesk.open("EUR"), january = Self.month(1, 1...8)
        let other = Self.month(1, 1...8, shop: "Tavrix Shop").map { B($0.day, $0.cents - 7, $0.shop, $0.text, "EUR") }
        #expect(try await desk.givesTruly(Self.german("Postbank", january, name: "post 1"), []).asked == [])
        let post = try #require(desk.result(of: "post 1")?.accountID)
        #expect(try await desk.givesTruly(Self.german("Deutsche Bank", other, name: "deutsche 1"), []).asked == [])
        let deutsche = try #require(desk.result(of: "deutsche 1")?.accountID)
        #expect(post != deutsche)
        @MainActor func rows(_ bank: String, _ month: Int) -> [B] {
            Self.month(month, 1...5, shop: bank).map { B($0.day, $0.cents - bank.count, $0.shop, $0.text, "EUR") }
        }
        for (bank, id) in [("Postbank", post), ("Deutsche Bank", deutsche)] {
            #expect(try await desk.givesTruly(Self.german(bank, rows(bank, 2), name: bank + " 2"), [id]).asked == [])
            #expect(desk.result(of: bank + " 2")?.accountID == id)
        }
        // The columns changed: shop and text the other way round.
        for (bank, id) in [("Deutsche Bank", deutsche), ("Postbank", post)] {
            let file = Self.german(bank, rows(bank, 5), name: bank + " 5")
            let read = try await desk.phone.engine.readBankFile(file.data, layouts: [], options: ReadBasis().options())
            var layout = try #require(read.layout)
            (layout.columns.counterparty, layout.columns.text, layout.profile, layout.name) = (layout.columns.text, layout.columns.counterparty, nil, nil)
            let attempt = ImportAttempt(file: file, choice: ImportChoice(layout: layout, account: AccountKey.account(for: read)))
            let first = try #require(try await desk.phone.importFiles(attempts: [attempt]).first)
            if first.asks {
                let goes = first.question?.content?.account
                #expect(goes == nil && first.question?.account != nil || goes == id, "\(bank): \(goes ?? "no account")")
            } else {
                #expect(first.accountID == id, "\(bank): not a word")
            }
        }
    }

    // MARK: columns changed in the window

    /// Files of a bank the app knows were read by its own columns; from now on the person reads them by others, with shop and text the other way
    /// round. An overlapping file stays in the bank's account, and so do the next ones, on days nobody has yet.
    @Test(arguments: ["EUR", "GBP"]) func changedColumnsKeepTheAccount(home: String) async throws {
        let desk = try await OutsideDesk.open(home), march = Self.month(3, 1...12, home)
        let mine = try #require(try await desk.take(Self.german("Deutsche Bank", Array(march.prefix(8)), name: "first"), to: .new("Mine")).accountID)
        let file = Self.german("Deutsche Bank", march, name: "march"), read = try await desk.phone.engine.readBankFile(file.data, layouts: [], options: ReadBasis().options())
        var layout = try #require(read.layout)
        (layout.columns.counterparty, layout.columns.text, layout.profile, layout.name) = (layout.columns.text, layout.columns.counterparty, nil, nil)
        let attempt = ImportAttempt(file: file, choice: ImportChoice(layout: layout, account: AccountKey.account(for: read)))
        guard case let .question(question) = try await desk.phone.answer(for: attempt, with: attempt.choice) else { Issue.record("no question"); return }
        #expect(question.overlap == nil && question.stop == nil && question.content?.account == mine, "\(home)")
        let result = try #require(try await desk.phone.importFiles(attempts: [desk.phone.confirming(attempt)]).first)
        #expect(result.accountID == mine && result.added == 4 && result.already == 8, "\(home)")

        for month in 5...6 {
            let later = try await desk.givesTruly(Self.german("Deutsche Bank", Self.month(month, 1...6, home), name: "later \(month)"), [mine])
            #expect(later.asked == (home == "EUR" ? [] : [.yes]) && later.result.accountID == mine, "\(home) \(month)")
        }
        #expect(try await desk.phone.ledger.accounts().map(\.id) == [mine])
        #expect(try await desk.lines() == (march + Self.month(5, 1...6, home) + Self.month(6, 1...6, home)).lines())
        // Its statement is asked about once and then belongs there too.
        #expect(try await desk.givesTruly(F.camt(march, name: "statement"), [mine]).asked == [.sameAccount(mine, found: 12)])
        #expect(try await desk.givesTruly(F.camt(Self.month(8, 1...4, home), name: "august"), [mine]).asked == [])
    }

    // MARK: tables without headings

    /// A table without headings is known by its number of columns: the next month goes to its account, and one with more columns to
    /// another. In the store of an older version all of them shared one id.
    @Test(arguments: [false, true]) func tablesWithoutHeadings(isOldStore: Bool) async throws {
        let five = CsvLayout(separator: ";", header: [], columnCount: 5, dateFormat: "YYYY-MM-DD", numberFormat: "en",
                             columns: .init(date: 0, amount: 4, counterparty: [1], text: [2]))
        func wide(_ rows: [B], _ name: String) -> ImportFile {
            ImportFile(name: name, data: F.data(rows.map { [$0.day, $0.shop, $0.text, "x", $0.amount] }))
        }
        let january = isOldStore ? Build47Store.Bank.bare.bookings(1...1) : Self.month(1, 1...6), desk: OutsideDesk
        if isOldStore {
            desk = OutsideDesk(try await PhoneTest.backend(storage: try await Build47Store.opened()))
        } else {
            desk = try await OutsideDesk.open("EUR", layouts: [Build47Store.bareLayout])
            try await desk.take(Build47Store.bare(january, name: "narrow 1"))
        }
        try await desk.phone.saveLayout(five)
        let day = january[0].day, narrow = try #require(try await desk.payments().first { $0.bookingDate.hasPrefix(day) && $0.counterparty == january[0].shop }).account
        #expect(try await desk.givesTruly(Build47Store.bare(Self.month(2, 1...6), name: "narrow 2"), [narrow]).result.accountID == narrow)
        let first = try await desk.givesTruly(wide(Self.month(2, 10...15, shop: "Tavrix Shop"), "wide 2"), [], name: "Wide")
        let id = try #require(first.result.accountID)
        #expect(id != narrow)
        for month in 3...4 {
            #expect(try await desk.givesTruly(Build47Store.bare(Self.month(month, 1...6), name: "narrow \(month)"), [narrow]).result.accountID == narrow)
            #expect(try await desk.givesTruly(wide(Self.month(month, 10...15, shop: "Tavrix Shop"), "wide \(month)"), [id]).result.accountID == id)
        }
        #expect(try await desk.lines(in: id) == [2, 3, 4].flatMap { Self.month($0, 10...15, shop: "Tavrix Shop") }.lines())
        #expect(try await desk.lines(in: narrow) == (january + [2, 3, 4].flatMap { Self.month($0, 1...6) }).lines())
    }

    // MARK: an account that is gone

    /// The account is deleted with its only import. The next file of its kind begins it again, without a question in euros if the
    /// bank is known. Columns the person confirmed went with the import, so a file of theirs asks how it looks.
    @Test(arguments: Table.allCases, ["EUR", "GBP"]) func theAccountWasDeleted(_ kind: Table, home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: [F.layout(), Build47Store.bareLayout])
        try await desk.take(Self.table(kind, Self.month(3, 1...6, home), name: "first"), rows: home, to: .new("Mine"))
        try await desk.deleteImport(of: "first")
        #expect(try await desk.phone.ledger.accounts().isEmpty)
        let window = try await desk.opens(Self.table(kind, Self.month(3, 1...9, home), name: "again"))
        #expect(window == nil || home != "EUR" || kind != .banksOwn)
        if let window {
            await desk.pick(rows: home, account: .new("Mine"), in: window)
            #expect(window.question?.content?.newCount == 9)
            try await desk.yes(window)
        }
        #expect(try await desk.lines() == Self.month(3, 1...9, home).lines())
        #expect(try await desk.phone.ledger.accounts().count == 1)
    }

    /// The account took a table and a statement. Whichever import is deleted, nothing of the other one is lost, and the same file again
    /// puts everything back once.
    @Test(arguments: ["table", "statement"], ["EUR", "GBP"]) func oneOfTwoKindsWasDeleted(name: String, home: String) async throws {
        let march = Self.month(3, 1...9, home), april = Self.month(4, 1...9, home), desk = try await OutsideDesk.open(home)
        let table = F.bank(march, name: "table"), statement = F.camt(march.suffix(5) + april, name: "statement")
        let mine = try #require(try await desk.take(table, to: .new("Mine")).accountID)
        #expect(try await desk.givesTruly(statement, [mine]).asked == [.sameAccount(mine, found: 5)])
        #expect(try await desk.lines() == (march + april).lines())
        try await desk.deleteImport(of: name)
        #expect(try await desk.lines() == (name == "table" ? march.suffix(5) + april : march).lines())

        let accounts = Set(try await desk.phone.ledger.accounts().map(\.id))
        let again = try await desk.givesTruly(ImportFile(name: "again", data: (name == "table" ? table : statement).data), accounts)
        #expect(again.asked.count { $0 != .yes } <= 1)
        #expect(again.result.accountID == mine, "\(again.asked)")
        #expect(try await desk.lines() == (march + april).lines())
        #expect(try await desk.phone.ledger.accounts().count == 1)
    }

    // MARK: every home currency

    /// The first tables of an account, and then its statement, in every currency a store can add up in: only pounds and dollars show the
    /// account's line for a table, and all of them ask about the statement.
    @Test func everyHomeCurrency() async throws {
        for home in HomeCurrency.all.map(\.code) {
            let desk = try await OutsideDesk.open(home, layouts: [F.layout()]), hasLine = home == "GBP" || home == "USD"
            let rows = (1...6).map { B("2026-03-0\($0)", -100 * $0, "Quarz Shop \($0)", "Purchase", home) }
            let march = try await desk.opens(F.table(rows, name: "march"))
            #expect((march != nil) == hasLine, "\(home)")
            if let march {
                // With no bank account there is nothing to choose between.
                #expect(march.account != nil && march.canConfirm, "\(home)")
                try await desk.yes(march)
            }
            let mine = try #require(desk.result(of: "march")?.accountID)
            let april = try await desk.givesTruly(F.table([rows[5], B("2026-04-04", -900, "Tavrix", "Map", home)], name: "april"), [mine])
            #expect(april.asked == (hasLine ? [.yes] : []) && april.result.added == 1, "\(home)")
            let statement = try await desk.givesTruly(F.camt(rows, name: "statement"), [mine])
            #expect(statement.asked == [.sameAccount(mine, found: 6)] && statement.result.added == 0, "\(home)")
        }
    }

    /// The store adds up in one currency and the accounts are in the other: they are compared all the same, and the payments are found
    /// after the store changes to their currency.
    @Test(arguments: [["EUR", "GBP"], ["GBP", "EUR"], ["USD", "GBP"], ["EUR", "USD"]]) func accountsInAnotherCurrency(codes: [String]) async throws {
        let (home, code) = (codes[0], codes[1]), march = Self.month(3, 1...8, code), april = Self.month(4, 1...4, code)
        for changes in [false, true] {
            let desk = try await OutsideDesk.open(home)
            let mine = try #require(try await desk.take(F.bank(march, name: "march"), to: .new("Mine")).accountID)
            if changes { _ = try await desk.phone.setHomeCurrency(try #require(HomeCurrency(code))) }
            #expect(try await desk.givesTruly(F.camt(march.suffix(4) + april, name: "statement"), [mine]).asked == [.sameAccount(mine, found: 4)])
            let later = try await desk.givesTruly(F.bank(april + Self.month(5, 1...3, code), name: "may"), [mine])
            let hasLine = (changes ? code : home) != "EUR"
            #expect(later.asked == (hasLine ? [.yes] : []) && later.result.already == 4)
            #expect(try await desk.lines(in: mine) == (march + april + Self.month(5, 1...3, code)).lines())
        }
    }

    /// In pounds a table of a kind nobody has seen isn't proposed an account once there is one, and picking the stored one for it brings the
    /// question about its payments only where another account has them.
    @Test func aNewKindInPounds() async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout()])
        let first = try #require(try await desk.take(F.bank(Self.month(1, 1...6, "GBP"), name: "first"), to: .new("First")).accountID)
        let window = try #require(try await desk.opens(F.table(Self.month(3, 1...6, "GBP"), name: "second")))
        #expect(window.overlap == nil && window.account?.question.chosen == nil && !window.canConfirm)
        await desk.pick(account: .stored(first), in: window)
        try await desk.yes(window)
        #expect(try await desk.givesTruly(F.table(Self.month(5, 1...6, "GBP"), name: "third"), [first]).asked == [.yes], "from then on it is known")
        #expect(try await desk.lines(in: first) == [1, 3, 5].flatMap { Self.month($0, 1...6, "GBP") }.lines())
    }

    /// "No, another account", and then the account it asked about is picked all the same: nothing of it is there twice without a word.
    @Test(arguments: [false, true]) func pickedAfterANo(isSpelledAnotherWay: Bool) async throws {
        let march = Self.month(3, 1...8, "GBP"), desk = try await OutsideDesk.open("GBP")
        let written = isSpelledAnotherWay ? march.map { B($0.day, $0.cents, "QZ*\($0.shop.uppercased()) 4711", "Card", "GBP") } : march
        let mine = try #require(try await desk.take(F.camt(written, name: "march")).accountID)
        let window = try #require(try await desk.opens(F.bank(march + Self.month(4, 1...2, "GBP"), name: "table")))
        #expect(await window.says(.other) == false)
        await desk.puts(into: .stored(mine), in: window)
        try await desk.answersTruly([mine])
        let marks = try await desk.phone.ledger.importMarks().count, result = try #require(desk.result(of: "table"))
        #expect(result.already + marks == 8 && result.added - marks == 2, "said to be there or to be checked")
        _ = try await desk.checksTruly { _ in 1 }
        #expect(try await desk.countedLines() == (march + Self.month(4, 1...2, "GBP")).lines())
    }

    /// The name the person gave an account is the one the question, the result and the import's page use.
    @Test func theAccountsOwnName() async throws {
        let desk = try await OutsideDesk.open("GBP"), march = Self.month(3, 1...6, "GBP")
        let mine = try #require(try await desk.take(F.bank(march, name: "table"), to: .new("Holiday pot")).accountID)
        #expect(try await desk.take(F.camt(Self.month(1, 1...3, "GBP"), name: "january")).added == 3)
        let window = try #require(try await desk.opens(F.camt(march, name: "march")))
        let overlap = try #require(window.overlap)
        #expect(overlap.account == mine && overlap.name == "Holiday pot" && !overlap.beginsAccount)
        for language in [AppLanguage.english, .german] {
            #expect(OverlapWords(overlap, language: language).found.contains("Holiday pot"))
        }
        #expect(await window.says(.leaveOut))
        await desk.imports.pendingImportsFinished()
        let left = try #require(desk.result(of: "march")).leftOut, theirs = try await desk.payments().filter { $0.account == mine }.map(\.id)
        #expect(left.map(\.name) == ["Holiday pot"] && left.map(\.account) == [mine] && left.first?.payments.sorted() == theirs.sorted())
        #expect(try await desk.record("march").leftOutPayments == left)
        #expect(try await desk.countedLines() == (march + Self.month(1, 1...3, "GBP")).lines())
    }
}
