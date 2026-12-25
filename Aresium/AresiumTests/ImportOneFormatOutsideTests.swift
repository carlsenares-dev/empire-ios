import Foundation
import Testing
@testable import Aresium

/// Whose files all come in one format meets nothing of what several formats need: over a year, in every way of downloading them, exactly the
/// payments that weren't in a file before are new, and only a payment that comes without its equals of the day is to be checked. The
/// numbers are counted from the made-up life.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportOneFormatOutsideTests {
    private typealias S = SeveralFormats
    private typealias Row = SeveralFormats.Row

    @Test(arguments: S.Format.allCases, ["EUR", "GBP"]) func aYear(_ format: SeveralFormats.Format, home: String) async throws {
        for way in [S.Way.turns, .mixed] {
            let seed = home == "EUR" ? 71 : 72, course = try await S.live(S.pieces(way, [format], seed: seed), S.life(seed: seed), home)
            #expect(course.wrong == nil && course.questions == 0, "\(way): \(course.wrong ?? "")")
        }
    }

    /// One amount on one day in one shop after the other, each in a file of its own, and then all of them: each file's one is new, and to be
    /// checked from the second on, as before; none is taken for another.
    @Test(arguments: S.Format.allCases, ["EUR", "GBP"]) func equalAmountsInFilesOfTheirOwn(_ format: SeveralFormats.Format, home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: S.layouts), january = S.life(1...1), day = "2026-02-10"
        let file = S.file(format, january.map { $0.row(in: format) }, home, name: "january")
        let mine: Set = [try #require(try await desk.brings(file, to: [], new: january.count).result.accountID)]
        let rows = ["Quarz Cafe", "Tavrix Books", "Lumen Fuel"].map { Row(day, -1_250, $0, "Card at \($0)") }
        for (index, row) in rows.enumerated() {
            try await desk.brings(S.file(format, [row], home, name: row.shop), to: mine, new: 1, marked: index == 0 ? 0 : 1)
            #expect(try await desk.checksTruly { _ in 3 } == (index == 0 ? 0 : 1))
        }
        try await desk.brings(S.file(format, rows, home, name: "all"), to: mine, new: 0, known: 3)
        // A fourth beside the others is new, and there is nothing it could be instead.
        try await desk.brings(S.file(format, rows + [Row(day, -1_250, "Quarz Noodles", "Card at Quarz Noodles")], home, name: "four"), to: mine, new: 1, known: 3)
        #expect(try await desk.countedLines().count { $0.hasPrefix(day) } == 4)
    }

    /// The bank writes a name another way from one download to the next: the payment is new and to be checked, as before.
    @Test(arguments: S.Format.allCases) func theBankWritesItAnotherWay(_ format: SeveralFormats.Format) async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: S.layouts)
        let march = (1...9).map { Row(S.day(3, $0), -1_000 - $0, "Quarz Shop \($0)", "Purchase \($0)") }
        let mine: Set = [try #require(try await desk.brings(S.file(format, march, "EUR", name: "march"), to: [], new: 9).result.accountID)]
        let again = march.dropLast() + [Row(march[8].day, march[8].cents, "TAVRIX GMBH", "SAGT DANKE")]
        try await desk.brings(S.file(format, Array(again), "EUR", name: "again"), to: mine, new: 1, known: 8, marked: 1)
        #expect(try await desk.countedLines().count == 10)
    }
}
