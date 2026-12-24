import Foundation
import Testing
@testable import Aresium

/// Whose payments a file without an account number holds. Two accounts never lose a payment to each other, the file's own
/// number beats what was picked, and a new account exists only with its first payments. Every file and name is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportAccountsOutsideTests {
    private typealias T = HomeTest
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking
    private typealias U = UkUsFiles

    private static let fee = B("2026-03-02", -500, "Quarz Bank", "Monthly fee")

    // MARK: two accounts, one kind of table

    /// Two accounts with the same headings and the same fee on the same day, as two banks or one can have them. Each keeps all
    /// its payments, also when both files come again and later ones follow.
    @Test(arguments: ["GBP", "USD"], [false, true]) func twoAccountsWithTheSameHeadings(home: String, isBanksOwn: Bool) async throws {
        let desk = try await OutsideDesk.open(home, layouts: isBanksOwn ? [] : [F.layout()])
        func file(_ bookings: [B], _ name: String) -> ImportFile { isBanksOwn ? F.bank(bookings, name: name) : F.table(bookings, name: name) }
        let north = [Self.fee, B("2026-03-10", -1_200, "Tavrix", "Map")], south = [Self.fee, B("2026-03-11", -4_400, "Lumen Garden", "Seeds")]
        #expect(try await desk.take(file(north, "north"), to: .new("North")).added == 2)
        let second = try await desk.take(file(south, "south"), to: .new("South"))
        #expect(second.added == 2 && second.already == 0, "the other account's fee is another payment")
        let (one, two) = (try await desk.account("North"), try await desk.account("South"))
        #expect(one != two)
        let homes = try await desk.homes()

        for (again, bookings, account) in [("north again", north, one), ("south again", south, two)] {
            await desk.give(file(bookings, again))
            let window = try await desk.window()
            #expect(window.account?.question.chosen == nil && !window.canConfirm, "either could be meant")
            #expect(Set(window.account?.question.choices.map(\.id) ?? []) == [one, two])
            await desk.pick(account: .stored(account), in: window)
            #expect(window.question?.content?.newCount == 0 && window.question?.content?.alreadyCount == 2)
            try await desk.yes(window)
        }
        #expect(try await desk.homes() == homes)
        let april = [B("2026-04-02", -500, "Quarz Bank", "Monthly fee")]
        for account in [one, two] { #expect(try await desk.take(file(april, "april " + account), to: .stored(account)).added == 1) }
        #expect(try await desk.lines(in: one) == (north + april).lines())
        #expect(try await desk.lines(in: two) == (south + april).lines())
        #expect(try await desk.phone.ledger.accounts().count == 2)
    }

    /// The second account's file lies inside the first one's days and has none of its payments: no account is preselected, so a
    /// quick Yes can't put it into the wrong one.
    @Test(arguments: ["GBP", "USD"]) func aFileFullOfStrangersIsProposedNoAccount(home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: [F.layout()])
        try await desk.take(F.table([Self.fee, B("2026-03-30", -900)], name: "first"), to: .new("First"))
        await desk.give(F.table([B("2026-03-08", -120, "Tavrix"), B("2026-03-09", -130, "Tavrix")], name: "second"))
        let window = try await desk.window(), before = try await desk.phone.export()
        #expect(window.account?.question.chosen == nil && !window.canConfirm)
        #expect(await window.yes() == false)
        await desk.imports.pendingImportsFinished()
        #expect(try await desk.phone.export() == before && desk.imports.question != nil)
    }

    /// Change lists every account with the last day it has a payment.
    @Test func theListNamesEachAccountsLastDay() async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout()])
        try await desk.take(F.table([B("2026-03-30", -900), Self.fee], name: "a"), to: .new("Older"))
        try await desk.take(F.table([Self.fee, B("2026-05-01", -100)], name: "b"), to: .new("Newer"))
        try await desk.take(F.camt([B("2026-04-07", -300)], name: "c"))
        await desk.give(F.table([B("2026-06-01", -100)], name: "d"))
        let choices = try #require(try await desk.window().account?.question.choices)
        #expect(choices.first { $0.name == "Older" }?.lastDay == "2026-03-30")
        #expect(choices.first { $0.name == "Newer" }?.lastDay == "2026-05-01")
        #expect(choices.first { $0.id == "iban:" + F.iban }?.lastDay == "2026-04-07" && choices.count == 3)
    }

    // MARK: the file's own number

    /// The pick was made for the file, which turns out to name its account: that one gets the payments, and nothing is asked.
    @Test(arguments: [false, true]) func theNumberInTheFileWins(picksStored: Bool) async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout(), F.layout(hasNumber: true)])
        try await desk.take(F.table([Self.fee], name: "other"), to: .new("Other"))
        let other = try await desk.account("Other"), bookings = [Self.fee, B("2026-03-05", -250)]
        for (file, count) in [(F.table(bookings, number: F.iban, name: "table"), 2), (F.camt(bookings, name: "camt"), 0), (F.mt940(bookings, name: "mt940"), 0)] {
            let attempt = ImportAttempt(file: file, choice: ImportChoice(goesTo: picksStored ? .stored(other) : .new("Mine")))
            let saved = try #require(try await desk.phone.importFiles(attempts: [attempt]).first)
            #expect(saved.added == count && saved.accountID == "iban:" + F.iban, "\(file.name)")
        }
        #expect(try await desk.lines(in: other) == [Self.fee].lines())
        #expect(try await desk.lines(in: "iban:" + F.iban) == bookings.lines())
        #expect(try await desk.phone.ledger.accounts().count == 2, "no account was made for the pick")
    }

    // MARK: names

    /// A name is taken however it is written, whichever kind of account has it.
    @Test func aTakenNameIsRefused() async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open("GBP", layouts: [F.layout()])
            try await desk.take(U.file("paypal-gb.csv"))
            try await desk.take(F.table([Self.fee], name: "first"), to: .new("  Quarz Joint "))
            let paypal = try #require(try await desk.phone.ledger.accounts().first { $0.id == "paypal" }).name
            #expect(try await desk.phone.ledger.accounts().contains { $0.name == "Quarz Joint" }, "without the spaces around it")
            await desk.give(F.table([B("2026-05-02", -500)], name: "second"))
            let window = try await desk.window(), before = try await desk.phone.export()
            for name in ["Quarz Joint", "quarz joint", " QUARZ JOINT ", paypal, "", "   "] {
                window.changeAccount(to: .new(name))
                await window.settled()
                #expect(!window.canConfirm && window.account?.problem(language: .english) != nil, "“\(name)”")
                #expect(await window.yes() == false)
            }
            #expect(try await desk.phone.export() == before)
            await desk.pick(account: .new("Quarz Single"), in: window)
            try await desk.yes(window)
            #expect(try await desk.lines(in: desk.account("Quarz Single")) == ["2026-05-02 -5 GBP"])
        }
    }

    /// The name proposed for a new account is never one that is there.
    @Test func theProposedNameIsFree() async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout()])
        var names: Set<String> = []
        for index in 1...4 {
            await desk.give(F.table([B("2026-0\(index)-02", -500)], name: "\(index)"))
            let window = try await desk.window(), name = try #require(window.account?.question.newName)
            #expect(names.insert(name).inserted, "\(name) is taken")
            await desk.pick(account: .new(name), in: window)
            try await desk.yes(window)
        }
        #expect(Set(try await desk.phone.ledger.accounts().map(\.name)) == names)
    }

    // MARK: a file that isn't stored

    /// A new account is named for a file that pounds refuse: neither the account nor anything else of it stays.
    @Test(arguments: ["GBP", nil] as [String?]) func aRefusedFileLeavesNoAccount(home: String?) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(home), before = try await desk.phone.export()
            let broken = try U.changed("monzo.csv", [(",-18.20,GBP,", ",?,GBP,")])
            await desk.give(broken)
            let window = try await desk.window()
            await desk.pick(account: .new("Mine"), in: window)
            #expect(!window.canConfirm && window.problem != nil)
            #expect(await window.yes() == false)
            #expect(try await desk.phone.export() == before)
            try await desk.skip()
            #expect(try await desk.phone.export() == before && !desk.imports.canRetry && desk.imports.waitingCount == 0)
            // The name is free, and the whole file is stored.
            #expect(try await desk.take(U.file("monzo.csv"), to: .new("Mine")).added == 25)
            #expect(try await desk.phone.ledger.accounts().map(\.name) == ["Mine"])
        }
    }

    enum Stop: CaseIterable { case interrupted, notSaved }

    /// The import of a file for a new account breaks off, twice. Nothing of it is there until Retry, which makes the account
    /// once; the next file finds it.
    @Test(arguments: Stop.allCases, [nil, "GBP", "USD"] as [String?]) func retryMakesTheAccountOnce(_ stop: Stop, home: String?) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(home), before = try await desk.phone.export()
            let bookings = [Self.fee, B("2026-03-10", -1_200)]
            await desk.give(F.unknown(bookings, name: "first.csv"))
            let window = try await desk.window()
            await desk.pick(account: .new("Mine"), in: window)
            for isRetry in [false, true] {
                switch stop {
                case .interrupted: desk.work.intercept[.importFiles] = { throw CancellationError() }
                case .notSaved: await desk.phone.ledger.failNextSaveForTesting()
                }
                if isRetry { await desk.retry() } else { try await desk.yes(window) }
                #expect(try await desk.phone.export() == before)
                #expect(desk.imports.canRetry && desk.imports.waitingCount == 1 && desk.imports.question == nil)
            }
            await desk.retry()
            #expect(!desk.imports.canRetry && desk.imports.question == nil)
            #expect(try await desk.phone.ledger.accounts().map(\.name) == ["Mine"])
            #expect(try await desk.lines() == bookings.lines())
            await desk.retry()
            #expect(try await desk.lines() == bookings.lines(), "nothing waits any more")

            await desk.give(F.unknown(bookings + [B("2026-03-20", -75)], name: "second.csv"))
            let next = try await desk.window()
            #expect(next.account?.question.name == "Mine")
            try await desk.yes(next)
            #expect(try await desk.lines(in: desk.account("Mine")) == (bookings + [B("2026-03-20", -75)]).lines())
        }
    }

    /// While a file waits for Retry another one takes the name typed for it: Retry doesn't mix the two accounts.
    @Test func theNameIsTakenBeforeRetry() async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout()])
        await desk.give(F.table([Self.fee, B("2026-03-10", -1_200)], name: "first"))
        let window = try await desk.window()
        await desk.pick(account: .new("Mine"), in: window)
        desk.work.intercept[.importFiles] = { throw CancellationError() }
        try await desk.yes(window)
        #expect(desk.imports.canRetry)
        let other = ImportAttempt(file: F.table([Self.fee], name: "other"), choice: ImportChoice(goesTo: .new("Mine")))
        #expect(try await desk.phone.importFiles(attempts: [desk.phone.confirming(other)]).first?.added == 1)
        let before = try await desk.phone.export()
        await desk.retry()
        #expect(try await desk.phone.export() == before)
        let again = try await desk.window()
        #expect(!again.canConfirm)
        await desk.pick(account: .new("Mine too"), in: again)
        try await desk.yes(again)
        #expect(try await desk.lines(in: desk.account("Mine")) == [Self.fee].lines())
        #expect(try await desk.lines(in: desk.account("Mine too")) == [Self.fee, B("2026-03-10", -1_200)].lines())
    }

    // MARK: from euros to pounds and back

    /// Payments a euro store took without asking are found again after the change to pounds, and after the change back: the
    /// account of an old payment never changes, and an overlapping file adds only what is new.
    @Test(arguments: [false, true]) func anOldEuroStoreKeepsItsAccount(isBanksOwn: Bool) async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: isBanksOwn ? [] : [F.layout()])
        func file(_ bookings: [B], _ name: String) -> ImportFile { isBanksOwn ? F.bank(bookings, name: name) : F.table(bookings, name: name) }
        let march = [B("2026-03-02", -500, "Quarz Bank", "Fee", "EUR"), B("2026-03-20", -1_200, "Tavrix", "Map", "EUR")]
        let april = B("2026-04-01", -300, "Tavrix", "Pen", "EUR"), may = B("2026-05-01", -400, "Tavrix", "Ink", "EUR")
        await desk.give(file(march, "march"))
        #expect(desk.imports.question == nil, "euros ask nothing")
        let homes = try await desk.homes(), account = try #require(homes.values.first)

        _ = try await desk.phone.setHomeCurrency(T.pounds)
        #expect(try await desk.take(file(march + [april], "april")).added == 1)
        _ = try await desk.phone.setHomeCurrency(.euro)
        #expect(try await desk.take(file([april, may], "may")).added == 1)
        #expect(try await desk.lines(in: account) == (march + [april, may]).lines())
        let now = try await desk.homes()
        #expect(homes.allSatisfy { now[$0.key] == $0.value } && Set(now.values) == [account])
    }

    /// An account named under pounds takes its table under euros too, or its payments would all count twice in another one.
    @Test func aMadeAccountIsFoundAgainInEuros() async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout()])
        let bookings = [B("2026-03-02", -500, "Quarz Bank", "Fee", "EUR"), B("2026-03-20", -1_200, "Tavrix", "Map", "EUR")]
        try await desk.take(F.table(bookings, name: "pounds"), to: .new("Mine"))
        _ = try await desk.phone.setHomeCurrency(.euro)
        await desk.give(F.table(bookings, name: "euros"))
        #expect(desk.imports.question == nil && desk.result(of: "euros")?.already == 2)
        #expect(desk.result(of: "euros")?.account == "Mine")
        #expect(try await desk.lines() == bookings.lines())
    }

    /// A backup keeps the accounts: after it is restored the next file is proposed the same one, and adds nothing twice.
    @Test func aRestoredStoreKnowsItsAccounts() async throws {
        let old = try await OutsideDesk.open("GBP"), new = try await OutsideDesk.open(nil)
        let bookings = [Self.fee, B("2026-03-10", -1_200)]
        try await old.take(F.unknown(bookings), to: .new("Mine"))
        try await new.phone.restore(try await old.phone.export().encoded())
        #expect(try await new.homes() == old.homes())
        await new.give(F.unknown(bookings + [B("2026-04-10", -900)]))
        let window = try await new.window()
        #expect(window.account?.question.name == "Mine")
        try await new.yes(window)
        #expect(try await new.lines(in: old.account("Mine")) == (bookings + [B("2026-04-10", -900)]).lines())
    }
}
