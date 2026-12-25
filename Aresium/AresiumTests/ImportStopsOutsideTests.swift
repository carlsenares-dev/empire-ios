import Foundation
import Testing
@testable import Aresium

/// A file that doesn't fit what its account has: the same rows read another way, or many payments the account never had on days
/// it already imported. Its window says so, stores nothing, and after the person's choice exactly that is stored. Every file is
/// made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportStopsOutsideTests {
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    // MARK: the same rows, read another way

    /// Every day and month is 12 or less, so each date reads both ways. Only 5 May is the same day in both; three rows have another
    /// value date.
    nonisolated private static let rows = [
        FitRow("2026-02-03", -320, "Quarz Cafe", "Coffee"), FitRow("2026-02-05", -1_200, "Tavrix", "Map", valued: "2026-02-06"),
        FitRow("2026-03-04", 184_000, "Lumen Works", "Salary"), FitRow("2026-05-05", -4_599, "Tavrix Books", "Atlas"),
        FitRow("2026-05-07", -65_000, "Quarzway Homes", "Rent", valued: "2026-05-08"), FitRow("2026-06-09", -700, "Quarz Kiosk", "Snack"),
        FitRow("2026-06-10", -1_999, "Lumen Garden", "Seeds", valued: "2026-06-11"), FitRow("2026-06-11", -850, "Quarz Cafe", "Lunch"),
    ]

    /// Counted by hand from `rows`, whose import covers the days between 3 February and 11 June. `different`: rows with another day or
    /// amount. `days`: how many rows on those days have no payment there, of how many; nil: too few, or not most of them.
    private static func expected(_ other: FitReading) -> (different: Int, days: [Int]?) {
        switch other {
        // 2 March, 2 May and 3 April have none, 5 May has its own; the others move out of the import's days.
        case .dayAndMonth: (7, [3, 4])
        // All but the first and the last row.
        case .outAndIn: (8, [6, 6])
        // 6 February and 8 May have none; three others have theirs; the third one falls on the last day.
        case .valueDate: (3, nil)
        }
    }

    enum After: CaseIterable { case cancel, putRight, deleteFirst }

    @Test(arguments: FitReading.allCases, ["EUR", "GBP", "USD"]) func theSameRowsReadAnotherWay(_ other: FitReading, home: String) async throws {
        let rows = Self.rows.in(home), turned = rows.map(other.read)
        for after in After.allCases {
            let desk = try await OutsideDesk.open(home, layouts: [FitTable.layout()])
            try await desk.fits(FitTable.file(rows, name: "first"), added: 8, to: .new("Mine"))
            #expect(try await desk.lines() == rows.lines())
            let homes = try await desk.homes()
            try await desk.phone.saveLayout(other.turned(FitTable.layout()))

            let window = try await desk.stops(FitTable.file(rows, name: "again")), before = try await desk.phone.export()
            let stop = try #require(window.stop), reread = try #require(stop.readDifferently), expected = Self.expected(other)
            #expect(reread.rows.count == expected.different && reread.isCertain)
            #expect(stop.knownDays.map { [$0.missing, $0.rows] } == expected.days)
            #expect(reread.earlier.imports.map(\.name) == ["first"], "the import to delete")
            #expect(reread.earlier.loss.payments == 8 && reread.earlier.loss.isNothing)
            // Each row that differs is shown as it is in the file and as it is stored.
            func pair(_ file: String, _ stored: String) -> String { "\(file) / \(stored)" }
            func line(_ value: ImportStop.Reread.Value) throws -> String {
                B.line(String(value.day.prefix(10)), try #require(Decimal(string: value.amount)), value.currency)
            }
            let shown = try reread.rows.map { pair(try line($0.file), try line($0.stored)) }
            #expect(shown.sorted() == zip(turned.map { $0.line() }, rows.map { [$0].lines()[0] }).filter { $0 != $1 }.map { pair($0, $1) }.sorted())

            // It would count them twice, so it can only be put right.
            let choices = desk.choices(window)
            #expect(choices.canChangeColumns && choices.newPayments == nil)
            #expect(!choices.lines(language: .english).contains { $0.contains("adds") })
            #expect(!window.canConfirm)
            #expect(await window.yes() == false)
            await desk.imports.pendingImportsFinished()
            #expect(try await desk.phone.export() == before && desk.imports.question != nil)

            switch after {
            case .cancel:
                window.cancel()
                await desk.imports.pendingImportsFinished()
                #expect(try await desk.phone.export() == before && desk.imports.question == nil && desk.imports.waitingCount == 0)
            case .putRight:
                window.changeColumns()
                let columns = try #require(window.columns)
                await columns.settled()
                #expect(columns.stop != nil && !columns.canImport, "as long as they are read the other way")
                await other.putRight(columns)
                #expect(columns.stop == nil && columns.question?.content?.newCount == 0)
                try #require(await columns.confirm(), "\(columns.previewProblem ?? "")")
                await desk.imports.pendingImportsFinished()
                #expect(desk.imports.question == nil)
                #expect(try await desk.homes() == homes)
                #expect(try await desk.lines() == rows.lines())
                // The columns that were put right are the ones the next file is read with.
                try await desk.fits(FitTable.file(rows + [FitRow("2026-07-04", -100, "Tavrix").in(home)], name: "next"), added: 1, already: 8)
            case .deleteFirst:
                try await desk.skip()
                try await desk.deleteImport(of: "first")
                // Its columns went with it: the file asks how it looks.
                #expect(try #require(try await desk.opens(FitTable.file(rows, name: "asks"))).reading != nil)
                try await desk.skip()
                try await desk.phone.saveLayout(other.turned(FitTable.layout()))
                try await desk.fits(FitTable.file(rows, name: "again"), added: 8, to: .new("Mine once more"))
                #expect(try await desk.lines() == turned.lines(), "as this file reads")
            }
        }
    }

    /// The dates of one January, swapped, are spread over the year: hardly one falls on a day the account had imported.
    @Test(arguments: ["EUR", "GBP", "USD"]) func aJanuarySwappedAcrossTheYear(home: String) async throws {
        let days = [2, 3, 5, 6, 8, 9, 11, 12]
        let january = days.map { FitRow(String(format: "2026-01-%02d", $0), -100 - $0, "Quarz Kiosk", "Snack \($0)") }.in(home)
        let desk = try await OutsideDesk.open(home, layouts: [FitTable.layout()])
        try await desk.fits(FitTable.file(january, name: "january"), added: 8, to: .new("Mine"))
        try await desk.phone.saveLayout(FitReading.dayAndMonth.turned(FitTable.layout()))
        let window = try await desk.stops(FitTable.file(january, name: "again"))
        // All read as the first of a month: February, March, May and so on, after the import's last day.
        #expect(window.stop?.readDifferently?.rows.count == 8 && window.stop?.readDifferently?.isCertain == true)
        #expect(window.stop?.knownDays == nil && !window.canConfirm)
    }

    enum Shape: CaseIterable { case otherSpelling, noHeadings, zipped, excel, leftOut, twoImports }

    /// However the table comes, the rows are recognised: under headings with another spelling, without any, in a ZIP, in an Excel file,
    /// from an import that was left out, and from two.
    @Test(arguments: Shape.allCases, ["EUR", "GBP"]) func theRowsAreRecognised(_ shape: Shape, home: String) async throws {
        let rows = Self.rows.in(home), other = FitReading.dayAndMonth
        let known = FitTable.layout(hasHeadings: shape != .noHeadings)
        let desk = try await OutsideDesk.open(home, layouts: shape == .excel ? [] : [known])
        func file(_ rows: [FitRow], _ name: String, isSecond: Bool) -> ImportFile {
            switch shape {
            case .otherSpelling where isSecond:
                FitTable.file(rows, headings: ["BOOKED", "valued", "NAME", "details", "Money-Out", "money in", "CURRENCY"], name: name)
            case .noHeadings: FitTable.file(rows, headings: nil, name: name)
            case .zipped: .zip([("table.csv", FitTable.file(rows, name: "table").data)], name: name)
            case .excel: .workbook([[FitTable.headings] + FitTable.cells(rows)], name: name)
            default: FitTable.file(rows, name: name)
            }
        }
        let names = shape == .twoImports ? ["first.x", "second.x"] : ["first.x"]
        for (index, name) in names.enumerated() {
            let part = names.count == 1 ? rows : index == 0 ? Array(rows.prefix(4)) : Array(rows.suffix(4))
            try await desk.take(file(part, name, isSecond: false), to: index == 0 ? .new("Mine") : nil)
        }
        #expect(try await desk.lines() == rows.lines())
        if shape == .leftOut { try await desk.leaveOut("first.x") }
        // An Excel file's columns were saved with its Yes.
        let saved = shape == .excel ? try #require(try await desk.phone.ledger.layouts().first) : known
        try await desk.phone.saveLayout(other.turned(saved))

        let window = try await desk.stops(file(rows, "again.x", isSecond: true)), reread = try #require(window.stop?.readDifferently)
        #expect(reread.rows.count == 7 && reread.isCertain)
        #expect(reread.earlier.imports.compactMap(\.name).sorted() == names)
        #expect(desk.choices(window).newPayments == nil && !window.canConfirm)
        #expect(desk.choices(window).canChangeColumns)
    }

    nonisolated struct Few: Sendable { let other: FitReading, kept: [Int], different: Int }
    nonisolated static let few = [
        Few(other: .dayAndMonth, kept: [0, 1], different: 2), Few(other: .dayAndMonth, kept: [5], different: 1),
        Few(other: .outAndIn, kept: [0, 7], different: 2), Few(other: .valueDate, kept: [0, 1, 2, 3, 4, 5], different: 2),
        Few(other: .valueDate, kept: [6, 7], different: 1),
    ]

    /// One or two such rows can be other payments that only look the same: the window shows both, and the person can say so.
    @Test(arguments: few, ["EUR", "GBP"]) func oneOrTwoRowsCanBeOtherPayments(_ few: Few, home: String) async throws {
        let rows = Self.rows.in(home), kept = few.kept.map { rows[$0] }
        for saysYes in [false, true] {
            let desk = try await OutsideDesk.open(home, layouts: [FitTable.layout()])
            try await desk.fits(FitTable.file(rows, name: "first"), added: 8, to: .new("Mine"))
            let old = try await desk.homes()
            try await desk.phone.saveLayout(few.other.turned(FitTable.layout()))
            // Without a payment there the window may leave the account open; it is this one.
            let mine = AccountPick.stored(try #require(old.values.first))
            let window = try await desk.stops(FitTable.file(kept, name: "again"), in: home == "EUR" ? nil : mine), before = try await desk.phone.export()
            let reread = try #require(window.stop?.readDifferently), choices = desk.choices(window)
            #expect(reread.rows.count == few.different && !reread.isCertain && window.stop?.knownDays == nil)
            #expect(choices.newPayments == few.different && choices.importLabel(language: .english) == "These are different payments")
            #expect(choices.canChangeColumns)
            guard saysYes else {
                try await desk.skip()
                #expect(try await desk.phone.export() == before)
                continue
            }
            try await desk.yes(window)
            let result = try #require(desk.result(of: "again"))
            #expect(result.added == few.different && result.already == kept.count - few.different)
            let different = kept.map(few.other.read).filter { !rows.lines().contains($0.line()) }
            #expect(different.count == few.different)
            #expect(try await desk.lines() == (rows.lines() + different.lines()).sorted())
            let now = try await desk.homes()
            #expect(old.allSatisfy { now[$0.key] == $0.value } && Set(now.values).count == 1)
        }
    }

    /// With the bank's own reference one row is enough: it is the same booking.
    @Test(arguments: FitReading.allCases, ["EUR", "GBP"]) func theBanksReferenceIsEnough(_ other: FitReading, home: String) async throws {
        var rows = Self.rows.in(home)
        for index in rows.indices { rows[index].reference = "QZ-\(1_000 + index)" }
        let layout = FitTable.layout(hasReference: true), desk = try await OutsideDesk.open(home, layouts: [layout])
        try await desk.fits(FitTable.file(rows, hasReference: true, name: "first"), added: 8, to: .new("Mine"))
        try await desk.phone.saveLayout(other.turned(layout))
        // The window may leave the account open for a single row that isn't there as it is read; it is this one.
        let mine = AccountPick.stored(try #require(try await desk.homes().values.first))
        let window = try await desk.stops(FitTable.file([rows[4]], hasReference: true, name: "again"), in: home == "EUR" ? nil : mine)
        #expect(window.stop?.readDifferently?.rows.count == 1 && window.stop?.readDifferently?.isCertain == true)
        #expect(desk.choices(window).newPayments == nil && !window.canConfirm)
    }

    /// What was set by hand on the payments that would go is named with the import to delete.
    @Test func theStopSaysWhatDeletingLoses() async throws {
        let rows = Self.rows.in("EUR"), desk = try await OutsideDesk.open("EUR", layouts: [FitTable.layout()])
        try await desk.fits(FitTable.file(rows, name: "first.csv"), added: 8)
        let ids = try await desk.payments().filter { ["Tavrix", "Quarz Kiosk"].contains($0.counterparty) }.map(\.id)
        #expect(ids.count == 2)
        for id in ids { try await desk.phone.ledger.setCategory(id, category: "groceries", source: .single) }
        try await desk.phone.saveLayout(FitReading.dayAndMonth.turned(FitTable.layout()))
        let window = try await desk.stops(FitTable.file(rows, name: "again.csv")), reread = try #require(window.stop?.readDifferently)
        #expect(reread.earlier.loss.categories == 2 && reread.earlier.loss.payments == 8)
        let words = ImportWording.readDifferently(reread, home: .euro, language: .english)
        #expect(words.title == "7 payments in this file are stored already, but were read differently.")
        #expect(words.remedy.contains("first.csv") && words.remedy.contains("loses"))
        #expect(words.rows.count == 3 && words.rows[0].contains("stored as"))
    }

    // MARK: payments the account never had

    nonisolated enum Kind: CaseIterable { case table, numbered, bank, camt, mt940, zipped }

    private static func file(_ kind: Kind, _ bookings: [B], name: String) -> ImportFile {
        switch kind {
        case .table: F.table(bookings, name: name)
        case .numbered: F.table(bookings, number: F.iban, name: name)
        case .bank: F.bank(bookings, name: name)
        case .camt: F.camt(bookings, name: name)
        case .mt940: F.mt940(bookings, code: bookings.first?.code ?? "GBP", name: name)
        // Two statements of one account.
        case .zipped: .zip([("a.xml", F.camt(Array(bookings.prefix(2))).data), ("b.xml", F.camt(Array(bookings.dropFirst(2))).data)], name: name)
        }
    }
    private static func open(_ home: String) async throws -> OutsideDesk {
        try await OutsideDesk.open(home, layouts: [F.layout(), F.layout(hasNumber: true)])
    }

    /// March, from the 1st to the 31st, with one payment on each day from the 2nd to the 15th.
    private static func march(_ code: String) -> [B] {
        [B("2026-03-01", -65_000, "Quarzway Homes", "Rent", code), B("2026-03-31", 184_000, "Lumen Works", "Salary", code)] + known(14, code)
    }
    private static func known(_ count: Int, _ code: String) -> [B] {
        (0..<count).map { B(String(format: "2026-03-%02d", $0 + 2), -1_000 - $0, "Quarz Shop \($0)", "Purchase", code) }
    }
    /// On the same days, none of them in `march`.
    private static func strangers(_ count: Int, _ code: String, on first: Int = 10) -> [B] {
        (0..<count).map { B(String(format: "2026-03-%02d", $0 + first), -5_000 - $0, "Tavrix Shop \($0)", "Order", code) }
    }

    /// At least three, and more than the known ones: the window stops, whatever kind of file it is.
    @Test(arguments: [[3, 0], [3, 2], [4, 3], [13, 12]], ["EUR", "GBP"]) func manyThatWereNeverThere(strangersAndKnown: [Int], home: String) async throws {
        let count = (strangers: strangersAndKnown[0], known: strangersAndKnown[1])
        for kind in Kind.allCases {
            let desk = try await Self.open(home)
            try await desk.fits(Self.file(kind, Self.march(home), name: "march"), added: 16, to: .new("Mine"))
            let mine = AccountPick.stored(try #require(try await desk.homes().values.first))
            let bookings = Self.known(count.known, home) + Self.strangers(count.strangers, home)
            let isAsked = home == "GBP" && [.table, .bank].contains(kind)
            let window = try await desk.stops(Self.file(kind, bookings, name: "more"), in: isAsked ? mine : nil)
            let days = try #require(window.stop?.knownDays, "\(kind)"), choices = desk.choices(window)
            #expect(days.missing == count.strangers && days.rows == bookings.count && window.stop?.readDifferently == nil, "\(kind)")
            #expect(ImportWording.knownDays(days, language: .english)
                == (count.known == 0 ? "This account already has other payments from this period."
                    : "This account already has payments from these days, but \(count.strangers) of these \(bookings.count) aren’t among them."))
            #expect(choices.newPayments == count.strangers && choices.importLabel(language: .english) == "Import anyway", "\(kind)")
            if kind == .table { #expect(choices.canChangeAccount && choices.canChangeColumns, "\(home)") }
            if [.camt, .mt940, .zipped].contains(kind) { #expect(!choices.canChangeColumns, "a statement has no columns") }

            // Import anyway: what the window counted.
            try await desk.yes(window)
            let result = try #require(desk.result(of: "more"))
            #expect(result.added == count.strangers && result.already == count.known && result.newOnImportedDays == count.strangers, "\(kind)")
            #expect(try await desk.lines() == (Self.march(home) + Self.strangers(count.strangers, home)).lines(open: home), "\(kind)")
            // It was answered: the same file again is only known payments.
            try await desk.fits(Self.file(kind, bookings, name: "more again"), added: 0, already: bookings.count)
        }
    }

    /// The other choices: another account gets the whole file and the first one keeps what it had, or nothing happens at all.
    @Test(arguments: ["EUR", "GBP", "USD"], [false, true]) func theFileWasFromAnotherAccount(home: String, isBanksOwn: Bool) async throws {
        let kind: Kind = isBanksOwn ? .bank : .table, desk = try await Self.open(home)
        try await desk.fits(Self.file(kind, Self.march(home), name: "march"), added: 16, to: .new("Mine"))
        let homes = try await desk.homes(), mine = try #require(homes.values.first)
        // One fee is the same in both.
        let bookings = Self.known(1, home) + Self.strangers(11, home), file = Self.file(kind, bookings, name: "other")
        let first = try await desk.stops(file), before = try await desk.phone.export()
        #expect(first.stop?.knownDays.map { [$0.missing, $0.rows] } == [11, 12])
        #expect(desk.choices(first).canChangeAccount, "the person can say that it is another account")
        first.cancel()
        await desk.imports.pendingImportsFinished()
        #expect(try await desk.phone.export() == before && desk.imports.question == nil)

        let window = try await desk.stops(file)
        window.changeAccount(to: .new("Second"))
        await window.settled()
        #expect(window.stop == nil && window.question?.content?.newCount == 12 && window.question?.content?.alreadyCount == 0)
        #expect(try await desk.phone.export() == before)
        try await desk.yes(window)
        #expect(desk.result(of: "other")?.added == 12)
        #expect(try await desk.lines(in: mine) == Self.march(home).lines())
        #expect(try await desk.lines(in: desk.account("Second")) == bookings.lines())
        let now = try await desk.homes()
        #expect(homes.allSatisfy { now[$0.key] == $0.value } && now.count == 28)
    }

    /// Only the days between an import's first and last booking count, for known payments too: known ones on its first and last day don't
    /// make up for three on the days between.
    @Test(arguments: ["EUR", "GBP"]) func knownPaymentsOnTheFirstAndLastDayDontCount(home: String) async throws {
        let edges = (0..<4).map { B($0 < 2 ? "2026-03-01" : "2026-03-31", -200 - $0, "Quarz Kiosk", "Snack \($0)", home) }
        let desk = try await Self.open(home)
        try await desk.fits(F.table(edges + [Self.known(1, home)[0]], name: "march"), added: 5, to: .new("Mine"))
        let window = try await desk.stops(F.table(edges + Self.strangers(3, home), name: "more"))
        #expect(window.stop?.knownDays.map { [$0.missing, $0.rows] } == [3, 3])
        #expect(desk.choices(window).newPayments == 3)
    }

    /// Days of an import that was left out were imported all the same.
    @Test(arguments: ["EUR", "GBP"]) func theDaysOfALeftOutImportCount(home: String) async throws {
        let desk = try await Self.open(home)
        try await desk.fits(F.table(Self.march(home), name: "march"), added: 16, to: .new("Mine"))
        try await desk.leaveOut("march")
        let window = try await desk.stops(F.table(Self.known(2, home) + Self.strangers(5, home), name: "more"))
        #expect(window.stop?.knownDays.map { [$0.missing, $0.rows] } == [5, 7])
    }

    /// A stored payment explains one row, not two of the same day and amount.
    @Test(arguments: ["EUR", "GBP"]) func eachStoredPaymentCountsOnce(home: String) async throws {
        let desk = try await Self.open(home)
        try await desk.fits(F.table(Self.march(home), name: "march"), added: 16, to: .new("Mine"))
        // Four other payments of 10.00 on 2 March, where one of 10.00 is stored.
        let bookings = (0..<4).map { B("2026-03-02", -1_000, "Tavrix Shop \($0)", "Order", home) }
        let mine = AccountPick.stored(try #require(try await desk.homes().values.first))
        let window = try await desk.stops(F.table(bookings, name: "more"), in: home == "EUR" ? nil : mine)
        #expect(window.stop?.knownDays.map { [$0.missing, $0.rows] } == [3, 4])
    }

    /// The next file waits behind one that stops, and is stored once that one is left out.
    @Test func theNextFileWaits() async throws {
        let desk = try await Self.open("EUR"), march = Self.march("EUR"), april = [B("2026-04-07", -900, "Tavrix", "Map", "EUR")]
        try await desk.fits(F.table(march, name: "march"), added: 16)
        await desk.give(F.table(Self.strangers(5, "EUR"), name: "other"), F.table(april, name: "april"))
        #expect(try await desk.window().stop?.knownDays?.missing == 5)
        #expect(try await desk.lines() == march.lines(open: "EUR"))
        try await desk.skip()
        #expect(desk.imports.question == nil && desk.result(of: "april")?.added == 1)
        #expect(try await desk.lines() == (march + april).lines(open: "EUR"))
    }

    // MARK: payments another account has

    nonisolated struct Pair: Sendable, CustomTestStringConvertible {
        let first: Kind, second: Kind
        var testDescription: String { "\(first), then \(second)" }
    }
    /// One account's payments, once with its number and once without.
    nonisolated static let pairs = [Pair(first: .camt, second: .bank), Pair(first: .camt, second: .table), Pair(first: .numbered, second: .bank),
                                    Pair(first: .bank, second: .camt), Pair(first: .table, second: .mt940)]
    private static let april = (1...10).map { B(String(format: "2026-04-%02d", $0 * 2), -2_000 - $0, "Quarz Shop \($0)", "Purchase") }

    /// At least three rows are in another account and not in this one, and fewer are missing there: the window asks whether the file is
    /// from it. With Yes nothing counts twice; with No the file is stored whole in an account of its own.
    @Test(arguments: pairs, ["EUR", "GBP"]) func theFileIsInAnotherAccount(_ pair: Pair, home: String) async throws {
        for (known, new) in [(3, 0), (3, 2), (4, 3), (6, 1)] {
            for isTheSame in [true, false] {
                let desk = try await Self.open(home), april = Self.april.map { B($0.day, $0.cents, $0.shop, $0.text, home) }
                let stored = Array(april.prefix(known)), later = stored + april.suffix(new)
                try await desk.take(Self.file(pair.first, stored, name: "first"), to: .new("Mine"))
                let mine = try #require(try await desk.homes().values.first), before = try await desk.phone.export()
                let window = try #require(try await desk.opens(Self.file(pair.second, later, name: "second")), "\(known) and \(new): not a word")
                let overlap = try #require(window.overlap, "\(known) and \(new)")
                #expect(overlap.account == mine && overlap.rows.count == known && overlap.count == known + new && overlap.beginsAccount)
                #expect(window.account == nil && !window.canConfirm, "\(known) and \(new)")
                #expect(await window.yes() == false)
                #expect(try await desk.phone.export() == before)

                // In pounds a new account is named after a No, unless the file shows its number.
                let isNamed = !isTheSame && home != "EUR" && [.bank, .table].contains(pair.second)
                #expect(await window.says(isTheSame ? .sameAccount : .other) == !isNamed, "\(known) and \(new)")
                if isNamed {
                    #expect(window.account?.question.chosen == nil && !window.canConfirm)
                    await desk.pick(account: .new("Second"), in: window)
                    #expect(window.question?.content?.newCount == known + new && window.stop == nil)
                    try await desk.yes(window)
                }
                await desk.imports.pendingImportsFinished()
                #expect(try await desk.lines(in: mine) == (isTheSame ? later : stored).lines())
                #expect(try await desk.lines() == (isTheSame ? later : stored + later).lines())
            }
        }
    }
}
