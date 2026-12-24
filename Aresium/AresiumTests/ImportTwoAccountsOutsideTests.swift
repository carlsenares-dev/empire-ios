import Foundation
import Testing
@testable import Aresium

// Two real bank accounts of one made-up person, at one bank or at two: a salary, the rent, money moved between them, the same fee
// on the same day, two equal purchases on a day, money back. Three or four files of them come in every order: numbered statements
// and tables without a number, over periods that overlap. Every question is answered as somebody answers who knows which account a
// file is from. Then every real payment counts once and is in its own account. The sums come from the bookings.

nonisolated enum TwoAccounts {
    typealias F = OutsideFiles
    typealias B = OutsideBooking

    nonisolated enum Real: Int, CaseIterable, Sendable {
        case everyday, household
        var name: String { self == .everyday ? "Everyday" : "Household" }
        var number: String { Build47Store.ibans[rawValue] }
    }

    /// Whose tables look alike: both accounts' at one bank the app knows, both in one table it only learnt, or neither.
    nonisolated enum Banks: CaseIterable, Sendable {
        case oneBank, oneTable, two

        func isBanksOwn(_ real: Real) -> Bool { self == .oneBank || self == .two && real == .everyday }
    }

    /// Numbers that look random, the same ones each time.
    nonisolated struct Numbers {
        var state: UInt64
        mutating func next(_ end: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(end))
        }
        mutating func shuffle<T>(_ all: [T]) -> [T] {
            var all = all
            for index in all.indices.dropFirst().reversed() { all.swapAt(index, next(index + 1)) }
            return all
        }
    }

    // MARK: the bookings

    nonisolated struct Entry: Sendable { let real: Real, booking: B }

    /// Six months of both accounts.
    static func entries(_ code: String) -> [Entry] {
        var numbers = Numbers(state: 20_260_101), entries: [Entry] = []
        let shops = ["Quarz Grocer", "Quarz Cafe", "Tavrix Books", "Lumen Garden", "Tavrix Bakery", "Lumen Fuel", "Quarz Noodles", "Tavrix Trains"]
        for month in 1...6 {
            func add(_ real: Real, _ day: Int, _ cents: Int, _ shop: String, _ text: String) {
                entries.append(Entry(real: real, booking: B(String(format: "2026-%02d-%02d", month, day), cents, shop, text, code)))
            }
            add(.everyday, 1, -65_000, "Quarzway Homes", "Rent")
            add(.everyday, 28, 245_000, "Lumen Works", "Salary")
            add(.household, 3, -6_200, "Quarz Energy", "Power")
            add(.household, 16, -2_990, "Quarz Broadband", "Internet")
            // Moved from one to the other, and the same fee in both.
            add(.everyday, 5, -30_000, "Alex Example", "Household money")
            add(.household, 5, 30_000, "Alex Example", "Household money")
            for real in Real.allCases { add(real, 25, -500, "Quarz Bank", "Monthly fee") }
            // The same coffee paid from both.
            if month % 2 == 1 { for real in Real.allCases { add(real, 11, -320, "Quarz Cafe", "Coffee") } }
            for real in Real.allCases {
                for place in 0..<4 {
                    let day = 1 + numbers.next(28), cents = -(150 + numbers.next(7_500)), shop = shops[numbers.next(shops.count)]
                    add(real, day, cents, shop, "Card \(month)\(place)")
                    // Two equal purchases on one day, and one paid back, on the same day or later.
                    if place == 0, month % 2 == real.rawValue { add(real, day, cents, shop, "Card \(month)\(place)") }
                    if place == 1 { add(real, min(28, day + 3 * (month % 2)), -cents, shop, "Refund \(month)\(place)") }
                }
            }
        }
        return entries.enumerated().sorted { ($0.element.booking.day, $0.offset) < ($1.element.booking.day, $1.offset) }.map(\.element)
    }

    // MARK: the files

    /// One file: an account's bookings of some half months, 0 to 11, as its statement or its table; `isLong`: and of two days more.
    nonisolated struct Piece: Hashable, Sendable, CustomStringConvertible {
        nonisolated enum Format: Sendable { case statement, mt940, table }
        let real: Real, format: Format, halves: ClosedRange<Int>, isLong: Bool

        var from: String { String(format: "2026-%02d-%@", halves.lowerBound / 2 + 1, halves.lowerBound % 2 == 0 ? "01" : "15") }
        var to: String {
            let month = halves.upperBound / 2 + 1, isFirst = halves.upperBound % 2 == 0
            return isLong && !isFirst ? String(format: "2026-%02d-02", month + 1) : String(format: "2026-%02d-%@", month, isLong ? "16" : isFirst ? "14" : "31")
        }
        func sharesDays(with other: Piece) -> Bool { from <= other.to && other.from <= to }
        var description: String { "\(real.name) \(format) \(from.dropFirst(5))…\(to.dropFirst(5))" }

        func file(_ bookings: [B], _ banks: Banks, respelled: Bool, name: String) -> ImportFile {
            // The bank's statement writes a shop another way than its table.
            let written = respelled && format != .table ? bookings.map { B($0.day, $0.cents, "QZ*\($0.shop.uppercased()) 4711", $0.text, $0.code) } : bookings
            return switch format {
            case .statement: F.camt(written, number: real.number, name: name)
            case .mt940: F.mt940(written, code: bookings[0].code ?? "EUR", number: real.number, name: name)
            case .table: banks.isBanksOwn(real) ? F.bank(written, name: name) : F.table(written, name: name)
            }
        }
    }

    /// The set with this number: at least one account's statement and table share days, and most have files of both accounts.
    static func pieces(_ count: Int, set: Int) -> [Piece] {
        var numbers = Numbers(state: UInt64(7_919 * (set + 1) + count)), chosen: [Piece] = []
        _ = numbers.next(2)
        while true {
            chosen = (0..<count).map { _ in
                let real: Real = numbers.next(5) < 3 ? .everyday : .household, format: Piece.Format = [.statement, .mt940, .table, .table][numbers.next(4)]
                let first = numbers.next(11), length = numbers.next(6)
                return Piece(real: real, format: format, halves: first...min(11, first + length), isLong: numbers.next(2) == 0)
            }
            let sharesDays = chosen.contains { one in
                chosen.contains { $0.real == one.real && ($0.format == .table) != (one.format == .table) && $0.sharesDays(with: one) }
            }
            if sharesDays, Set(chosen).count == count, set % 3 == 2 || Set(chosen.map(\.real)).count == 2 { return chosen }
        }
    }

    static func orders<T>(_ all: [T]) -> [[T]] {
        guard all.count > 1 else { return [all] }
        return all.indices.flatMap { index in
            var rest = all
            let first = rest.remove(at: index)
            return orders(rest).map { [first] + $0 }
        }
    }

    // MARK: importing them

    nonisolated enum End: Equatable {
        case right
        /// One bank account is stored as two, and payments they share were too few for a question: counted so often too much.
        case tooFewToAsk(Int)
        /// In euros the only account that took such tables gets the other account's too, without a question.
        case otherAccountUnasked
        case wrong(String)
    }

    nonisolated struct Course {
        var end = End.right
        var questions: [[OutsideQuestion]] = []
        /// How many payments had to be told apart afterwards.
        var checks = 0
    }

    @MainActor static func live(_ order: [Piece], _ banks: Banks, _ code: String, respelled: Bool) async throws -> Course {
        let entries = entries(code), desk = try await OutsideDesk.open(code, layouts: [F.layout()])
        var course = Course(), accounts: [String: Real] = [:], seen: Set<Int> = [], allowed = 0

        func lines(_ real: Real, _ rows: some Collection<Int>) -> [String: Int] {
            rows.filter { entries[$0].real == real }.reduce(into: [:]) { $0[entries[$1].booking.line(), default: 0] += 1 }
        }
        for (place, piece) in order.enumerated() {
            let rows = entries.indices.filter { entries[$0].real == piece.real && (piece.from...piece.to).contains(entries[$0].booking.day) }
            let bookings = rows.map { entries[$0].booking }, name = "\(place) \(piece)", file = bookings.lines()
            let before = try await desk.counted(), imports = try await desk.phone.ledger.importRecords()
            let mine = Set(accounts.filter { $0.value == piece.real }.keys)
            func wrong(_ what: String) -> Course { course.end = .wrong("\(name): \(what)"); return course }

            let taken: (asked: [OutsideQuestion], result: PhoneImportResult)
            do { taken = try await desk.givesTruly(piece.file(bookings, banks, respelled: respelled, name: name), mine, name: piece.real.name) }
            catch let stuck as OutsideDesk.Stuck { return wrong(stuck.description) }
            let (asked, result) = taken
            course.questions.append(asked)
            seen.formUnion(rows)
            guard let account = result.accountID else { return wrong("no account") }
            if accounts[account] == nil { accounts[account] = piece.real }

            // The account.
            if accounts[account] != piece.real {
                let kind = try await desk.record(name).fileAccount, others = Set(imports.filter { ($0.fileAccount ?? $0.account) == kind }.map(\.account))
                guard code == "EUR", asked.isEmpty, piece.format == .table, others == [account] else { return wrong("it went to the other account after \(asked)") }
                course.end = .otherAccountUnasked
                return course
            }

            // The questions: each other account with enough of the file is asked about, and no other one.
            func showsAnotherNumber(_ other: String) -> Bool {
                let numbers = Set(imports.filter { $0.account == other }.compactMap(\.fileAccount).filter { $0.hasPrefix("iban:") })
                return piece.format != .table && !numbers.isEmpty && !numbers.contains("iban:" + piece.real.number)
            }
            for question in asked {
                guard let other = question.other else { continue }
                let begins = if case .sameAccount = question { true } else { false }
                let overlap = OutsideOverlap(file, own: begins ? [] : before[account] ?? [], other: before[other] ?? [])
                if !overlap.asks || showsAnotherNumber(other) { return wrong("asked about \(other), which has \(overlap)") }
            }
            let isLeavingOut = asked.contains { if case .samePayments = $0 { true } else { false } }
            for (other, stored) in before where other != account && !asked.contains(where: { $0.other == other }) {
                let overlap = OutsideOverlap(file, own: before[account] ?? [], other: stored)
                if overlap.asks, !showsAnotherNumber(other), !isLeavingOut { return wrong("not asked about \(other), which has \(overlap)") }
                if accounts[other] == piece.real { allowed += overlap.there }
            }

            // The payments.
            course.checks += try await desk.checksTruly { payment in
                accounts[payment.account].map { lines($0, seen)[(try? desk.line(payment)) ?? "", default: 0] } ?? 0
            }
            var stored: [Real: [String: Int]] = [:]
            for (id, rows) in try await desk.counted() {
                guard let real = accounts[id] else { return wrong("an account nobody made: \(id)") }
                let own = rows.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }, known = lines(real, seen)
                let twice = own.filter { $0.value > known[$0.key, default: 0] }
                if !twice.isEmpty { return wrong("\(twice.count) payments count twice in one account, such as \(twice.keys.min() ?? "")") }
                stored[real, default: [:]].merge(own) { $0 + $1 }
            }
            var tooMuch = 0
            for real in Real.allCases {
                for (line, count) in lines(real, seen) {
                    let there = stored[real]?[line] ?? 0
                    if there < count { return wrong("lost: \(line) is there \(there) times instead of \(count)") }
                    tooMuch += there - count
                }
            }
            if tooMuch > allowed { return wrong("\(tooMuch) payments count twice, \(allowed) of them were too few to ask, after \(asked)") }
            course.end = tooMuch > 0 ? .tooFewToAsk(tooMuch) : .right
        }
        return course
    }

    /// Every order of the set's files. Prints the ones in which knowing better isn't enough.
    @MainActor static func everyOrder(_ count: Int, set: Int, _ banks: Banks, _ code: String, respelled: Bool = false) async throws {
        var ends: [String: Int] = [:], questions: [Int] = [], checks = 0, wrong: [String] = []
        let all = orders(pieces(count, set: set)), title = "\(code) \(banks) \(count)/\(set)\(respelled ? " respelled" : "")"
        for order in all {
            let course = try await live(order, banks, code, respelled: respelled), way = order.map(\.description).joined(separator: " → ")
            questions.append(course.questions.joined().count { $0 != .yes })
            checks += course.checks
            switch course.end {
            case .right: ends["right", default: 0] += 1
            case let .tooFewToAsk(count):
                ends["too few to ask", default: 0] += 1
                print("LIMIT \(title): \(count) twice, too few to ask: \(way)")
            case .otherAccountUnasked:
                ends["other account unasked", default: 0] += 1
                print("LIMIT \(title): in the other account, unasked: \(way)")
            case let .wrong(what):
                ends["wrong", default: 0] += 1
                wrong.append("\(way): \(what)")
            }
        }
        print("ENDS \(title): \(all.count) orders, \(ends.sorted { $0.key < $1.key }), questions \(questions.sorted()), payments to check \(checks)")
        #expect(wrong.isEmpty, "\(wrong.count) of \(all.count) orders. \(wrong.prefix(3).joined(separator: " | "))")
    }
}

