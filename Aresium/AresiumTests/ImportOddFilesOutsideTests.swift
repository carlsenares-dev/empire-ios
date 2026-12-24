import Foundation
import Testing
@testable import Aresium

/// Odd files that are real all the same: nothing in them, one line, thousands, days at a year's edge, names over two lines and
/// amounts of nothing. Each booking is stored once and as the window showed it. Everything is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportOddFilesOutsideTests {
    private typealias T = HomeTest
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    // MARK: next to nothing

    /// A file without any booking stores nothing, not even an account or what to add up in, and the next file goes on.
    @Test(arguments: ["empty", "blank", "table", "bank", "paypal", "statement"], [nil, "EUR", "GBP"] as [String?])
    func aFileWithoutBookings(_ kind: String, home: String?) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(home, layouts: [F.layout()]), before = try await desk.phone.export()
            let file = switch kind {
            case "empty": ImportFile(name: "none", data: Data())
            case "blank": ImportFile(name: "none", data: Data("\n\n".utf8))
            case "table": F.table([], name: "none")
            case "bank": F.bank([], name: "none")
            case "paypal": ImportFile(name: "none", data: Data((try UkUsFiles.text("paypal-gb.csv").components(separatedBy: "\n")[0] + "\n").utf8))
            default: F.camt([], name: "none")
            }
            await desk.give(file, F.camt([B("2026-03-01", -100)], name: "next"))
            #expect(desk.imports.question == nil, "there is nothing to ask about")
            #expect(desk.result(of: "none")?.added == 0 && desk.result(of: "next")?.added == 1)
            #expect(try await desk.lines() == ["2026-03-01 -1 GBP"])
            let after = try await desk.phone.export()
            #expect(after.accounts.map(\.id) == ["iban:" + F.iban] && after.imports.map(\.fileName) == ["next"] && after.layouts == before.layouts)
        }
    }

    @Test(arguments: [nil, "EUR", "GBP", "USD"] as [String?]) func oneBooking(home: String?) async throws {
        try await T.open("GB") {
            let bookings = [B("2026-03-04", -1_250, "Quarz Cafe", "Lunch")]
            for file in [F.table(bookings), F.unknown(bookings), F.excel(bookings), F.bank(bookings), F.camt(bookings), F.mt940(bookings)] {
                let desk = try await OutsideDesk.open(home, layouts: file.name == "table.csv" ? [F.layout()] : [])
                #expect(try await desk.take(file).added == 1, "\(file.name)")
                #expect(try await desk.take(file).added == 0, "\(file.name)")
                #expect(try await desk.lines() == bookings.lines(), "\(file.name)")
            }
        }
    }

    // MARK: thousands

    /// 5,000 payments over two years, some of them equal twins of the one before; then the file again, and one that overlaps it.
    @Test(arguments: ["GBP", "EUR"]) func fiveThousandBookings(home: String) async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let start = try #require(calendar.date(from: DateComponents(year: 2024, month: 1, day: 1)))
        func booking(_ index: Int) throws -> B {
            // Every fiftieth is the one before it once more.
            let index = index % 50 == 49 ? index - 1 : index
            let date = try #require(calendar.date(byAdding: .day, value: index / 50 * 6 + index % 50 / 9, to: start))
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            let day = try String(format: "%04d-%02d-%02d", #require(parts.year), #require(parts.month), #require(parts.day))
            let cents = index % 40 == 0 ? 150_000 + index : -(100 + index * 37 % 9_000)
            return B(day, cents, "Quarz Shop \(index % 60)", "Purchase \(index % 7)", home)
        }
        let all = try (0..<5_200).map(booking), first = Array(all.prefix(5_000)), overlap = Array(all.suffix(1_200))
        let desk = try await OutsideDesk.open(home, layouts: [F.layout()])
        #expect(try await desk.take(F.table(first, name: "first"), to: .new("Mine")).added == 5_000)
        #expect(try await desk.lines() == first.lines(open: home))
        let homes = try await desk.homes()
        #expect(homes.count == 5_000)
        #expect(try await desk.take(F.table(first, name: "again")).added == 0)
        let last = try await desk.take(F.table(overlap, name: "overlap"))
        #expect(last.added == 200 && last.already == 1_000)
        #expect(try await desk.lines() == all.lines(open: home))
        let now = try await desk.homes()
        #expect(homes.allSatisfy { now[$0.key] == $0.value })
    }

    // MARK: days

    /// A leap day and the two sides of New Year keep their day, written as in the UK and as in the US.
    @Test(arguments: [("GB", "GBP", ["31/12/2027", "01/01/2028", "29/02/2028"]), ("US", "USD", ["12/31/2027", "01/01/2028", "02/29/2028"])])
    func daysAtTheEdge(region: String, code: String, written: [String]) async throws {
        try await T.open(region) {
            let desk = try await OutsideDesk.open(nil), days = ["2027-12-31", "2028-01-01", "2028-02-29"]
            let header = ["Date", "Name", "Description", "Amount", "Currency"]
            func file(_ indexes: [Int], _ name: String) -> ImportFile {
                ImportFile(name: name, data: F.data([header] + indexes.map { [written[$0], "Quarz Kiosk", "Snack \($0)", "-\($0 + 1).25", code] }, separator: ","))
            }
            try await desk.take(file([0, 1, 2], "all"), to: .new("Mine"))
            let expected = days.enumerated().map { "\($1) -\($0 + 1).25 \(code)" }
            #expect(try await desk.lines() == expected)
            #expect(try await desk.take(file([0, 1], "new year")).added == 0)
            #expect(try await desk.lines() == expected)
        }
    }

    /// December's file and January's share New Year's Eve and New Year's Day.
    @Test(arguments: ["GBP", "EUR"]) func overNewYear(home: String) async throws {
        for hasNumber in [false, true] {
            let desk = try await OutsideDesk.open(home, layouts: [F.layout()])
            let bookings = [B("2026-12-30", -100), B("2026-12-31", -200), B("2027-01-01", -300), B("2027-01-02", -400)]
            func file(_ part: [B], _ name: String) -> ImportFile { hasNumber ? F.mt940(part, name: name) : F.table(part, name: name) }
            try await desk.take(file(Array(bookings.prefix(3)), "december"), to: .new("Mine"))
            #expect(try await desk.take(file(Array(bookings.suffix(3)), "january")).added == 1)
            #expect(try await desk.lines() == bookings.lines())
        }
    }

    /// 29 February in a year without one can't be read: pounds refuse the file whole, euros store the others and count it.
    @Test func aDayThatDoesNotExist() async throws {
        let good = [B("2027-02-27", -100, "Quarz Kiosk", "Snack", "EUR"), B("2027-02-28", -200, "Quarz Kiosk", "Snack", "EUR"), B("2027-03-01", -300, "Quarz Kiosk", "Snack", "EUR")]
        let file = F.table(good + [B("2027-02-29", -400, "Quarz Kiosk", "Snack", "EUR")])
        let pounds = try await OutsideDesk.open("GBP", layouts: [F.layout()]), before = try await pounds.phone.export()
        await pounds.give(file)
        if pounds.imports.question != nil {
            let window = try await pounds.window()
            await pounds.pick(account: .new("Mine"), in: window)
            #expect(!window.canConfirm && window.problem != nil)
        } else {
            #expect(pounds.imports.canRetry)
        }
        #expect(try await pounds.phone.export() == before)

        let euros = try await OutsideDesk.open("EUR", layouts: [F.layout()])
        let result = try await euros.take(file)
        #expect(result.added == 3 && result.skippedBookedCount == 1)
        #expect(try await euros.lines() == good.lines())
    }

    // MARK: names and amounts

    /// A name over two lines, with quotes, semicolons or an emoji is one booking's name, and the next line isn't lost by it.
    @Test(arguments: ["GBP", "EUR"]) func oddNames(home: String) async throws {
        let names = ["Quarz\nKiosk", "Quarz \"Corner\" Kiosk", "Quarz; Kiosk, Ltd", "Café 🥐 Quarz", "Familie 👩‍👩‍👧 Tavrix", "Ärzte & Söhne <Quarz>"]
        let bookings = names.enumerated().map { B("2026-03-0\($0 + 1)", -100 - $0, $1, "Purchase", home) }
        for file in [F.table(bookings), F.unknown(bookings), F.excel(bookings)] {
            let desk = try await OutsideDesk.open(home, layouts: file.name == "table.csv" ? [F.layout()] : [])
            #expect(try await desk.take(file, to: .new("Mine 🥐")).added == names.count, "\(file.name)")
            #expect(try await desk.lines() == bookings.lines(), "\(file.name)")
            let stored = try await desk.payments().sorted { $0.bookingDate < $1.bookingDate }.map { $0.counterparty ?? "" }
            func words(_ name: String) -> [Substring] { name.split(whereSeparator: \.isWhitespace) }
            #expect(stored.map(words) == names.map(words), "\(file.name)")
            #expect(try await desk.take(file).added == 0, "\(file.name)")
            if home == "GBP" { #expect(try await desk.phone.ledger.accounts().map(\.name) == ["Mine 🥐"]) }
        }
    }

    /// A booking of 0.00, such as a waived fee: whether it is stored or not, the window showed the same, and none of the others is
    /// lost or doubled by it.
    @Test(arguments: ["GBP", "EUR"]) func amountsOfNothing(home: String) async throws {
        let others = [B("2026-03-02", -500, "Quarz Bank", "Fee", home), B("2026-03-04", 12_000, "Lumen Works", "Refund", home)]
        let bookings = [others[0], B("2026-03-03", 0, "Quarz Bank", "Fee waived", home), others[1]]
        for file in [F.table(bookings), F.unknown(bookings), F.camt(bookings), F.mt940(bookings, code: home), F.bank(bookings)] {
            let desk = try await OutsideDesk.open(home, layouts: file.name == "table.csv" ? [F.layout()] : [])
            await desk.give(file)
            if desk.imports.question != nil {
                let window = try await desk.window(), shown = try #require(window.question?.content, "\(file.name): \(window.problem ?? "")")
                try await desk.yes(window)
                let shownLines = shown.payments.map { B.line($0.day, Decimal(string: $0.amount) ?? -1, $0.currency) }.sorted()
                #expect(try await desk.lines() == shownLines)
            }
            #expect(desk.result(of: file.name)?.failed == false, "\(file.name)")
            let stored = try await desk.lines()
            #expect(stored.filter { !$0.contains(" 0 ") } == others.lines(), "\(file.name)")
            #expect(try await desk.take(file).added == 0, "\(file.name)")
            #expect(try await desk.lines() == stored, "\(file.name)")
        }
    }
}
