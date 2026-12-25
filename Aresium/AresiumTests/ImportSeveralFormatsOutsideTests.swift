import Foundation
import Testing
@testable import Aresium

// A year of one account whose files come in two formats or three, in every way people download them: by turns, each month in all of them,
// by quarter, or some months in any order, and the whole year at the end. The bank's statement and its tables write most payments
// differently. After every file each real payment counts once, one Yes for each new kind of file is all that is asked, and the
// numbers shown before a save are the ones that are saved. What must be there is counted from the made-up life (`SeveralFormats`).

nonisolated extension SeveralFormats {
    nonisolated struct Year: Sendable, CustomTestStringConvertible {
        let formats: [Format], way: Way, seed: Int
        var movesAfter: Int?
        var testDescription: String {
            "\(way) \(seed): \(formats.map(\.rawValue).joined(separator: ", "))\(movesAfter.map { ", a backup after \($0) files" } ?? "")"
        }
    }

    /// Without the account's number in the tables, with it, and three formats.
    static let mixes: [[Format]] = [[.statement, .table], [.statement, .numberedTable], [.table, .statement, .other], [.mt940, .numberedOther, .table]]

    /// `seed`: another life and another order for each currency.
    static func years(_ seed: Int) -> [Year] {
        mixes.flatMap { formats in
            [Year(formats: formats, way: .turns, seed: seed), Year(formats: formats, way: .quarters, seed: seed + 1, movesAfter: 3)]
                + (2...3).map { Year(formats: formats, way: .mixed, seed: seed + $0, movesAfter: $0 == 3 ? 7 : nil) }
        } + mixes.prefix(2).map { Year(formats: $0, way: .both, seed: seed + 5) }
    }

    @MainActor static func lives(_ year: Year, _ home: String) async throws {
        let pieces = pieces(year.way, year.formats, seed: year.seed), course = try await live(pieces, life(seed: year.seed), home, movesAfter: year.movesAfter)
        #expect(course.wrong == nil && !course.isStoredAsTwo, "\(course.wrong ?? "stored as two")")
        if course.wrong == nil {
            #expect(course.files == pieces.count && course.looks >= pieces.count - 3, "\(course.looks) of \(course.files) could be looked at")
            #expect(course.questions == Set(year.formats.map(\.kind)).count - 1)
        }
    }
}

@MainActor @Suite(.serialized, .ownHomeCurrency)
struct ImportSeveralFormatsEurosOutsideTests {
    @Test(arguments: SeveralFormats.years(10)) func aYear(_ year: SeveralFormats.Year) async throws { try await SeveralFormats.lives(year, "EUR") }
}

@MainActor @Suite(.serialized, .ownHomeCurrency)
struct ImportSeveralFormatsPoundsOutsideTests {
    @Test(arguments: SeveralFormats.years(30)) func aYear(_ year: SeveralFormats.Year) async throws { try await SeveralFormats.lives(year, "GBP") }
}

@MainActor @Suite(.serialized, .ownHomeCurrency)
struct ImportSeveralFormatsDollarsOutsideTests {
    @Test(arguments: SeveralFormats.years(50)) func aYear(_ year: SeveralFormats.Year) async throws { try await SeveralFormats.lives(year, "USD") }
}

/// Three months in four files that overlap in some way, in each order they can be given in.
nonisolated extension SeveralFormats {
    /// Four files of half a month to three, each format once and then any; made at once or a month later.
    private static func files(_ formats: [Format], seed: Int) -> [Piece] {
        var numbers = TwoAccounts.Numbers(state: UInt64(104_729 * (seed + 1)))
        _ = numbers.next(2)
        let all = formats + (formats.count..<4).map { _ in formats[numbers.next(formats.count)] }
        return all.map { format in
            let first = numbers.next(4), last = min(5, first + 1 + numbers.next(4))
            return Piece(format: format, from: day(first / 2 + 1, first % 2 == 0 ? 1 : 15), to: day(last / 2 + 1, last % 2 == 0 ? 14 : 31),
                         made: last / 2 + 1 + numbers.next(2))
        }
    }

    @MainActor static func everyOrder(_ formats: [Format], seed: Int, _ home: String, byHand: Bool = false) async throws {
        let files = files(formats, seed: seed), life = life(1...4, seed: seed)
        var wrong: [String] = [], apart = 0, right = 0
        for order in TwoAccounts.orders(files) {
            // Where only tables can be picked by hand, the statement comes first.
            if byHand, order.first?.format.hasNumber != true { continue }
            let course = try await live(order, life, home, byHand: byHand)
            if let what = course.wrong { wrong.append("\(order.map(\.description).joined(separator: " → ")): \(what)") }
            else if course.isStoredAsTwo { apart += 1 } else { right += 1 }
        }
        print("ORDERS \(home) \(formats.map(\.rawValue)) \(seed): \(right) right, \(apart) with too few to ask, \(wrong.count) wrong")
        #expect(wrong.isEmpty, "\(wrong.count) orders. \(wrong.prefix(3).joined(separator: " | "))")
        #expect(apart <= right + wrong.count)
    }
}

@MainActor @Suite(.serialized, .ownHomeCurrency)
struct ImportFormatOrdersEurosOutsideTests {
    @Test(arguments: zip([[SeveralFormats.Format.statement, .table], [.numberedTable, .statement], [.table, .statement, .other], [.statement, .table]], [1, 1, 1, 2]))
    func everyOrder(_ formats: [SeveralFormats.Format], seed: Int) async throws { try await SeveralFormats.everyOrder(formats, seed: seed, "EUR") }
}

@MainActor @Suite(.serialized, .ownHomeCurrency)
struct ImportFormatOrdersPoundsOutsideTests {
    @Test(arguments: [[SeveralFormats.Format.table, .mt940], [.other, .numberedTable, .statement]], ["GBP", "USD"])
    func everyOrder(_ formats: [SeveralFormats.Format], home: String) async throws {
        try await SeveralFormats.everyOrder(formats, seed: home == "GBP" ? 3 : 4, home)
    }

    /// The account of a new kind of table is picked, also where the files share no day.
    @Test(arguments: zip([[SeveralFormats.Format.statement, .table], [.statement, .other, .table]], ["GBP", "USD"]))
    func pickedByHand(_ formats: [SeveralFormats.Format], home: String) async throws {
        try await SeveralFormats.everyOrder(formats, seed: home == "GBP" ? 5 : 6, home, byHand: true)
    }
}
