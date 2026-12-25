import Foundation
import Testing
@testable import Aresium

/// What an import's result says about payments that don't quite fit and didn't stop it: new ones on days already imported, and
/// known ones that came with another day or amount. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportSaysWhatDiffersOutsideTests {
    private typealias F = OutsideFiles

    /// March with the bank's own reference for each booking.
    nonisolated private static let march = [
        FitRow("2026-03-02", -500, "Quarz Bank", "Fee"), FitRow("2026-03-05", -320, "Quarz Cafe", "Coffee"), FitRow("2026-03-08", -1_999, "Tavrix Books", "Atlas"),
        FitRow("2026-03-11", -700, "Quarz Kiosk", "Snack"), FitRow("2026-03-15", -4_400, "Lumen Garden", "Seeds"), FitRow("2026-03-19", -250, "Tavrix", "Pen"),
        FitRow("2026-03-22", -3_100, "Lumen Fuel", "Fuel"), FitRow("2026-03-28", 184_000, "Lumen Works", "Salary"),
    ].enumerated().map { index, row in
        var row = row
        row.reference = "QZ-\(2_000 + index)"
        return row
    }

    private static func file(_ rows: [FitRow], _ name: String) -> ImportFile { FitTable.file(rows, hasReference: true, name: name) }
    private static func open(_ home: String) async throws -> OutsideDesk {
        try await OutsideDesk.open(home, layouts: [FitTable.layout(hasReference: true)])
    }
    private static func says(_ result: PhoneImportResult) -> [String] { ImportWording.differences([result], language: .english) }

    @Test(arguments: ["EUR", "GBP", "USD"]) func aFileThatFitsSaysNothing(home: String) async throws {
        let desk = try await Self.open(home), march = Self.march.in(home), april = [FitRow("2026-04-02", -500, "Quarz Bank", "Fee", reference: "QZ-3000").in(home)]
        #expect(Self.says(try await desk.fits(Self.file(march, "march"), added: 8, to: .new("Mine"))) == [])
        #expect(Self.says(try await desk.fits(Self.file(march, "again"), added: 0, already: 8)) == [])
        #expect(Self.says(try await desk.fits(Self.file(march + april, "april"), added: 1, already: 8)) == [])
    }

    /// Counted are the new ones on the days between, not those on the first and the last day or later.
    @Test(arguments: ["EUR", "GBP", "USD"]) func newOnesOnDaysAlreadyImported(home: String) async throws {
        for count in 1...3 {
            let desk = try await Self.open(home), march = Self.march.in(home)
            try await desk.fits(Self.file(march, "march"), added: 8, to: .new("Mine"))
            let late = (0..<count).map { FitRow("2026-03-1\($0 + 2)", -60 - $0, "Late Shop", "Late", reference: "QZ-90\($0)").in(home) }
            let others = [FitRow("2026-03-02", -80, "Late Shop", "First day", reference: "QZ-910"), FitRow("2026-03-28", -81, "Late Shop", "Last day", reference: "QZ-911"),
                          FitRow("2026-04-03", -82, "Late Shop", "April", reference: "QZ-912")].in(home)
            let result = try await desk.fits(Self.file(march + late + others, "more"), added: count + 3, already: 8, late: count)
            #expect(Self.says(result) == ["\(count) new on days you had already imported"])
            #expect(result.changedAmount == 0)
        }
    }

    enum Change: CaseIterable { case day, amount, sign }
    private static func changed(_ row: FitRow, _ change: Change) -> FitRow {
        let booking = row.booking, day = String(booking.day.dropLast(2)) + String(format: "%02d", Int(booking.day.suffix(2))! + 1)
        return switch change {
        case .day: FitRow(day, booking.cents, booking.shop, booking.text, reference: row.reference).in(row.code)
        case .amount: FitRow(booking.day, booking.cents - 5, booking.shop, booking.text, reference: row.reference).in(row.code)
        case .sign: FitRow(booking.day, -booking.cents, booking.shop, booking.text, reference: row.reference).in(row.code)
        }
    }

    // Place in `march`: on a day between, on the first day, on the last one.
    /// The bank corrected one booking. The stored one keeps its day and amount, and the result says that it is another now: also for a
    /// single one, on any day, under every currency.
    @Test(arguments: Change.allCases, ["EUR", "GBP", "USD"]) func aKnownBookingWithAnotherDayOrAmount(_ change: Change, home: String) async throws {
        for place in [3, 0, 7] {
            for isAlone in [false, true] {
                let desk = try await Self.open(home), march = Self.march.in(home)
                try await desk.fits(Self.file(march, "march"), added: 8, to: .new("Mine"))
                var rows = march
                rows[place] = Self.changed(rows[place], change)
                if isAlone { rows = [rows[place]] }
                // The window may leave the account open for a single row that isn't there as it is now; it is this one.
                let mine = AccountPick.stored(try #require(try await desk.homes().values.first))
                let result = try await desk.fits(Self.file(rows, "corrected"), added: 0, already: rows.count, late: 0, to: isAlone ? mine : nil)
                #expect(result.changedAmount == 1)
                #expect(Self.says(result) == ["1 already there with another day or amount"], "row \(place), \(isAlone)")
                #expect(try await desk.lines() == march.lines())
            }
        }
    }

    /// Many corrected ones on days already imported, and more of them than unchanged ones, stop the file. Importing it anyway adds nothing and
    /// still says how many there are.
    @Test(arguments: Change.allCases, ["EUR", "GBP"]) func manyCorrectedOnesStop(_ change: Change, home: String) async throws {
        let desk = try await Self.open(home), march = Self.march.in(home)
        try await desk.fits(Self.file(march, "march"), added: 8, to: .new("Mine"))
        let rows = march.enumerated().map { (2...5).contains($0.offset) ? Self.changed($0.element, change) : $0.element }
        let window = try await desk.stops(Self.file(rows, "corrected"))
        #expect(window.stop?.knownDays.map { [$0.missing, $0.rows] } == [4, 6] && window.stop?.readDifferently == nil)
        #expect(desk.choices(window).newPayments == 0)
        try await desk.yes(window)
        let result = try #require(desk.result(of: "corrected"))
        #expect(result.added == 0 && result.already == 8 && Self.says(result) == ["4 already there with another day or amount"])
        #expect(try await desk.lines() == march.lines())
    }

    /// Both in one file, each in a line of its own.
    @Test(arguments: ["EUR", "GBP"]) func bothAtOnce(home: String) async throws {
        let desk = try await Self.open(home), march = Self.march.in(home)
        try await desk.fits(Self.file(march, "march"), added: 8, to: .new("Mine"))
        var rows = march + [FitRow("2026-03-12", -60, "Late Shop", "Late", reference: "QZ-900").in(home)]
        rows[2] = Self.changed(rows[2], .amount)
        let result = try await desk.fits(Self.file(rows, "more"), added: 1, already: 8, late: 1)
        #expect(Self.says(result) == ["1 already there with another day or amount", "1 new on days you had already imported"])
    }

    /// An import that was cut off after it was stored says the same when it is tried again, also after another file came.
    @Test(arguments: ["EUR", "GBP"]) func theSameAttemptSaysTheSame(home: String) async throws {
        let desk = try await Self.open(home), march = Self.march.in(home)
        try await desk.fits(Self.file(march, "march"), added: 8, to: .new("Mine"))
        var rows = march + [FitRow("2026-03-12", -60, "Late Shop", "Late", reference: "QZ-900").in(home), FitRow("2026-03-13", -61, "Late Shop", "Late", reference: "QZ-901").in(home)]
        rows[2] = Self.changed(rows[2], .amount)
        let attempt = try await desk.phone.confirming(ImportAttempt(file: Self.file(rows, "more")))
        let first = try #require(try await desk.phone.importFiles(attempts: [attempt]).first)
        #expect(first.added == 2 && first.newOnImportedDays == 2 && first.changedAmount == 1)
        try await desk.fits(Self.file([FitRow("2026-04-02", -500, "Quarz Bank", "Fee", reference: "QZ-3000").in(home)], "april"), added: 1)
        let before = try await desk.phone.export()
        let again = try #require(try await desk.phone.importFiles(attempts: [attempt]).first)
        #expect(again.replayedAttempt && Self.says(again) == Self.says(first) && Self.says(again).count == 2)
        #expect(try await desk.phone.export() == before)
    }

    /// One row that was read another way is one payment, in words too.
    @Test func theStopForOneRowIsWrittenForOne() async throws {
        let desk = try await Self.open("EUR"), march = Self.march.in("EUR"), layout = FitTable.layout(hasReference: true)
        try await desk.fits(Self.file(march, "march.csv"), added: 8)
        try await desk.phone.saveLayout(FitReading.outAndIn.turned(layout))
        let window = try await desk.stops(Self.file([march[4]], "again.csv")), stop = try #require(window.stop?.readDifferently)
        let words = ImportWording.readDifferently(stop, home: .euro, language: .english)
        #expect(!words.title.hasPrefix("1 payments") && words.title.contains("read differently"), "\(words.title)")
        #expect(words.rows.count == 1 && words.rows[0].contains("Lumen Garden") && words.rows[0].components(separatedBy: "44").count == 3, "\(words.rows)")
        #expect(words.remedy.contains("march.csv"))
    }
}
