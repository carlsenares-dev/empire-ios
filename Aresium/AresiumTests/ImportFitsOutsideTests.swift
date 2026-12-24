import Foundation
import Testing
@testable import Aresium

/// Files that fit what their account has: a longer period, a gap filled later, late bookings, the same file in another shape. They
/// are stored without a stop, in euros without any window, and every payment is there once. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportFitsOutsideTests {
    private typealias T = HomeTest
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    nonisolated enum Kind: CaseIterable { case table, numbered, bank, camt }

    private static func file(_ kind: Kind, _ bookings: [B], name: String) -> ImportFile {
        switch kind {
        case .table: F.table(bookings, name: name)
        case .numbered: F.table(bookings, number: F.iban, name: name)
        case .bank: F.bank(bookings, name: name)
        case .camt: F.camt(bookings, name: name)
        }
    }
    private static func open(_ home: String) async throws -> OutsideDesk {
        try await OutsideDesk.open(home, layouts: [F.layout(), F.layout(hasNumber: true)])
    }

    /// One payment on each of these days, each with an amount of its own.
    private static func month(_ month: Int, _ days: ClosedRange<Int>, _ code: String, shop: String = "Quarz Shop") -> [B] {
        days.map { B(String(format: "2026-%02d-%02d", month, $0), -(month * 1_000 + $0), "\(shop) \($0)", "Purchase", code) }
    }

    // MARK: days that grow

    @Test(arguments: Kind.allCases, ["EUR", "GBP"]) func aLongerPeriod(_ kind: Kind, home: String) async throws {
        let desk = try await Self.open(home), march = Self.month(3, 1...20, home), all = Self.month(2, 10...28, home) + march + Self.month(4, 1...12, home)
        try await desk.fits(Self.file(kind, march, name: "march"), added: 20, to: .new("Mine"))
        try await desk.fits(Self.file(kind, all, name: "longer"), added: 31, already: 20, late: 0)
        try await desk.fits(Self.file(kind, Array(all.suffix(8)), name: "inside"), added: 0, already: 8, late: 0)
        #expect(try await desk.lines() == all.lines())
    }

    /// The days between two imports are nobody's: a month that is imported later is all new, and none of it came late.
    @Test(arguments: Kind.allCases, ["EUR", "GBP"]) func januaryAndMarchThenFebruary(_ kind: Kind, home: String) async throws {
        let desk = try await Self.open(home)
        let months = [Self.month(1, 1...31, home), Self.month(3, 1...31, home), Self.month(2, 1...28, home)]
        for (month, name) in zip(months, ["january", "march", "february"]) {
            try await desk.fits(Self.file(kind, month, name: name), added: month.count, late: 0, to: name == "january" ? .new("Mine") : nil)
        }
        try await desk.fits(Self.file(kind, months.flatMap(\.self), name: "all"), added: 0, already: 90, late: 0)
        #expect(try await desk.lines() == months.flatMap(\.self).lines())
    }

    // MARK: late bookings

    nonisolated struct Late: Sendable { let late: Int, known: Int }
    /// Two of them alone, and as many as the known ones however many they are, are no reason to stop.
    nonisolated static let late = [Late(late: 1, known: 0), Late(late: 2, known: 0), Late(late: 1, known: 1), Late(late: 2, known: 1),
                                   Late(late: 3, known: 3), Late(late: 3, known: 4), Late(late: 4, known: 4), Late(late: 10, known: 10)]

    @Test(arguments: late, ["EUR", "GBP"]) func lateBookings(_ count: Late, home: String) async throws {
        for kind in Kind.allCases {
            let desk = try await Self.open(home), march = Self.month(3, 1...31, home)
            try await desk.fits(Self.file(kind, march, name: "march"), added: 31, to: .new("Mine"))
            // With what comes in April, which says nothing about March.
            let late = Self.month(3, 12...(11 + count.late), home, shop: "Late Shop").map { B($0.day, $0.cents - 50, $0.shop, $0.text, home) }
            let file = Array(march[3..<(3 + count.known)]) + late + Self.month(4, 1...9, home)
            try await desk.fits(Self.file(kind, file, name: "april"), added: count.late + 9, already: count.known, late: count.late)
            #expect(try await desk.lines() == (march + late + Self.month(4, 1...9, home)).lines(), "\(kind)")
        }
    }

    /// The first and the last day of an import can be cut off in the middle: what comes later on them is no surprise, however much.
    @Test(arguments: Kind.allCases, ["EUR", "GBP"]) func theFirstAndTheLastDay(_ kind: Kind, home: String) async throws {
        let desk = try await Self.open(home), march = Self.month(3, 5...20, home)
        try await desk.fits(Self.file(kind, march, name: "march"), added: 16, to: .new("Mine"))
        let edges = (0..<10).map { B($0 < 5 ? "2026-03-05" : "2026-03-20", -700 - $0, "Quarz Kiosk \($0)", "Snack", home) }
        let file = [march[1]] + edges
        try await desk.fits(Self.file(kind, file, name: "more"), added: 10, already: 1, late: 0)
        #expect(try await desk.lines() == (march + edges).lines())
    }

    // MARK: rows that look alike

    /// Two equal purchases on one day, money back in the same amount, and the same fee every month.
    @Test(arguments: Kind.allCases, ["EUR", "GBP"]) func equalRows(_ kind: Kind, home: String) async throws {
        let desk = try await Self.open(home)
        let coffee = B("2026-03-05", -320, "Quarz Cafe", "Coffee", home), back = B("2026-03-05", 320, "Quarz Cafe", "Coffee", home)
        let fees = ["2026-03-03", "2026-03-24", "2026-04-03"].map { B($0, -500, "Quarz Bank", "Fee", home) }
        let march = [fees[0], coffee, coffee, back, fees[1]], all = march + [B("2026-03-10", 320, "Quarz Cafe", "Coffee", home), fees[2]]
        try await desk.fits(Self.file(kind, march, name: "march"), added: 5, to: .new("Mine"))
        try await desk.fits(Self.file(kind, march, name: "again"), added: 0, already: 5, late: 0)
        try await desk.fits(Self.file(kind, all, name: "longer"), added: 2, already: 5, late: 1)
        #expect(try await desk.lines() == all.lines())
    }

    /// The bank writes other names and texts, and so other ids: day and amount are still the same.
    @Test(arguments: Kind.allCases, ["EUR", "GBP"]) func otherNamesAndTexts(_ kind: Kind, home: String) async throws {
        let desk = try await Self.open(home), march = Self.month(3, 1...20, home)
        try await desk.fits(Self.file(kind, march, name: "march"), added: 20, to: .new("Mine"))
        let mine = AccountPick.stored(try #require(try await desk.homes().values.first))
        let renamed = march.map { B($0.day, $0.cents, "QZ*" + $0.shop.uppercased() + " 4711", "Card payment", home) }
        await desk.give(Self.file(kind, renamed, name: "renamed"))
        if desk.imports.question != nil {
            let window = try await desk.window()
            await desk.pick(account: mine, in: window)
            #expect(window.stop == nil && window.canConfirm)
            try await desk.skip()
        } else {
            #expect(desk.result(of: "renamed")?.failed == false)
        }
    }

    /// An export of some payments only, such as those of one card, and then the full one.
    @Test(arguments: Kind.allCases, ["EUR", "GBP"]) func afterAFilteredExport(_ kind: Kind, home: String) async throws {
        let march = Self.month(3, 1...20, home)
        // Twelve of twenty. On the days between the first and the last of them the full one has ten known and eight others.
        let most = march.enumerated().filter { $0.offset % 5 < 3 || $0.offset == 19 }.map(\.element).filter { $0.day != "2026-03-18" }
        #expect(most.count == 12)
        let desk = try await Self.open(home)
        try await desk.fits(Self.file(kind, most, name: "filtered"), added: 12, to: .new("Mine"))
        try await desk.fits(Self.file(kind, march, name: "full"), added: 8, already: 12, late: 8)
        #expect(try await desk.lines() == march.lines())

        // Six of twenty: most payments on those days are new, which looks like another account's file. It asks once, and Import
        // anyway is right.
        let few = march.enumerated().filter { $0.offset % 4 == 0 || $0.offset == 19 }.map(\.element)
        #expect(few.count == 6)
        let other = try await Self.open(home)
        try await other.fits(Self.file(kind, few, name: "filtered"), added: 6, to: .new("Mine"))
        let window = try await other.stops(Self.file(kind, march, name: "full"))
        #expect(window.stop?.knownDays.map { [$0.missing, $0.rows] } == [14, 18] && other.choices(window).newPayments == 14)
        try await other.yes(window)
        #expect(try await other.lines() == march.lines())
        try await other.fits(Self.file(kind, march + Self.month(4, 1...5, home), name: "april"), added: 5, already: 20, late: 0)
    }

    // MARK: the same table in another shape

    nonisolated enum Shape: CaseIterable { case separator, spelling, excel, excelFirst, zipped }

    /// The same payments again, separated by commas or tabs, under headings spelled another way, as an Excel file, before or after the
    /// CSV, or in a ZIP: nothing is new. Where the table isn't recognised as the known one, its window asks about the account that has them.
    @Test(arguments: Shape.allCases, ["EUR", "GBP"]) func theSameTableInAnotherShape(_ shape: Shape, home: String) async throws {
        try await T.open("GB") {
            let days = [("2026-02-03", -320), ("2026-02-15", -1_200), ("2026-03-04", 184_000), ("2026-03-16", -4_599), ("2026-04-07", -65_000), ("2026-04-28", -700)]
            let rows = days.enumerated().map { FitRow($1.0, $1.1, "Quarz Shop \($0)", "Purchase \($0)") }.in(home)
            let desk = try await OutsideDesk.open(home, layouts: shape == .excelFirst ? [] : [FitTable.layout()])
            let plain = FitTable.file(rows, name: "plain"), excel = ImportFile.workbook([[FitTable.headings] + FitTable.cells(rows)], name: "book.xlsx")
            try await desk.take(shape == .excelFirst ? excel : plain, to: .new("Mine"))
            #expect(try await desk.lines() == rows.lines())
            let homes = try await desk.homes(), mine = try #require(homes.values.first)
            let again: [ImportFile] = switch shape {
            case .separator: [FitTable.file(rows, separator: ",", name: "commas"), FitTable.file(rows, separator: "\t", name: "tabs")]
            case .spelling: [FitTable.file(rows, headings: ["BOOKED", "Valued ", "name", "DETAILS", "Money-out", "money_in", "currency"], name: "spelled")]
            case .excel: [excel]
            case .excelFirst: [plain]
            case .zipped: [.zip([("a.csv", plain.data)], name: "zipped")]
            }
            for file in again {
                let window = try await desk.opens(file)
                if shape == .spelling || shape == .zipped { #expect(window == nil || home != "EUR", "\(file.name): the table is known") }
                if let window, let overlap = window.question?.overlap {
                    #expect(overlap.account == mine && overlap.rows.count == 6 && overlap.adds == 0, "\(file.name)")
                    #expect(await window.says(.sameAccount), "\(file.name)")
                    await desk.imports.pendingImportsFinished()
                } else if let window {
                    #expect(window.account?.question.chosen == .stored(mine), "\(file.name): its account is proposed")
                    #expect(window.stop == nil && window.canConfirm && window.question?.content?.newCount == 0, "\(file.name)")
                    try await desk.yes(window)
                }
                let result = try #require(desk.result(of: file.name))
                #expect(result.added == 0 && result.already == 6 && result.changedAmount == 0, "\(file.name)")
                #expect(try await desk.homes() == homes, "\(file.name)")
                // From then on the shape is known, and needs no more than a Yes. Another separator has a test of its own below.
                if shape != .separator { try await desk.fits(ImportFile(name: file.name + " again", data: file.data), added: 0, already: 6) }
            }
        }
    }

    /// The bank now separates its columns by commas. The person says once whose file it is; the same file again, the next month, and a
    /// file over both go to that account.
    @Test(arguments: ["EUR", "GBP"]) func anotherSeparatorIsAnsweredOnce(home: String) async throws {
        try await T.open("GB") {
            @MainActor func month(_ month: Int) -> [FitRow] { (0..<6).map { FitRow(String(format: "2026-%02d-%02d", month, 10 + $0 * 3), -month * 100 - $0, "Quarz Shop \($0)") }.in(home) }
            let desk = try await OutsideDesk.open(home, layouts: [FitTable.layout()])
            try await desk.take(FitTable.file(month(2), name: "february"), to: .new("Mine"))
            let mine = try #require(try await desk.homes().values.first)
            // Six of it are known, so the window asks about the account.
            let first = month(2) + month(3).prefix(4)
            let window = try #require(try await desk.opens(FitTable.file(first, separator: ",", name: "march")))
            #expect(window.question?.overlap?.account == mine && window.question?.overlap?.rows.count == 6)
            #expect(await window.says(.sameAccount))
            await desk.imports.pendingImportsFinished()
            #expect(desk.result(of: "march")?.added == 4 && desk.result(of: "march")?.already == 6)

            for (rows, name, added) in [(first, "march again", 0), (month(4), "april", 6), (month(3) + month(4) + month(5), "may", 8)] {
                let file = FitTable.file(rows, separator: ",", name: name)
                if let window = try await desk.opens(file) {
                    #expect(home != "EUR", "\(name): asked again")
                    #expect(window.account?.question.chosen == .stored(mine), "\(name): its account isn’t known")
                    await desk.pick(account: .stored(mine), in: window)
                    try await desk.yes(window)
                }
                #expect(desk.result(of: name)?.added == added, "\(name)")
            }
            #expect(try await desk.lines(in: mine) == [2, 3, 4, 5].flatMap(month).lines())
            #expect(try await desk.phone.ledger.accounts().count == 1)
        }
    }

    // MARK: imports that were left out or deleted

    @Test(arguments: Kind.allCases, ["EUR", "GBP"]) func anImportThatWasLeftOut(_ kind: Kind, home: String) async throws {
        let desk = try await Self.open(home), march = Self.month(3, 1...20, home), longer = march + Self.month(4, 1...5, home)
        try await desk.fits(Self.file(kind, march, name: "march"), added: 20, to: .new("Mine"))
        try await desk.leaveOut("march")
        try await desk.fits(Self.file(kind, march, name: "again"), added: 0, already: 20, late: 0)
        try await desk.fits(Self.file(kind, longer, name: "longer"), added: 5, already: 20, late: 0)
        #expect(try await desk.lines() == longer.lines())
    }

    /// Once an import is deleted nothing speaks for its days any more: the same file is new, and so is any other one.
    @Test(arguments: Kind.allCases, ["EUR", "GBP"]) func anImportThatWasDeleted(_ kind: Kind, home: String) async throws {
        for isTheSame in [true, false] {
            let desk = try await Self.open(home), march = Self.month(3, 1...20, home), february = Self.month(2, 1...9, home)
            try await desk.fits(Self.file(kind, february, name: "february"), added: 9, to: .new("Mine"))
            try await desk.fits(Self.file(kind, march, name: "march"), added: 20)
            try await desk.deleteImport(of: "march")
            #expect(try await desk.lines() == february.lines())
            let next = isTheSame ? march : march.map { B($0.day, $0.cents - 7, "Tavrix", "Order", home) }
            try await desk.fits(Self.file(kind, next, name: "next"), added: 20, late: 0)
            #expect(try await desk.lines() == (february + next).lines())
        }
    }

    // MARK: other accounts

    /// One or two rows in the other account are fees alike. From three on the person is asked, whatever the rest of the file is on
    /// other days, and can say that it is another account's.
    @Test(arguments: [[1, 0], [1, 5], [2, 0], [2, 1], [3, 3], [5, 5]], ["EUR", "GBP"]) func aFewRowsInCommonWithAnotherAccount(count: [Int], home: String) async throws {
        for second in [Kind.bank, .table] {
            let desk = try await Self.open(home), stored = Self.month(3, 1...10, home)
            try await desk.fits(Self.file(.camt, stored, name: "first"), added: 10)
            let file = Array(stored.prefix(count[0])) + (count[1] == 0 ? [] : Self.month(5, 1...count[1], home, shop: "Tavrix Shop"))
            let window = try await desk.opens(Self.file(second, file, name: "second")), asks = count[0] >= 3
            #expect((window != nil) == (asks || home != "EUR"))
            if let window {
                #expect(window.overlap?.rows.count == (asks ? count[0] : nil) && !window.canConfirm && window.stop == nil)
                let isDone = asks ? await window.says(.other) : false
                #expect(isDone == (home == "EUR"), "in pounds the account is open")
                if !isDone {
                    await desk.pick(account: .new("Second"), in: window)
                    #expect(window.question?.content?.newCount == file.count)
                    try await desk.yes(window)
                }
                await desk.imports.pendingImportsFinished()
            }
            #expect(desk.result(of: "second")?.added == file.count)
            #expect(try await desk.lines() == (stored + file).lines())
            #expect(try await desk.phone.ledger.accounts().count == 2)
        }
    }

    /// Two accounts with the same fees on the same days, each file with its account's number: they are two accounts.
    @Test(arguments: ["EUR", "GBP", "USD"]) func theSameFeesInTwoNumberedAccounts(home: String) async throws {
        let fees = (1...6).map { B("2026-0\($0)-03", -500, "Quarz Bank", "Monthly fee", home) }, other = "DE09000000000000000001"
        for isTable in [false, true] {
            let desk = try await Self.open(home)
            func file(_ number: String, _ name: String) -> ImportFile {
                isTable ? F.table(fees, number: number, name: name) : F.camt(fees, number: number, name: name)
            }
            await desk.give(file(F.iban, "one"), file(other, "two"))
            #expect(desk.imports.question == nil, "each file says whose it is")
            #expect(desk.result(of: "two")?.added == 6)
            for number in [F.iban, other] { #expect(try await desk.lines(in: "iban:" + number) == fees.lines()) }
        }
    }

    /// Someone said that a file is another account's although its payments are in the first one too. The next month of that account, which
    /// begins with payments both have, isn't asked about again.
    @Test(arguments: ["EUR", "GBP"]) func theAnswerAboutAnotherAccountHolds(home: String) async throws {
        let desk = try await Self.open(home), march = Self.month(3, 1...10, home), april = Array(march.suffix(4)) + Self.month(4, 1...3, home)
        try await desk.fits(F.camt(march, name: "statement"), added: 10)
        let window = try #require(try await desk.opens(F.table(march, name: "table")))
        if await !window.says(.other) {
            await desk.pick(account: .new("Second"), in: window)
            try await desk.yes(window)
        }
        await desk.imports.pendingImportsFinished()
        #expect(try await desk.lines() == (march + march).lines())
        try await desk.fits(F.table(april, name: "april"), added: 3, already: 4, late: 0)
        let second = try #require(try await desk.phone.ledger.accounts().first { !$0.id.hasPrefix("iban:") }).id
        #expect(try await desk.lines(in: second) == (march + april.suffix(3)).lines())
    }
}
