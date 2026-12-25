import Foundation
import Testing
@testable import Aresium

/// PayPal's file beside what is stored: its payments are never there twice, never with another day or amount unseen, and a file
/// that isn't whole leaves nothing in pounds or dollars. The files are made up; what they hold is counted from their rows.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportPaypalOutsideTests {
    private typealias T = HomeTest
    private typealias B = OutsideBooking
    private typealias U = UkUsFiles

    /// The payments of PayPal's file, from its cells: day first in the UK, month first in the US.
    private static func bookings(_ file: ImportFile, monthFirst: Bool = false) throws -> [String] {
        let rows = try cells(file), header = rows[0]
        let columns = try ["Date", "Net", "Currency"].map { try #require(header.firstIndex(of: $0)) }
        return try rows.dropFirst().map { row in
            let parts = row[columns[0]].split(separator: "/").map(String.init)
            let day = [parts[2], parts[monthFirst ? 0 : 1], parts[monthFirst ? 1 : 0]].joined(separator: "-")
            let amount = try #require(Decimal(string: row[columns[1]].replacingOccurrences(of: ",", with: "")))
            return B.line(day, amount, row[columns[2]])
        }.sorted()
    }

    /// The cells of a file whose every cell is quoted, without quotes inside.
    private static func cells(_ file: ImportFile) throws -> [[String]] {
        let text = try #require(String(data: file.data, encoding: .utf8)).replacingOccurrences(of: "\u{FEFF}", with: "")
        return text.split(whereSeparator: \.isNewline).map { line in
            line.dropFirst().dropLast().components(separatedBy: "\",\"")
        }
    }

    /// The rows of PayPal's file for these lines only.
    private static func only(_ name: String, _ keeps: (String) -> Bool) throws -> ImportFile {
        let lines = try U.text(name).components(separatedBy: "\n").filter { !$0.isEmpty }
        return ImportFile(name: name, data: Data((([lines[0]] + lines.dropFirst().filter(keeps)).joined(separator: "\n") + "\n").utf8))
    }

    /// PayPal's short file as an earlier version stored it, a table like any other, with these days.
    private static func store(_ rows: [(day: String, amount: String)], name: String, in desk: OutsideDesk) async throws {
        let header = try U.cells("paypal-gb-short.csv")[0]
        let payments = rows.enumerated().map { index, row in
            var cells = Dictionary(uniqueKeysWithValues: header.map { ($0, JSONValue.string("")) })
            (cells["Date"], cells["Amount"]) = (.string(row.day), .string(row.amount))
            return BankTxn(externalId: "\(name)-\(index)", bookingDate: row.day, amount: row.amount, currency: "GBP",
                           description: "Express Checkout Payment", counterparty: "Quarzkeramik", raw: .object(cells))
        }
        try await desk.phone.ledger.add(BankFile(format: "csv", transactions: payments, tables: [FileTable(header: header, separator: ",")]),
                                        account: LedgerAccount(id: "layout:short", name: "Short"), fileName: name)
    }

    private static func wasRefused(_ desk: OutsideDesk, _ name: String) -> Bool {
        desk.imports.canRetry && desk.imports.question == nil && desk.result(of: name)?.refusal != nil && desk.result(of: name)?.added == 0
    }

    // MARK: twice and overlapping

    @Test(arguments: [nil, "EUR", "GBP", "USD"] as [String?], [false, true]) func everyPaymentIsStoredOnce(home: String?, secondFirst: Bool) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(home)
            let files = try ["paypal-gb.csv", "paypal-gb.2.csv"].map { try U.file($0) }
            let all = try files.map { try Self.bookings($0) }
            #expect(all.map(\.count) == [29, 11])
            // Five rows, of 20 and 23 October, are in both files.
            let shared = try Self.bookings(try Self.only("paypal-gb.2.csv") { $0.contains("/10/2026") })
            #expect(shared.count == 5)
            var both = all[0] + all[1]
            for line in shared { both.remove(at: try #require(both.firstIndex(of: line))) }
            for file in (secondFirst ? files.reversed() : files) + files { try await desk.take(file) }
            #expect(try await desk.lines() == both.sorted() && both.count == 35)
            #expect(Set(try await desk.homes().values) == ["paypal"])
        }
    }

    // MARK: full and short

    /// PayPal's short file is refused, whether or not the full one is stored, and in every form.
    @Test(arguments: ["GBP", "EUR"], [false, true]) func shortAfterFull(home: String, hasFull: Bool) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(home)
            if hasFull { try await desk.take(U.file("paypal-gb.csv")) }
            let before = try await desk.phone.export()
            for file in [try U.file("paypal-gb-short.csv"), try U.file("paypal-gb-15.csv"), .workbook([try U.cells("paypal-gb-short.csv")], name: "short.xlsx"),
                         .zip([("short.csv", try U.file("paypal-gb-short.csv").data)], name: "short.zip")] {
                await desk.give(file)
                #expect(desk.imports.question == nil && desk.result(of: file.name)?.failed == true, "\(file.name)")
                #expect(try await desk.phone.export() == before, "\(file.name)")
                desk.imports.discard()
            }
        }
    }

    nonisolated struct Stored: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let days: [String]
        let stops: Bool
    }
    /// The full file is from 8 September to 23 October 2026.
    nonisolated static let shorts: [Stored] = [
        Stored(testDescription: "inside", days: ["2026-09-14", "2026-10-05"], stops: true),
        Stored(testDescription: "ends on its first day", days: ["2026-08-20", "2026-09-08"], stops: true),
        Stored(testDescription: "begins on its last day", days: ["2026-10-23", "2026-11-20"], stops: true),
        Stored(testDescription: "all around it", days: ["2026-06-20", "2026-12-20"], stops: true),
        Stored(testDescription: "day and month swapped", days: ["2026-05-10"], stops: true),
        Stored(testDescription: "one of its days shows the order", days: ["2026-06-20", "2026-07-10"], stops: false),
        Stored(testDescription: "a whole month before", days: (1...31).map { String(format: "2026-05-%02d", $0) }, stops: false),
        Stored(testDescription: "swapped, on both sides of it", days: ["2026-01-07", "2026-01-12"], stops: false),
        Stored(testDescription: "the days before", days: ["2026-08-20", "2026-08-31"], stops: false),
        Stored(testDescription: "the days after", days: ["2026-11-20"], stops: false),
    ]

    /// The full file waits until the short one of the same days is deleted, then all of it is stored; without shared days it is
    /// stored at once.
    @Test(arguments: shorts, ["GBP", "EUR", "USD"]) func fullAfterShort(_ stored: Stored, home: String) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(home), full = try U.file("paypal-gb.csv")
            try await Self.store(stored.days.map { ($0, "-16.50") }, name: "short.csv", in: desk)
            let before = try await desk.phone.export()
            await desk.give(full)
            if stored.stops {
                #expect(Self.wasRefused(desk, full.name))
                #expect(desk.result(of: full.name)?.displayMessage.contains("short.csv") == true, "it names the import to delete")
                #expect(try await desk.phone.export() == before)
                await desk.retry()
                #expect(try await desk.phone.export() == before, "as long as it is there")
                try await desk.deleteImport(of: "short.csv")
                await desk.retry()
            }
            #expect(!desk.imports.canRetry && desk.imports.question == nil)
            #expect(try await desk.lines(in: "paypal") == Self.bookings(full))
            #expect(try await desk.lines().count == 29 + (stored.stops ? 0 : stored.days.count))
        }
    }

    /// Two short files: the one before and the one after leave the days between them free; both block it as soon as one of them
    /// reaches into its days, and only that one is named.
    @Test func onlyTheShortFileOfTheseDaysIsNamed() async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open("GBP"), full = try U.file("paypal-gb.csv")
            try await Self.store([("2026-08-20", "-1.00")], name: "august.csv", in: desk)
            try await Self.store([("2026-10-20", "-2.00"), ("2026-11-20", "-3.00")], name: "autumn.csv", in: desk)
            await desk.give(full)
            #expect(Self.wasRefused(desk, full.name))
            let words = try #require(desk.result(of: full.name)?.displayMessage)
            #expect(words.contains("autumn.csv") && !words.contains("august.csv"))
            try await desk.deleteImport(of: "autumn.csv")
            await desk.retry()
            #expect(try await desk.lines(in: "paypal") == Self.bookings(full))
        }
    }

    // MARK: the same payment, stored otherwise

    /// The dates of a small file read both ways, and the person said the wrong one. The whole file, whose dates are clear, is
    /// refused until that import is deleted: otherwise its payments would stay in the wrong months.
    @Test func aWrongAnswerAboutTheDatesIsFound() async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open("GBP"), small = try U.paypalReadingBothWays(), full = try U.file("paypal-gb.csv")
            await desk.give(small)
            let window = try await desk.window()
            window.no()
            await window.settled()
            #expect(window.dateReading?.order == .mdy)
            try await desk.yes(window)
            #expect(try await desk.lines() == Self.bookings(small, monthFirst: true))
            let before = try await desk.phone.export()
            await desk.give(full)
            #expect(Self.wasRefused(desk, full.name))
            #expect(desk.result(of: full.name)?.displayMessage.contains(small.name) == true)
            #expect(try await desk.phone.export() == before)
            try await desk.deleteImport(of: small.name)
            await desk.retry()
            #expect(try await desk.lines() == Self.bookings(full))
        }
    }

    /// Right answered, the whole file adds what the small one didn't have.
    @Test(arguments: [nil, "EUR", "GBP", "USD"] as [String?]) func aRightAnswerFitsTheWholeFile(home: String?) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(home), small = try U.paypalReadingBothWays()
            await desk.give(small)
            let window = try await desk.window()
            #expect(window.dateReading?.order == .dmy, "day first in the UK")
            let before = try await desk.phone.export()
            #expect(before.payments.isEmpty)
            let shown = try #require(window.question?.content)
            try await desk.yes(window)
            #expect(try await desk.lines() == Self.bookings(small) && shown.newCount == 12)
            #expect(try await desk.take(U.file("paypal-gb.csv")).added == 17)
            #expect(try await desk.lines() == Self.bookings(U.file("paypal-gb.csv")))
        }
    }

    /// The answer about the dates is missing or belongs to nothing shown: nothing is stored.
    @Test(arguments: ["GBP", "EUR"]) func withoutAnAnswerAboutTheDatesNothingIsStored(home: String) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(home), before = try await desk.phone.export()
            let whole = try await desk.phone.confirming(ImportAttempt(file: U.paypalReadingBothWays(), choice: ImportChoice(dates: .dmy)))
            #expect(whole.choice.yes != nil)
            for order in [nil, DateOrder.mdy] {
                var other = whole
                other.choice.dates = order
                let result = try #require(try await desk.phone.importFiles(attempts: [other]).first)
                #expect(result.asks && result.added == 0)
                #expect(try await desk.phone.export() == before)
            }
            #expect(try await desk.phone.importFiles(attempts: [whole]).first?.added == 12)
        }
    }

    /// One payment came with another amount or day. In pounds the file is refused, names every import that has it, and after they
    /// are deleted Retry stores all of it as it is now. In euros the stored one stays, and the result says so.
    @Test(arguments: [("\"16.50\",\"0.00\",\"16.50\"", "\"15.50\",\"0.00\",\"15.50\""), ("\"07/10/2026\"", "\"06/10/2026\"")])
    func onePaymentStoredOtherwise(old: String, new: String) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open("GBP"), first = try U.file("paypal-gb.csv")
            try await desk.take(first)
            try await desk.take(ImportFile(name: "copy.csv", data: first.data))
            let changed = ImportFile(name: "changed.csv", data: try U.changed("paypal-gb.csv", [(old, new)]).data)
            #expect(changed.data != first.data)
            let before = try await desk.phone.export()
            await desk.give(changed)
            #expect(Self.wasRefused(desk, "changed.csv"))
            let words = try #require(desk.result(of: "changed.csv")?.displayMessage)
            #expect(words.contains("paypal-gb.csv") && words.contains("copy.csv"))
            #expect(try await desk.phone.export() == before)

            try await desk.deleteImport(of: "copy.csv")
            await desk.retry()
            #expect(Self.wasRefused(desk, "changed.csv"), "the first import still has it")
            try await desk.deleteImport(of: "paypal-gb.csv")
            await desk.retry()
            #expect(try await desk.lines() == Self.bookings(changed))

            let euros = try await OutsideDesk.open("EUR")
            try await euros.take(first)
            let result = try await euros.take(changed)
            #expect(result.added == 0 && result.already == 29)
            #expect(try await euros.lines() == Self.bookings(first))
            if old.contains("16.50") { #expect(result.changedAmount == 1) }
        }
    }

    // MARK: one file

    /// A row that is there twice, all the same, is one payment. With another amount or day it is refused in pounds and dollars.
    @Test(arguments: ["GBP", "USD", "EUR"]) func oneIDTwice(home: String) async throws {
        try await T.open("GB") {
            let text = try U.text("paypal-gb.csv"), row = try #require(text.components(separatedBy: "\n").first { $0.contains("QZGBKIOS00000002P") })
            func with(_ line: String) -> ImportFile { ImportFile(name: "twice.csv", data: Data((text.trimmingCharacters(in: .newlines) + "\n" + line + "\n").utf8)) }
            for other in [row.replacingOccurrences(of: "-6.00", with: "-7.00"), row.replacingOccurrences(of: "23/10/2026", with: "24/10/2026")] {
                let desk = try await OutsideDesk.open(home), before = try await desk.phone.export()
                #expect(other != row)
                await desk.give(with(other))
                if home == "EUR" {
                    #expect(try await desk.lines().count == 29, "one of the two")
                } else {
                    #expect(Self.wasRefused(desk, "twice.csv"))
                    #expect(try await desk.phone.export() == before)
                }
            }
            let desk = try await OutsideDesk.open(home)
            #expect(try await desk.take(with(row)).added == 29)
            #expect(try await desk.lines() == Self.bookings(U.file("paypal-gb.csv")))
        }
    }

    /// A payment that isn't completed yet: the file waits. Downloaded again once it is, all of it is stored.
    @Test(arguments: [nil, "GBP", "USD"] as [String?], ["Pending", "On Hold"]) func aPaymentThatIsNotCompleted(home: String?, status: String) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(home), before = try await desk.phone.export()
            let open = try U.changed("paypal-gb.csv", [("\"Alex Example\",\"General Payment\",\"Completed\"", "\"Alex Example\",\"General Payment\",\"\(status)\"")])
            await desk.give(open)
            #expect(Self.wasRefused(desk, open.name))
            let words = try #require(desk.result(of: open.name)?.displayMessage)
            #expect(words.contains(status) && words.contains("1"))
            #expect(try await desk.phone.export() == before)
            desk.imports.discard()
            #expect(try await desk.take(U.file("paypal-gb.csv")).added == 29)
        }
    }

    /// The refusals hold as well for a file whose window asks something first: no reading of its dates can be confirmed.
    @Test func aFlawBehindOpenDatesIsNotStored() async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open("GBP"), before = try await desk.phone.export()
            let text = try #require(String(data: try U.paypalReadingBothWays().data, encoding: .utf8))
            let broken = text.replacingOccurrences(of: "QZGBCLOU00000001P\",\"\",\"\",\"Quarz", with: "\",\"\",\"\",\"Quarz")
            #expect(broken != text)
            await desk.give(ImportFile(name: "open.csv", data: Data(broken.utf8)))
            if desk.imports.question != nil {
                let window = try await desk.window()
                #expect(!window.canConfirm)
                window.no()
                await window.settled()
                #expect(!window.canConfirm)
                #expect(await window.yes() == false)
            } else {
                #expect(Self.wasRefused(desk, "open.csv"))
            }
            #expect(try await desk.phone.export() == before)
        }
    }

    /// Kinds of payment nobody knows are shown with their number and sum, in pounds and dollars, and are stored only after a Yes.
    @Test(arguments: ["GBP", "USD"]) func unknownKindsNeedAYes(home: String) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(home), file = try U.changed("paypal-gb.csv", [("\"Payment Refund\"", "\"Quarz Bonus\"")])
            let before = try await desk.phone.export()
            await desk.give(file)
            let window = try await desk.window(), types = try #require(window.question?.unknownTypes)
            // 12.00 and 16.50 in pounds, 25.00 in dollars.
            let kinds = types.map { "\($0.currency) \($0.type) \($0.count) \(Decimal(string: $0.total) ?? 0)" }.sorted()
            #expect(kinds == ["GBP Quarz Bonus 2 28.5", "USD Quarz Bonus 1 25"])
            #expect(window.account == nil, "PayPal has its own account")
            #expect(try await desk.phone.export() == before)
            try await desk.yes(window)
            #expect(try await desk.lines() == Self.bookings(file))
            // The next file with them asks again.
            await desk.give(file)
            #expect(try await desk.window().question?.content?.newCount == 0)
        }
    }

    enum Event: CaseIterable { case home, sameFile, deleted, shortFile }

    /// PayPal's file waits for a Yes to its unknown kinds of payment while the store changes. Nothing is written by the Yes to
    /// what was shown; a file that no longer fits is refused, any other one is stored by the next Yes.
    @Test(arguments: Event.allCases) func theStoreChangesBeforeTheYes(_ event: Event) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open("GBP"), file = try U.changed("paypal-gb.csv", [("\"Payment Refund\"", "\"Quarz Bonus\"")])
            if event == .deleted { try await desk.take(U.file("paypal-gb.2.csv")) }
            await desk.give(file)
            let window = try await desk.window()
            #expect(window.question?.content?.newCount == (event == .deleted ? 24 : 29))
            switch event {
            case .home: _ = try await desk.phone.setHomeCurrency(T.dollars)
            case .sameFile:
                let same = ImportAttempt(file: ImportFile(name: "same.csv", data: try U.file("paypal-gb.csv").data))
                #expect(try await desk.phone.importFiles(attempts: [same]).first?.added == 29)
            case .deleted: try await desk.deleteImport(of: "paypal-gb.2.csv")
            case .shortFile: try await Self.store([("2026-10-05", "-16.50")], name: "short.csv", in: desk)
            }
            let before = try await desk.phone.export()
            try await desk.yes(window)
            #expect(try await desk.phone.export() == before)
            if event == .shortFile {
                if desk.imports.question != nil {
                    #expect(try await desk.window().canConfirm == false)
                    try await desk.skip()
                } else {
                    #expect(Self.wasRefused(desk, file.name))
                }
                #expect(try await desk.phone.export() == before)
                return
            }
            let again = try await desk.window()
            #expect(again.whatChanged?.isEmpty == false)
            try await desk.yes(again)
            #expect(try await desk.lines() == Self.bookings(file))
            #expect(desk.result(of: file.name)?.added == (event == .sameFile ? 0 : 29))
        }
    }

    /// PayPal's file and the bank's of the same days have both sides of a purchase: both are stored, each in its account, in
    /// either order.
    @Test(arguments: [false, true]) func besideTheBank(paypalFirst: Bool) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open("GBP"), files = try ["paypal-gb.csv", "lloyds.csv"].map { try U.file($0) }
            for file in paypalFirst ? files : files.reversed() { try await desk.take(file, to: .new("Quarz Current")) }
            #expect(try await desk.lines(in: "paypal") == Self.bookings(files[0]))
            #expect(try await desk.lines(in: desk.account("Quarz Current")).count == 25)
            #expect(try await desk.phone.ledger.accounts().count == 2)
        }
    }
}
