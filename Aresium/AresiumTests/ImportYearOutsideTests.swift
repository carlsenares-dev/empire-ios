import Foundation
import Testing
@testable import Aresium

// A year of one made-up person's account, imported the ways people do it: month by month, with a week's overlap, by quarter, and
// the whole year. No file of it is a reason to stop, and the year adds up to its bookings each time.

/// The account's bookings of 2025: a salary, the rent, bills on their days, about 50 purchases a month, two of them twice on one day,
/// one paid back, and one or two that the bank shows only after the month is over.
nonisolated enum OrdinaryYear {
    struct Entry: Sendable {
        let booking: OutsideBooking
        let month: Int
        /// It is in no file made before the 2nd of the next month.
        var isLate = false
    }

    static func entries(_ code: String) -> [Entry] {
        var number: UInt64 = 20_250_101
        /// The next of a fixed row of numbers below `end`.
        func next(_ end: Int) -> Int {
            number = (number &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407)
            return Int((number >> 33) % UInt64(end))
        }
        let bills: [(day: Int, shop: String, text: String, cents: Int)] = [
            (1, "Quarzway Homes", "Rent", -65_000), (3, "Tavrix Mobile", "Phone", -1_500), (5, "Quarz Energy", "Power", -6_200),
            (8, "Lumen Stream", "Films", -1_099), (12, "Quarz Broadband", "Internet", -2_350), (15, "Tavrix Gym", "Membership", -2_990),
            (18, "Lumen News", "Paper", -799), (25, "Quarz Bank", "Monthly fee", -500), (28, "Lumen Works", "Salary", 245_000),
        ]
        let shops = ["Quarz Grocer", "Quarz Cafe", "Tavrix Books", "Lumen Garden", "Quarz Kiosk", "Tavrix Bakery", "Lumen Fuel", "Quarz Pharmacy",
                     "Tavrix Trains", "Lumen Cinema", "Quarz Noodles", "Tavrix Hardware"]
        let lengths = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        var entries: [Entry] = []
        for (index, length) in lengths.enumerated() {
            let month = index + 1
            func add(_ day: Int, _ cents: Int, _ shop: String, _ text: String, isLate: Bool = false) {
                entries.append(Entry(booking: OutsideBooking(String(format: "2025-%02d-%02d", month, day), cents, shop, text, code), month: month, isLate: isLate))
            }
            for bill in bills { add(bill.day, bill.cents, bill.shop, bill.text) }
            for place in 0..<44 {
                let day = place < 2 ? length : 1 + next(length), cents = -(150 + next(7_500)), shop = shops[next(shops.count)]
                add(day, cents, shop, "Card \(month * 100 + place)")
                // Two equal purchases on one day, twice a month.
                if place == 10 || place == 20 { add(day, cents, shop, "Card \(month * 100 + place)") }
                if place == 5 { add(min(day + 3, length), -cents, shop, "Refund \(month * 100 + place)") }
            }
            for late in 0..<(month % 2 == 0 ? 1 : 2) {
                add(length - 4 + late, -(2_000 + month * 10 + late), "Tavrix Trains", "Late \(month * 100 + late)", isLate: true)
            }
        }
        // As a bank lists them.
        return entries.enumerated().sorted { ($0.element.booking.day, $0.offset) < ($1.element.booking.day, $1.offset) }.map(\.element)
    }

    enum Way: String, Sendable { case months, overlapping, quarters, year }

    /// Which entries each file has. Files are made on the 1st of the next month, when that month's late ones are still missing;
    /// `months` are the bank's "new since the last file", with the late ones of the month before.
    static func files(_ way: Way, _ entries: [Entry]) -> [[Int]] {
        func isThere(_ entry: Entry, after month: Int) -> Bool { entry.month < month || (entry.month == month && !entry.isLate) }
        return switch way {
        case .months:
            (1...12).map { month in
                entries.indices.filter { entries[$0].month == month ? !entries[$0].isLate : entries[$0].month == month - 1 && entries[$0].isLate }
            }
        case .overlapping:
            (1...12).map { month in
                // From a week before the month.
                let start = month == 1 ? "2025-01-01" : String(format: "2025-%02d-%02d", month - 1, month - 1 == 2 ? 22 : 24)
                return entries.indices.filter { entries[$0].booking.day >= start && isThere(entries[$0], after: month) }
            }
        case .quarters:
            (1...4).map { quarter in
                entries.indices.filter { (entries[$0].month + 2) / 3 == quarter && isThere(entries[$0], after: quarter * 3) }
            }
        case .year: [Array(entries.indices)]
        }
    }

    nonisolated struct Life: Sendable, CustomTestStringConvertible {
        let isStatement: Bool, ways: [Way]
        var testDescription: String { (isStatement ? "CAMT: " : "CSV: ") + ways.map(\.rawValue).joined(separator: ", ") }
    }
    /// Each begins with an empty store.
    static let lives: [Life] = [false, true].flatMap { isStatement in
        [[Way.months, .overlapping, .quarters, .year], [.overlapping, .year], [.quarters, .months], [.year, .overlapping]].map { Life(isStatement: isStatement, ways: $0) }
    }

    /// Imports the year as `life` says and compares every file and the sums with the bookings.
    @MainActor static func live(_ life: Life, _ code: String) async throws {
        let entries = entries(code), desk = try await OutsideDesk.open(code, layouts: [OutsideFiles.layout()])
        #expect((680...740).contains(entries.count) && entries.count { $0.isLate } == 18)
        var seen: Set<Int> = [], stops: [String] = [], count = 0
        for way in life.ways {
            for (index, file) in files(way, entries).enumerated() {
                let name = "\(way.rawValue) \(index + 1)", bookings = file.map { entries[$0].booking }
                let new = file.filter { !seen.contains($0) }.count
                if let window = try await desk.opens(life.isStatement ? OutsideFiles.camt(bookings, name: name) : OutsideFiles.table(bookings, name: name)) {
                    if count == 0 { await desk.pick(account: .new("Mine"), in: window) }
                    if desk.isStopped(window) { stops.append("\(name): \(window.stop.map { "\($0)" } ?? "no account")") }
                    #expect(code != "EUR" && !life.isStatement, "\(name): nothing is open")
                    try await desk.yes(window)
                }
                count += 1
                seen.formUnion(file)
                let result = try #require(desk.result(of: name))
                #expect(result.added == new && result.already == file.count - new && result.changedAmount == 0, "\(name)")
            }
            // Each month adds up to what the files so far have.
            var months: [String: Int] = [:], expected: [String: Int] = [:]
            for payment in try await desk.payments() {
                months[String(payment.bookingDate.prefix(7)), default: 0] += NSDecimalNumber(decimal: try #require(Decimal(string: payment.amount)) * 100).intValue
            }
            for index in seen { expected[String(entries[index].booking.day.prefix(7)), default: 0] += entries[index].booking.cents }
            #expect(months == expected, "\(way)")
            #expect(try await desk.lines() == seen.map { entries[$0].booking }.lines(), "\(way)")
        }
        #expect(stops.isEmpty, "\(stops.count) of \(count) files were stopped: \(stops)")
        #expect(try await desk.phone.ledger.accounts().count == 1)
        // What the first screen adds up.
        let dashboard = try await desk.phone.dashboard(language: .english)
        let sum = seen.reduce(0) { $0 + entries[$1].booking.cents }
        #expect(Int(((dashboard.total.income - dashboard.total.expense) * 100).rounded()) == sum)
    }
}

@MainActor @Suite(.serialized, .ownHomeCurrency)
struct ImportYearEurosOutsideTests {
    @Test(arguments: OrdinaryYear.lives) func anOrdinaryYearIsNeverStopped(_ life: OrdinaryYear.Life) async throws { try await OrdinaryYear.live(life, "EUR") }
}

@MainActor @Suite(.serialized, .ownHomeCurrency)
struct ImportYearPoundsOutsideTests {
    @Test(arguments: OrdinaryYear.lives) func anOrdinaryYearIsNeverStopped(_ life: OrdinaryYear.Life) async throws { try await OrdinaryYear.live(life, "GBP") }
}

@MainActor @Suite(.serialized, .ownHomeCurrency)
struct ImportYearDollarsOutsideTests {
    @Test(arguments: OrdinaryYear.lives) func anOrdinaryYearIsNeverStopped(_ life: OrdinaryYear.Life) async throws { try await OrdinaryYear.live(life, "USD") }
}

/// The nearest year that isn't ordinary: how many late bookings a month's file can bring without a word.
@MainActor @Suite(.serialized, .ownHomeCurrency)
struct ImportLateMonthsOutsideTests {
    /// February's file, "new since the last one", with bookings of the end of January. Two are quiet. Three with nothing known beside them
    /// ask once; with a week's overlap they don't.
    @Test(arguments: ["EUR", "GBP"], [2, 3]) func lateOnesOfTheMonthBefore(home: String, count: Int) async throws {
        let year = OrdinaryYear.entries(home).filter { !$0.isLate }
        let january = year.filter { $0.month == 1 }.map(\.booking), february = year.filter { $0.month == 2 }.map(\.booking)
        let late = (0..<count).map { OutsideBooking("2025-01-\(26 + $0)", -(9_100 + $0), "Tavrix Trains", "Late \($0)", home) }
        for overlaps in [true, false] {
            let desk = try await OutsideDesk.open(home, layouts: [OutsideFiles.layout()])
            try await desk.fits(OutsideFiles.table(january, name: "january"), added: january.count, to: .new("Mine"))
            let known = overlaps ? january.filter { $0.day >= "2025-01-25" } : []
            let file = OutsideFiles.table(known + late + february, name: "february")
            if count == 3 && !overlaps {
                let window = try await desk.stops(file)
                #expect(window.stop?.knownDays.map { [$0.missing, $0.rows] } == [3, 3])
                try await desk.yes(window)
            } else {
                try await desk.fits(file, added: count + february.count, already: known.count, late: count)
            }
            #expect(try await desk.lines() == (january + late + february).lines())
        }
    }
}