@MainActor @Suite(.serialized, .ownHomeCurrency)
struct ImportTwoAccountsEurosOutsideTests {
    @Test(arguments: TwoAccounts.Banks.allCases, [6, 7, 9, 14, 21, 24, 28, 36]) func threeFiles(_ banks: TwoAccounts.Banks, set: Int) async throws {
        try await TwoAccounts.everyOrder(3, set: set, banks, "EUR")
    }
    @Test(arguments: TwoAccounts.Banks.allCases) func fourFiles(_ banks: TwoAccounts.Banks) async throws {
        try await TwoAccounts.everyOrder(4, set: 1, banks, "EUR")
    }
}

@MainActor @Suite(.serialized, .ownHomeCurrency)
struct ImportTwoAccountsPoundsOutsideTests {
    @Test(arguments: TwoAccounts.Banks.allCases, [3, 9, 17, 21, 28]) func threeFiles(_ banks: TwoAccounts.Banks, set: Int) async throws {
        try await TwoAccounts.everyOrder(3, set: set, banks, set % 2 == 0 ? "USD" : "GBP")
    }
    @Test(arguments: TwoAccounts.Banks.allCases) func fourFiles(_ banks: TwoAccounts.Banks) async throws {
        try await TwoAccounts.everyOrder(4, set: 6, banks, "GBP")
    }
}

/// The same with a bank whose statement writes the shops another way than its table.
@MainActor @Suite(.serialized, .ownHomeCurrency)
struct ImportTwoSpellingsOutsideTests {
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    /// One account whose table and statement take turns, each with days the other one brought. The first statement is asked about; after that
    /// every payment is there once, though the two write the shop, or the shop and the text, another way.
    @Test(arguments: ["EUR", "GBP"], [false, true]) func inTurn(home: String, textToo: Bool) async throws {
        let all = (0..<100).map { B(String(format: "2026-%02d-%02d", 3 + $0 / 28, $0 % 28 + 1), -(1_000 + $0 * 13), "Quarz Shop \($0)", "Purchase \($0)", home) }
        let desk = try await OutsideDesk.open(home)
        var mine: Set<String> = [], asked: [OutsideQuestion] = [], checks: [Int] = [], last = 0
        for (index, days) in [0..<20, 10..<34, 26..<50, 40..<70, 60..<90, 80..<100].enumerated() {
            let written = all[days].map { B($0.day, $0.cents, "QZ*\($0.shop.uppercased()) 4711", textToo ? "Card payment" : $0.text, home) }
            let file = index % 2 == 0 ? F.bank(Array(all[days]), name: "\(index)") : F.camt(written, name: "\(index)")
            let taken = try await desk.givesTruly(file, mine)
            asked += taken.asked.filter { $0 != .yes }
            mine.insert(try #require(taken.result.accountID))
            last = days.upperBound
            checks.append(try await desk.checksTruly { _ in 1 })
            #expect(try await desk.countedLines() == all[0..<last].map(\.self).lines(), "\(index): \(taken.result.added) new, \(taken.result.already) there")
        }
        #expect(checks.allSatisfy { $0 == 0 }, "\(checks)")
        #expect(asked == mine.map { .sameAccount($0, found: 10) } && mine.count == 1)
    }

    @Test(arguments: ["EUR", "GBP"], [7, 8, 9, 13, 21, 29]) func threeFiles(home: String, set: Int) async throws {
        try await TwoAccounts.everyOrder(3, set: set, set % 3 == 0 ? .two : .oneBank, home, respelled: true)
    }
}
