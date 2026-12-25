import Foundation
import Testing
@testable import Aresium

/// A file that doesn't fit the payments its account has stops before anything is written, and one that fits doesn't: beside
/// each case that stops stands the nearest one that must not. Every file is made up and read by the real engine.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportFitTests {
    typealias T = HomeTest
    typealias Q = ImportQuestionTests

    struct Desk {
        let phone: PhoneBackend
        let imports: ImportStore

        /// The file's result; an open window before it is closed.
        func give(_ file: ImportFile) async throws -> PhoneImportResult? {
            imports.debugImport([file])
            await imports.importAndWait()
            return imports.question == nil ? try #require(imports.banner?.results.first) : nil
        }

        /// Saves without a window.
        func take(_ file: ImportFile) async throws -> PhoneImportResult {
            try #require(try await give(file), "\(file.name) asks")
        }

        func window() async throws -> FileCheckModel {
            let window = imports.window(for: try #require(imports.question, "no window"), phone: phone)
            await window.settled()
            return window
        }

        /// The window of a file that stops, with the whole export unchanged behind it.
        func stopped(_ file: ImportFile) async throws -> FileCheckModel {
            let before = try await phone.export()
            _ = try await give(file)
            let window = try await window()
            #expect(window.stop != nil, "\(file.name) doesn't stop")
            #expect(try await phone.export() == before)
            return window
        }

        /// Says Yes and gives what became of the file.
        func yes(_ window: FileCheckModel) async throws -> PhoneImportResult {
            let content = try #require(window.question?.content)
            #expect(await window.confirms())
            await imports.importAndWait()
            let result = try #require(imports.banner?.results.first)
            #expect(result.added == content.newCount && result.already == content.alreadyCount && result.accountID == content.account)
            return result
        }

        /// The person answers the question about another account's payments, and that was all.
        func says(_ answer: ImportAnswers.Overlap.Answer, in window: FileCheckModel) async throws -> PhoneImportResult {
            #expect(await window.says(answer))
            await imports.importAndWait()
            return try #require(imports.banner?.results.first)
        }

        func cancel(_ window: FileCheckModel) async {
            window.cancel()
            await imports.importAndWait()
        }

        /// Stored payments as day and amount.
        func stored() async throws -> [String] {
            try await phone.ledger.payments().map { "\($0.bookingDate.prefix(10)) \($0.amount)" }.sorted()
        }
    }

    static func desk(home: HomeCurrency = .euro, layouts: [CsvLayout] = []) async throws -> Desk {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        _ = try await phone.setHomeCurrency(home)
        for layout in layouts { try await phone.saveLayout(layout) }
        return Desk(phone: phone, imports: ImportStore(dashboard: DashboardStore(phone: phone, showsCurrency: false),
                                                       background: PhoneActivity(), bannerScheduler: ImportTestTimer().schedule))
    }

    // MARK: a table with a booking and a value date

    nonisolated static let twoDates = CsvLayout(
        separator: ";", header: ["Buchungstag", "Wertstellung", "Name", "Zweck", "Betrag", "Währung"], dateFormat: "DD.MM.YYYY",
        numberFormat: "de", columns: .init(date: 0, valueDate: 1, amount: 4, counterparty: [2], text: [3], currency: 5))

    /// The same table with the value date as the day.
    nonisolated static let byValueDate: CsvLayout = {
        var layout = twoDates
        (layout.columns.date, layout.columns.valueDate) = (1, 0)
        return layout
    }()

    /// One booking a day; those in `later` have their value date the day after.
    nonisolated static func dated(_ days: ClosedRange<Int>, later: Set<Int> = [], name: String = "dates.csv",
                                  header: [String] = twoDates.header) -> ImportFile {
        Q.table(days.map { day in
            let two = { String(format: "%02d.10.2025", $0) }
            return "\(two(day));\(two(later.contains(day) ? day + 1 : day));Fiktiv Laden \(day);Einkauf \(day);-\(day),50;EUR"
        }, header: header.joined(separator: ";"), name: name)
    }

    // MARK: the same rows read differently

    /// Eight of twelve value dates are the booking dates: the other four rows tell that the columns are read differently, whichever way
    /// came first, and there is no way around it.
    @Test(arguments: [false, true]) func anotherDateColumnStops(valueDateFirst: Bool) async throws {
        let layouts = valueDateFirst ? [Self.byValueDate, Self.twoDates] : [Self.twoDates, Self.byValueDate]
        let desk = try await Self.desk(layouts: [layouts[0]]), file = Self.dated(1...12, later: [3, 6, 9, 12])
        #expect(try await desk.take(file).added == 12)
        #expect(try await desk.take(file).already == 12, "read the same way it is known")

        try await desk.phone.saveLayout(layouts[1])
        let window = try await desk.stopped(file)
        let stop = try #require(window.stop?.readDifferently)
        #expect(stop.rows.count == 4 && stop.isCertain && stop.earlier.imports.count == 2)
        #expect(stop.rows.map(\.title) == [3, 6, 9, 12].map { "Fiktiv Laden \($0)" })
        #expect(stop.rows.allSatisfy { $0.file.day != $0.stored.day && $0.file.amount == $0.stored.amount })
        #expect(!window.canConfirm && window.question?.content == nil)
        #expect(await window.yes() == false)
        #expect(FileCheckChoices(window.question, canChangeColumns: window.canChangeColumns).lines(language: .english)
                == ["Change columns: if a date or an amount is wrong here."])

        // With the columns as before the file fits again.
        window.changeColumns()
        await window.settled()
        let columns = try #require(window.columns)
        #expect(window.step == .columns && columns.stop?.readDifferently?.rows.count == 4 && !columns.canImport)
        columns.choose(.date, column: layouts[0].columns.date)
        await columns.settled()
        #expect(columns.stop == nil && columns.canImport && columns.question?.content?.newCount == 0)
        #expect(await columns.confirm())
        await desk.imports.importAndWait()
        #expect(desk.imports.banner?.results.first?.already == 12)
        #expect(try await desk.phone.ledger.payments().count == 12)
        #expect(try await desk.phone.ledger.layouts().first?.columns.date == layouts[0].columns.date, "what the last file used")
    }

    /// One or two such rows can be other payments that look the same: the window shows both, and the person can say so. One row
    /// is enough to stop.
    @Test(arguments: [1, 2]) func fewRowsCanBeOtherPayments(count: Int) async throws {
        let desk = try await Self.desk(layouts: [Self.twoDates]), later = Set([3, 7].prefix(count))
        #expect(try await desk.take(Self.dated(1...8, later: later)).added == 8)
        try await desk.phone.saveLayout(Self.byValueDate)
        let window = try await desk.stopped(Self.dated(1...8, later: later))
        let stop = try #require(window.stop?.readDifferently)
        #expect(stop.rows.count == count && !stop.isCertain)
        #expect(stop.rows[0] == .init(title: "Fiktiv Laden 3", file: .init(day: "2025-10-04", amount: "-3.50", currency: "EUR"),
                                      stored: .init(day: "2025-10-03", amount: "-3.50", currency: "EUR")))
        #expect(window.question?.content?.newCount == count && window.question?.content?.alreadyCount == 8 - count)
        #expect(try await desk.yes(window).added == count)
        #expect(try await desk.stored().filter { $0.hasSuffix("-3.50") } == ["2025-10-03 -3.50", "2025-10-04 -3.50"])
        // Now one of the rows alike agrees, whichever way the file is read.
        #expect(try await desk.take(Self.dated(1...8, later: later)).already == 8)
        try await desk.phone.saveLayout(Self.twoDates)
        #expect(try await desk.take(Self.dated(1...8, later: later)).already == 8)
    }

    /// Columns that only change what a payment is called give its row another id, but the same day and amount: no stop. The
    /// account has the row word for word, so it is the same booking.
    @Test(arguments: [false, true]) func anotherNameColumnDoesNotStop(hasName: Bool) async throws {
        let desk = try await Self.desk(layouts: [Self.twoDates]), file = Self.dated(1...8, later: [3, 6])
        let ids = { Set(try await desk.phone.ledger.payments().map(\.id)) }
        #expect(try await desk.take(file).added == 8)
        var layout = Self.twoDates
        if hasName { (layout.columns.counterparty, layout.columns.text) = ([3], [2]) } else { layout.columns.counterparty = nil }
        try await desk.phone.saveLayout(layout)
        let result = try await desk.take(file)
        #expect(result.added == 0 && result.already == 8 && result.marked == 0)
        #expect(result.newOnImportedDays == 0 && result.changedAmount == 0)
        #expect(try await ids().count == 8)
    }

    /// Two equal rows of a day are two payments, whichever columns name them. One more equal row is a new one, and what is
    /// stored stays as it is.
    @Test func equalRowsAreKnownOneToOne() async throws {
        let row = "02.10.2025;02.10.2025;Fiktiv Laden;Einkauf;-3,20;EUR", other = "05.10.2025;05.10.2025;Fiktiv Kiosk;Zeitung;-2,00;EUR"
        func file(_ rows: [String]) -> ImportFile { Q.table(rows, header: Self.twoDates.header.joined(separator: ";")) }
        var renamed = Self.twoDates
        (renamed.columns.counterparty, renamed.columns.text) = ([3], [2])
        let desk = try await Self.desk(layouts: [Self.twoDates])
        func said() async throws -> [String] {
            try await desk.phone.ledger.payments().map { "\($0.id) \($0.bookingDate) \($0.amount) \($0.text) \($0.counterparty ?? "") \($0.checkAgainst ?? [])" }.sorted()
        }
        #expect(try await desk.take(file([row, row, other])).added == 3)
        let before = try await said()
        try await desk.phone.saveLayout(renamed)
        let again = try await desk.take(file([row, row, other]))
        #expect(again.added == 0 && again.already == 3)
        #expect(try await said() == before)

        let more = try await desk.take(file([row, row, row, other]))
        #expect(more.added == 1 && more.already == 3 && more.marked == 0)
        #expect(try await Set(before).isSubset(of: said()))

        // One of two equal rows was stored: the other is new, and there is nothing left it could be a copy of.
        let one = try await Self.desk(layouts: [Self.twoDates])
        #expect(try await one.take(file([row, other])).added == 2)
        try await one.phone.saveLayout(renamed)
        let two = try await one.take(file([row, row, other]))
        #expect(two.added == 1 && two.already == 2 && two.marked == 0)
    }

    /// A payment whose import was deleted isn't there any more: its row is new.
    @Test func aDeletedRowIsNewAgain() async throws {
        let desk = try await Self.desk(layouts: [Self.twoDates]), file = Self.dated(1...8)
        let first = try await desk.take(file)
        #expect(first.added == 8)
        let id = try #require(try await desk.phone.ledger.importRecords().first?.id)
        try await desk.phone.deleteImport(id, plan: try await desk.phone.deletionPlan(id))
        var renamed = Self.twoDates
        (renamed.columns.counterparty, renamed.columns.text) = ([3], [2])
        try await desk.phone.saveLayout(renamed)
        #expect(try await desk.take(file).added == 8)
    }

    /// A row with the bank's own reference is the same booking, also alone.
    @Test func aRowWithTheBanksReferenceIsTheSameBooking() async throws {
        var booked = Self.twoDates
        booked.header.append("Referenz")
        booked.columns.reference = 6
        var valued = booked
        (valued.columns.date, valued.columns.valueDate) = (1, 0)
        let file = Q.table(["01.10.2025;02.10.2025;Fiktiv Laden;Eins;-1,00;EUR;FICT-1", "05.10.2025;05.10.2025;Fiktiv Laden;Zwei;-2,00;EUR;FICT-2"],
                           header: booked.header.joined(separator: ";"))
        let desk = try await Self.desk(layouts: [booked])
        #expect(try await desk.take(file).added == 2)
        try await desk.phone.saveLayout(valued)
        let window = try await desk.stopped(file)
        #expect(window.stop?.readDifferently?.rows.count == 1 && window.stop?.allowsImport == false && !window.canConfirm)
    }

    /// The column of the bank's reference is picked as the payment text, so its rows get other ids. Those that are stored still have
    /// it: they stay the same bookings.
    @Test func aReferencePickedAsTheTextIsStillTheSameBooking() async throws {
        var booked = Self.twoDates
        booked.header.append("Referenz")
        booked.columns.reference = 6
        var valued = booked
        (valued.columns.date, valued.columns.valueDate) = (1, 0)
        let file = Q.table((1...8).map { "0\($0).10.2025;0\($0 == 3 ? 4 : $0).10.2025;Fiktiv Laden;Einkauf;-\($0),00;EUR;FICT-\($0)" },
                           header: booked.header.joined(separator: ";"))
        let desk = try await Self.desk(layouts: [booked])
        #expect(try await desk.take(file).added == 8)
        try await desk.phone.saveLayout(valued)
        let window = try await desk.stopped(file)
        window.changeColumns()
        await window.settled()
        let columns = try #require(window.columns)
        columns.choose(.text, column: 6)
        await columns.settled()
        #expect(columns.preview.first?.description == "FICT-1")
        #expect(columns.stop?.readDifferently?.rows.count == 1 && columns.stop?.allowsImport == false && !columns.canImport)
        #expect(await columns.confirm() == false)
        columns.choose(.date, column: 0)
        await columns.settled()
        #expect(columns.stop == nil && columns.canImport && columns.question?.content?.newCount == 0)
    }

    /// Three equal rows of one day, of which the account has one with another day: one row is read differently, the other two it
    /// never had. So few can be other payments.
    @Test func equalRowsAreReadDifferentlyOneToOne() async throws {
        func file(_ count: Int) -> ImportFile {
            Q.table(Array(repeating: "03.10.2025;04.10.2025;Fiktiv Kiosk;Zeitung;-2,00;EUR", count: count), header: Self.twoDates.header.joined(separator: ";"))
        }
        let desk = try await Self.desk(layouts: [Self.twoDates])
        #expect(try await desk.take(file(1)).added == 1)
        try await desk.phone.saveLayout(Self.byValueDate)
        let window = try await desk.stopped(file(3)), stop = try #require(window.stop?.readDifferently)
        #expect(stop.rows.count == 1 && !stop.isCertain && window.question?.content?.newCount == 3)
        #expect(try await desk.yes(window).added == 3)
    }

    /// The first twelve days of January with day and month swapped land in the whole year; money in and out swapped changes only the sign.
    @Test func swappedDaysAndSwappedSignsStop() async throws {
        let rows = (1...12).map { String(format: "%02d/01/2025;Fiktiv Laden %d;Einkauf;%@;%@;EUR", $0, $0, $0 % 2 == 0 ? "\($0).00" : "", $0 % 2 == 1 ? "\($0).00" : "") }
        let layout = CsvLayout(separator: ";", header: ["Date", "Name", "Text", "Paid out", "Paid in", "Currency"], dateFormat: "DD/MM/YYYY",
                               numberFormat: "en", columns: .init(date: 0, debit: 3, credit: 4, counterparty: [1], text: [2], currency: 5))
        let file = Q.table(rows, header: layout.header.joined(separator: ";"))
        for changesDays in [true, false] {
            let desk = try await Self.desk(layouts: [layout])
            #expect(try await desk.take(file).added == 12)
            var other = layout
            if changesDays { other.dateFormat = "MM/DD/YYYY" } else { (other.columns.debit, other.columns.credit) = (4, 3) }
            try await desk.phone.saveLayout(other)
            let window = try await desk.stopped(file), stop = try #require(window.stop?.readDifferently)
            // 1 January is the same day both ways.
            #expect(stop.rows.count == (changesDays ? 11 : 12) && stop.isCertain)
            if changesDays { #expect(stop.rows.last?.file.day == "2025-12-01" && stop.rows.last?.stored.day == "2025-01-12") }
            else { #expect(stop.rows.first?.file.amount == "-1.00" && stop.rows.first?.stored.amount == "1.00") }
        }
    }

    /// Headings spelled another way, none at all, and a ZIP: the rows are the same all the same.
    @Test(arguments: ["spelling", "none", "zip"]) func rowsAreTheSameHoweverTheTableCame(kind: String) async throws {
        var first = Self.twoDates, second = Self.byValueDate
        if kind == "none" {
            (first.header, first.columnCount) = ([], 6)
            (second.header, second.columnCount) = ([], 6)
        }
        // A ZIP's files are one account's only where each shows its number.
        let account = "DE79000000000000000002"
        if kind == "zip" {
            first.header.append("Konto")
            second.header.append("Konto")
            (first.columns.accountIban, second.columns.accountIban) = (6, 6)
        }
        func file(_ days: ClosedRange<Int>, again: Bool) -> ImportFile {
            let plain = Self.dated(days, later: [2, 4, 6])
            switch kind {
            case "spelling" where again: return Self.dated(days, later: [2, 4, 6], header: ["BUCHUNGSTAG", "Wertstellung ", "name", "Zweck", "Betrag", "Waehrung"])
            case "none":
                let lines = String(decoding: plain.data, as: UTF8.self).components(separatedBy: "\n").dropFirst()
                return ImportFile(name: "plain.csv", data: Data(lines.joined(separator: "\n").utf8))
            case "zip":
                let lines = String(decoding: plain.data, as: UTF8.self).split(whereSeparator: \.isNewline)
                let numbered = Q.table(lines.dropFirst().map { "\($0);\(account)" }, header: first.header.joined(separator: ";"))
                let more = Q.table((11...14).map { "\($0).10.2025;\($0).10.2025;Fiktiv Kiosk;Einkauf \($0);-3,50;EUR;\(account)" },
                                   header: first.header.joined(separator: ";"))
                return .zip([("a.csv", numbered.data), ("b.csv", more.data)])
            default: return plain
            }
        }
        let desk = try await Self.desk(layouts: [first])
        let added = try await desk.take(file(1...8, again: false)).added
        #expect(added == (kind == "zip" ? 12 : 8))
        #expect(try await desk.take(file(1...8, again: true)).already == added)
        try await desk.phone.saveLayout(second)
        let window = try await desk.stopped(file(1...8, again: true))
        #expect(window.stop?.readDifferently?.rows.count == 3)
        #expect(window.canChangeColumns)
    }

    /// A stop names the import to delete, and what goes with it.
    @Test func theStopSaysWhatToDelete() async throws {
        let desk = try await Self.desk(layouts: [Self.twoDates]), file = Self.dated(1...6, later: [2, 4], name: "oktober.csv")
        _ = try await desk.take(file)
        let sorted = try #require(try await desk.phone.ledger.payments().first)
        _ = try await desk.phone.switchCategory(id: sorted.id, to: "Groceries")
        try await desk.phone.saveLayout(Self.byValueDate)
        let window = try await desk.stopped(file), stop = try #require(window.stop?.readDifferently)
        let english = ImportWording.readDifferently(stop, home: .euro, language: .english)
        #expect(english.title == "2 payments in this file are stored already, but were read differently.")
        #expect(english.rows.count == 2 && english.rows[0].hasPrefix("Fiktiv Laden 2: ") && english.rows[0].contains("in this file, stored as"))
        #expect(english.remedy.hasPrefix("If this file is right, delete this import first: “oktober.csv” ("))
        #expect(english.remedy.hasSuffix("That deletes 6 payments. Then import your files for all of these days again, this one first. Deleting loses 1 category you chose."), "\(english.remedy)")
        let german = ImportWording.readDifferently(stop, home: .euro, language: .german)
        #expect(german.title == "2 Buchungen dieser Datei sind schon gespeichert, wurden aber anders gelesen.")
        #expect(FileCheckChoices(window.question, canChangeColumns: true).lines(language: .german)
                == ["Spalten ändern: wenn hier ein Datum oder Betrag falsch ist.", "Das sind andere Buchungen: fügt 2 neue Buchungen hinzu."])

        // Without the import the file is new.
        let id = try #require(try await desk.phone.ledger.importRecords().first).id
        await desk.cancel(window)
        try await desk.phone.deleteImport(id, plan: try await desk.phone.deletionPlan(id))
        // The columns went with it; the person confirms them again.
        #expect(try await desk.phone.ledger.layouts().isEmpty)
        try await desk.phone.saveLayout(Self.byValueDate)
        #expect(try await desk.take(file).added == 6)
    }

    /// Some days of a file are read differently than in a much longer import. The stop says how many payments go with that and
    /// which days have to come back; who does that has all of them.
    @Test func theStopSaysThatALongerImportGoes() async throws {
        let desk = try await Self.desk(layouts: [Self.twoDates])
        let long = Self.dated(1...30, later: [3, 6, 9], name: "lang.csv"), short = Self.dated(1...10, later: [3, 6, 9], name: "kurz.csv")
        _ = try await desk.take(long)
        try await desk.phone.saveLayout(Self.byValueDate)
        let window = try await desk.stopped(short), stop = try #require(window.stop?.readDifferently)
        #expect(stop.isCertain && stop.earlier.loss.payments == 30)
        let days = { ImportWording.period("2025-10-01", "2025-10-30", language: $0) }
        #expect(ImportWording.readDifferently(stop, home: .euro, language: .english).remedy
            == "If this file is right, delete this import first: “lang.csv” (\(days(.english))). That deletes 30 payments. Then import your files for all of these days again, this one first.")
        #expect(ImportWording.readDifferently(stop, home: .euro, language: .german).remedy
            == "Wenn diese Datei stimmt, lösche zuerst diesen Import: „lang.csv“ (\(days(.german))). Damit werden 30 Buchungen gelöscht. Importiere dann deine Dateien für alle diese Tage noch einmal, diese hier zuerst.")

        await desk.cancel(window)
        let id = try #require(try await desk.phone.ledger.importRecords().first).id
        try await desk.phone.deleteImport(id, plan: try await desk.phone.deletionPlan(id))
        #expect(try await desk.phone.ledger.layouts().isEmpty)
        try await desk.phone.saveLayout(Self.byValueDate)
        #expect(try await desk.take(short).added == 10)
        #expect(try await desk.take(long).added == 20)
        #expect(try await desk.stored().count == 30)
    }

    // MARK: days the account has already

    /// One row for each number: its day in October, its amount and its shop. `other`: a shop the account doesn't know.
    nonisolated static func table(_ days: [Int], other: Set<Int> = [], name: String = "table.csv") -> ImportFile {
        Q.table(days.map { day in
            other.contains(day) ? String(format: "%02d.10.2025;Anderswo %d;Etwas;-%d,75;EUR", day, day, day + 40)
                : String(format: "%02d.10.2025;Fiktiv Laden %d;Einkauf;-%d,00;EUR", day, day, day)
        }, header: Q.labelled.header.joined(separator: ";"), name: name)
    }

    /// Rows read differently aren't called other payments too; more missing ones than those are.
    @Test(arguments: [(0, 3, true), (5, 5, false), (3, 5, true)])
    func rowsReadDifferentlyAreSaidOnce(reread: Int, missing: Int, isTold: Bool) {
        let value = ImportStop.Reread.Value(day: "2025-10-02", amount: "-3.20", currency: "EUR")
        let rows = Array(repeating: ImportStop.Reread(title: "Fiktiv Laden", file: value, stored: value), count: reread)
        let stop = ImportStop(readDifferently: reread == 0 ? nil : .init(rows: rows, earlier: StoredConflict(imports: [], loss: .init()), isCertain: false),
                              knownDays: .init(missing: missing, rows: missing))
        #expect(stop.toldDays == (isTold ? stop.knownDays : nil))
        #expect(ImportStop(readDifferently: stop.readDifferently, knownDays: nil).toldDays == nil)
    }

    /// Rows the account never had, on days it has: at least three, and more than those it has.
    @Test(arguments: [(2, 0, false), (3, 0, true), (3, 3, false), (4, 3, true), (3, 2, true), (11, 1, true)])
    func manyUnknownRowsOnKnownDaysStop(missing: Int, had: Int, stops: Bool) async throws {
        let desk = try await Self.desk(layouts: [Q.labelled])
        #expect(try await desk.take(Self.table(Array(1...30))).added == 30)
        let days = Array(5..<(5 + missing + had))
        let file = Self.table(days, other: Set(days.prefix(missing)), name: "next.csv")
        let result: PhoneImportResult
        if stops {
            let window = try await desk.stopped(file)
            #expect(window.stop == ImportStop(readDifferently: nil, knownDays: .init(missing: missing, rows: missing + had)))
            #expect(window.stop.flatMap(\.knownDays).map { ImportWording.knownDays($0, language: .english) }
                == (had == 0 ? "This account already has other payments from this period."
                    : "This account already has payments from these days, but \(missing) of these \(missing + had) aren’t among them."))
            let choices = FileCheckChoices(window.question, canChangeColumns: window.canChangeColumns)
            #expect(choices.importLabel(language: .english) == "Import anyway" && choices.lines(language: .english)
                == ["Change account: if the file is from another account.", "Change columns: if a date or an amount is wrong here.",
                    "Import anyway: adds \(missing) new payments."])
            result = try await desk.yes(window)
        } else { result = try await desk.take(file) }
        #expect(result.added == missing && result.already == had && result.newOnImportedDays == missing)
        #expect(ImportWording.differences([result], language: .english) == ["\(missing) new on days you had already imported"])
        #expect(try await desk.phone.ledger.importRecords().first?.newOnImportedDays == missing)

        // The same attempt again says the same, the same file again nothing.
        let replayed = try await desk.phone.ledger.recordedImport(#require(result.attemptID))?.1
        #expect(replayed?.newOnImportedDays == missing && replayed?.added == missing)
        #expect(try await desk.take(file).newOnImportedDays == 0)
    }

    /// Months in any order, a longer period, bookings the bank adds on the last day, and new days are what everyone imports.
    @Test func ordinaryFilesDoNotStop() async throws {
        let desk = try await Self.desk(layouts: [Q.labelled])
        func month(_ month: Int, _ days: ClosedRange<Int>, shop: String = "Fiktiv Laden") -> ImportFile {
            Q.table(days.map { String(format: "%02d.%02d.2025;%@ %d;Einkauf;-%d,%02d;EUR", $0, month, shop, $0, $0, month) },
                    header: Q.labelled.header.joined(separator: ";"), name: "\(month).csv")
        }
        func lines(_ file: ImportFile) -> [String] { String(decoding: file.data, as: UTF8.self).split(separator: "\n").dropFirst().map(String.init) }
        for (number, days) in [(1, 1...31), (3, 1...31), (2, 1...28)] {
            let result = try await desk.take(month(number, days))
            #expect(result.added == days.count && result.newOnImportedDays == 0, "\(number)")
        }
        // April overlaps March, and brings bookings of March's last day that weren't there yet.
        let longer = Q.table(lines(month(3, 20...31)) + (1...4).map { "31.03.2025;Spaet \($0);Einkauf;-7\($0),00;EUR" } + lines(month(4, 1...30)),
                             header: Q.labelled.header.joined(separator: ";"), name: "longer.csv")
        let result = try await desk.take(longer)
        #expect(result.added == 34 && result.already == 12 && result.newOnImportedDays == 0)
        // Two late ones inside a month are named, and nothing is asked.
        let late = Q.table(lines(month(3, 10...20)) + (1...2).map { "15.03.2025;Spaet \($0);Einkauf;-7\($0),00;EUR" },
                           header: Q.labelled.header.joined(separator: ";"), name: "late.csv")
        #expect(try await desk.take(late).newOnImportedDays == 2)
        #expect(try await desk.take(longer).already == 46)
    }

    /// Rows the bank writes anew, so that each gets another id, are found by day, amount and currency, one to one.
    @Test func rowsWithOtherTextsAreNotUnknown() async throws {
        let desk = try await Self.desk(layouts: [Q.labelled])
        _ = try await desk.take(Self.table(Array(1...10)))
        func file(_ change: (Int) -> String) -> ImportFile {
            Q.table((2...8).map(change), header: Q.labelled.header.joined(separator: ";"), name: "anew.csv")
        }
        let renamed = try await desk.take(file { "0\($0).10.2025;Neuer Name \($0);Kartenumsatz;-\($0),00;EUR" })
        #expect(renamed.added + renamed.already == 7)
        // In another currency they are other payments.
        let dollars = try await desk.stopped(file { "0\($0).10.2025;Dollar \($0);Kartenumsatz;-\($0),00;USD" })
        #expect(dollars.stop?.knownDays == .init(missing: 7, rows: 7))
        await desk.cancel(dollars)
        // Each stored payment stands for one row.
        let alike = try await desk.stopped(Q.table((1...5).map { "09.10.2025;Kiosk \($0);Etwas;-9,00;EUR" },
                                                   header: Q.labelled.header.joined(separator: ";"), name: "alike.csv"))
        #expect(alike.stop?.knownDays == .init(missing: 4, rows: 5))
    }

    /// The export of some payments, then the one of all: those between were never there. With half of them there it doesn't stop.
    @Test(arguments: [false, true]) func aFilteredExportAndThenTheFullOne(half: Bool) async throws {
        let desk = try await Self.desk(layouts: [Q.labelled])
        let some = half ? [1, 2, 4, 6, 8, 10, 12] : [1, 5, 9, 12]
        _ = try await desk.take(Self.table(some, name: "filtered.csv"))
        let full = Self.table(Array(1...12), name: "full.csv")
        if half {
            #expect(try await desk.take(full).newOnImportedDays == 5)
        } else {
            let window = try await desk.stopped(full)
            #expect(window.stop?.knownDays == .init(missing: 8, rows: 10))
            #expect(window.question?.content?.newCount == 8 && window.question?.content?.alreadyCount == 4)
            #expect(try await desk.yes(window).added == 8)
        }
        #expect(try await desk.phone.ledger.payments().count == 12)
    }

    /// The days of an import that is left out count; those of what an old store held before imports were kept don't.
    @Test func whichDaysAreKnown() async throws {
        let desk = try await Self.desk(layouts: [Q.labelled]), other = Self.table(Array(5...9), other: Set(5...9), name: "other.csv")
        let first = try await desk.take(Self.table(Array(1...30)))
        try await desk.phone.setImportLeftOut(try #require(first.attemptID), to: true)
        let window = try await desk.stopped(other)
        #expect(window.stop?.knownDays == .init(missing: 5, rows: 5))

        let old = try await Self.desk()
        try await old.phone.restore(try await desk.phone.export().beforeImportHistory(schema: 8).encoded())
        #expect(try await old.phone.ledger.importRecords().map(\.earlier) == [true])
        #expect(try await old.take(other).added == 5)
    }

    /// A booking known by the bank's reference that comes with another amount keeps its own; the result names it, one alone too.
    @Test func aKnownBookingWithAnotherAmountIsNamed() async throws {
        var layout = Q.labelled
        layout.header.append("Referenz")
        layout.columns.reference = 5
        func file(_ days: ClosedRange<Int>, changed: Set<Int> = []) -> ImportFile {
            Q.table(days.map { String(format: "%02d.10.2025;Fiktiv Laden;Einkauf;-%d,%@;EUR;FICT-%d", $0, $0, changed.contains($0) ? "50" : "00", $0) },
                    header: layout.header.joined(separator: ";"))
        }
        let desk = try await Self.desk(layouts: [layout])
        _ = try await desk.take(file(1...12))
        let one = try await desk.take(file(4...4, changed: [4]))
        #expect(one.already == 1 && one.changedAmount == 1)
        #expect(ImportWording.differences([one], language: .english) == ["1 already there with another day or amount"])
        let window = try await desk.stopped(file(2...6, changed: [2, 3, 5]))
        #expect(window.stop?.knownDays == .init(missing: 3, rows: 5) && window.question?.content?.newCount == 0)
        await desk.cancel(window)
        #expect(try await desk.take(file(2...6, changed: [2, 3])).changedAmount == 2)
    }

    /// The file is another account's: the person says so, and nothing stops it there. The next file has both to choose from.
    @Test func anotherAccountTakesTheFile() async throws {
        let desk = try await Self.desk(layouts: [Q.labelled]), other = Self.table(Array(5...9), other: Set(5...9), name: "other.csv")
        let first = try #require(try await desk.take(Self.table(Array(1...30))).accountID)
        let window = try await desk.stopped(other)
        #expect(window.account?.question.chosen == .stored(first) && window.account?.question.choices.map(\.id) == [first])
        window.changeAccount(to: .new("Zweites Konto"))
        await window.settled()
        #expect(window.stop == nil && window.account?.text(language: .english) == "Account: Zweites Konto · 5 new, 0 already there")
        let result = try await desk.yes(window)
        #expect(result.added == 5 && result.accountID != first && result.newOnImportedDays == 0)
        #expect(try await desk.phone.ledger.payments().count { $0.account == first } == 30)
    }

    /// A ZIP is one file: its rows count together.
    @Test func aZipCountsAsOneFile() async throws {
        // Each of its tables shows the account's number, or they couldn't be known as one account's.
        var layout = Q.labelled
        layout.header.append("Konto")
        layout.columns.accountIban = layout.header.count - 1
        func numbered(_ file: ImportFile) -> ImportFile {
            let lines = String(decoding: file.data, as: UTF8.self).split(whereSeparator: \.isNewline).dropFirst()
            return Q.table(lines.map { "\($0);DE79000000000000000002" }, header: layout.header.joined(separator: ";"))
        }
        let desk = try await Self.desk(layouts: [layout])
        _ = try await desk.take(numbered(Self.table(Array(1...30))))
        let parts = [numbered(Self.table([5, 6], other: [5, 6])).data, numbered(Self.table([7, 8], other: [7])).data]
        let window = try await desk.stopped(.zip([("a.csv", parts[0]), ("b.csv", parts[1])]))
        #expect(window.stop?.knownDays == .init(missing: 3, rows: 4))
        await desk.cancel(window)
        #expect(try await desk.take(.zip([("a.csv", parts[0]), ("b.csv", numbered(Self.table([7, 8])).data)])).added == 2)
    }

    // MARK: another account has them

    nonisolated static let statementAccount = "iban:DE79000000000000000002"

    /// The payments of `Q.camt` as a table without an account number, and `more` of its own.
    nonisolated static func tableOf(_ ids: [String], more: Int = 0, code: String = "EUR") -> ImportFile {
        Q.table(ids.map { "02.10.2025;;Einkauf \($0);-5,00;\(code)" } + (0..<more).map { "1\($0).10.2025;Anderswo \($0);Etwas;-8\($0),00;\(code)" },
                header: Q.labelled.header.joined(separator: ";"), name: "table.csv")
    }

    /// A statement with the account's number, then a table without it: the file's payments are in the statement's account. At
    /// least three, and more than are missing there on the days it has: other days say nothing. Whoever says it is one account isn't
    /// asked about the table again.
    @Test(arguments: [("EUR", 3, 0, true), ("GBP", 3, 0, true), ("EUR", 3, 2, true), ("EUR", 3, 3, true), ("EUR", 6, 6, true), ("EUR", 3, 6, true),
                      ("EUR", 2, 7, false), ("EUR", 2, 0, false), ("EUR", 1, 1, false)])
    func aTableOfTheStatementsAccount(code: String, shared: Int, more: Int, stops: Bool) async throws {
        let ids = Array(["A", "B", "C", "D", "E", "F"].prefix(shared))
        let desk = try await Self.desk(home: try #require(HomeCurrency(code)), layouts: [Q.labelled])
        #expect(try await desk.take(Q.camt(ids.map { ($0, code) })).added == shared)
        let file = Self.tableOf(ids, more: more, code: code)
        guard stops else {
            #expect(try await desk.take(file).accountID != Self.statementAccount)
            return
        }
        let before = try await desk.phone.export()
        #expect(try await desk.give(file) == nil)
        let window = try await desk.window(), overlap = try #require(window.overlap)
        #expect(overlap.account == Self.statementAccount && overlap.name == "Bank ••0002" && overlap.beginsAccount)
        #expect(overlap.rows.count == shared && overlap.count == shared + more && overlap.adds == more)
        #expect(window.account == nil && !window.canConfirm)
        #expect(await window.yes() == false)
        #expect(try await desk.phone.export() == before)

        let result = try await desk.says(.sameAccount, in: window)
        #expect(result.accountID == Self.statementAccount && result.added == more && result.already == shared)
        #expect(try await desk.phone.ledger.accounts().count == 1)

        guard code == "EUR" else { return }
        let next = Q.table(["05.11.2025;Fiktiv Laden;Einkauf;-9,00;EUR"], header: Q.labelled.header.joined(separator: ";"), name: "next.csv")
        let saved = try await desk.take(next)
        #expect(saved.added == 1 && saved.accountID == Self.statementAccount)
    }

    /// The table's own account and the statement's both took it, as another account was picked for one file: nobody can tell whose
    /// the next one is.
    @Test func aTableTwoAccountsTookIsAskedAbout() async throws {
        let desk = try await Self.desk(layouts: [Q.labelled])
        let own = try #require(try await desk.take(Self.tableOf([], more: 2)).accountID)
        #expect(try await desk.take(Q.camt(["A", "B", "C"].map { ($0, "EUR") })).accountID == Self.statementAccount)
        #expect(try await desk.give(Self.tableOf(["A", "B", "C"])) == nil)
        let window = try await desk.window()
        #expect(window.overlap?.beginsAccount == false, "the table's account is stored")
        window.changeAccount(to: .stored(Self.statementAccount))
        await window.settled()
        #expect(try await desk.yes(window).already == 3)

        let next = Q.table(["05.11.2025;Fiktiv Laden;Einkauf;-9,00;EUR"], header: Q.labelled.header.joined(separator: ";"), name: "next.csv")
        #expect(try await desk.give(next) == nil)
        let open = try await desk.window(), question = try #require(open.account?.question)
        #expect(open.overlap == nil && question.chosen == nil && Set(question.choices.map(\.id)) == [own, Self.statementAccount])
        #expect(!open.canConfirm)
    }

    /// A known bank's file without a number, beside the account whose number came with the same table: it has an account of its own,
    /// and the fee both have on one day is two payments.
    @Test func aKnownBanksFileWithoutANumberKeepsItsOwnAccount() async throws {
        let desk = try await Self.desk(), fee = ("05", "Fiktiv Bank", "Entgelt", "4,90", "EUR")
        let numbered = HomeCurrencyStatementTest.vr("one.csv", [fee, ("06", "Fiktiv Laden", "Einkauf", "12,00", "EUR")], iban: "DE95000000000000000005")
        #expect(try await desk.take(numbered).accountID == "iban:DE95000000000000000005")
        let other = HomeCurrencyStatementTest.vr("two.csv", [fee, ("07", "Fiktiv Kiosk", "Zeitung", "2,00", "EUR")], iban: "")
        for added in [2, 0] {
            let result = try await desk.take(other)
            #expect(result.added == added && result.accountID?.hasPrefix("bank:") == true)
        }
        #expect(try await desk.stored().filter { $0.hasSuffix("-4.90") }.count == 2)
        #expect(try await desk.phone.ledger.accounts().count == 2)
    }

    /// The table first, then a statement with more: its number would begin a new account beside the table's, which has three of its
    /// payments. One whose number is another account's is told nothing.
    @Test func aStatementWithAFewOfTheTablesPayments() async throws {
        let desk = try await Self.desk(layouts: [Q.labelled])
        let table = try #require(try await desk.take(Self.tableOf(["A", "B", "C"])).accountID)
        let entries = ["A", "B", "C", "D", "E"].map { (id: $0, currency: Optional("EUR")) }, statement = Q.camt(entries)
        #expect(try await desk.give(statement) == nil)
        let window = try await desk.window()
        #expect(window.overlap?.account == table && window.overlap?.rows.count == 3 && window.overlap?.count == 5)
        #expect(window.overlap?.number == "DE79000000000000000002")
        #expect(try await desk.says(.sameAccount, in: window).added == 2)
        #expect(try await desk.take(statement).already == 5)

        let text = String(decoding: statement.data, as: UTF8.self).replacingOccurrences(of: "DE79000000000000000002", with: "DE52000000000000000003")
        let other = try await desk.take(ImportFile(name: "other.xml", data: Data(text.utf8)))
        #expect(other.added == 5 && other.accountID != table)
    }

    /// Another bank's table on the same days, without a payment in common.
    @Test func aSecondBankWithoutACommonPaymentIsntAskedAbout() async throws {
        let desk = try await Self.desk(layouts: [Q.labelled])
        #expect(try await desk.take(Q.camt(["A", "B", "C"].map { ($0, "EUR") })).added == 3)
        let result = try await desk.take(Self.tableOf([], more: 6))
        #expect(result.added == 6 && result.accountID != Self.statementAccount)
    }

    /// The table first, then the statement: it is offered the table's account, which gets the number. Its next file goes there.
    @Test(arguments: [false, true]) func aStatementOfTheTablesAccount(keepsItsOwn: Bool) async throws {
        let desk = try await Self.desk(layouts: [Q.labelled])
        let table = try #require(try await desk.take(Self.tableOf(["A", "B", "C"])).accountID)
        let statement = Q.camt([("A", "EUR"), ("B", "EUR"), ("C", "EUR"), ("D", "SEK")])
        #expect(try await desk.give(statement) == nil)
        let window = try await desk.window()
        #expect(window.overlap?.account == table && window.account == nil && !window.canConfirm)
        let result = try await desk.says(keepsItsOwn ? .other : .sameAccount, in: window)
        #expect(result.added == (keepsItsOwn ? 4 : 1) && result.accountID == (keepsItsOwn ? Self.statementAccount : table))
        let accounts = try await desk.phone.ledger.accounts()
        #expect(accounts.count == (keepsItsOwn ? 2 : 1))
        #expect(accounts.first { $0.id == (keepsItsOwn ? Self.statementAccount : table) }?.iban == "DE79000000000000000002")
        // From now on its number says it.
        #expect(try await desk.take(statement).already == 4)
        #expect(try await desk.take(Self.tableOf(["A", "B", "C"])).already == 3)
    }

    /// Two accounts with numbers can have the same fees; and what both accounts have says nothing.
    @Test func accountsWithOtherNumbersAreOtherAccounts() async throws {
        let desk = try await Self.desk(layouts: [Q.labelled]), entries = ["A", "B", "C"].map { (id: $0, currency: Optional("EUR")) }
        let first = Q.camt(entries)
        let text = String(decoding: first.data, as: UTF8.self).replacingOccurrences(of: "DE79000000000000000002", with: "DE52000000000000000003")
        #expect(try await desk.take(first).added == 3)
        #expect(try await desk.take(ImportFile(name: "second.xml", data: Data(text.utf8))).added == 3)
        #expect(try await desk.phone.ledger.accounts().count == 2)
        // Both could be the table's. Its own account has them after two times No: nothing is asked any more.
        #expect(try await desk.give(Self.tableOf(["A", "B", "C"])) == nil)
        let window = try await desk.window(), asked = try #require(window.overlap?.account)
        #expect(await window.says(.other) == false)
        #expect(window.overlap != nil && window.overlap?.account != asked)
        #expect(try await desk.says(.other, in: window).added == 3)
        #expect(try await desk.phone.ledger.accounts().count == 3)
        #expect(try await desk.take(Self.tableOf(["A", "B", "C"])).already == 3)
    }

    /// Two tables in a ZIP that name no account can't be told to be one, though all their payments are in one currency.
    @Test func aZipOfTablesWithoutAnAccountIsRefusedForThat() async throws {
        let desk = try await Self.desk(layouts: [Self.twoDates])
        let files = [Self.dated(1...4, name: "a.csv"), Self.dated(5...8, name: "b.csv")]
        let result = try await desk.take(ImportFile.zip(files.map { ($0.name, $0.data) }))
        #expect(result.failed && result.error?.description(language: .english)
                == "Aresium can’t tell that all files in this ZIP are from one account in one currency. Nothing was imported. Unzip it and import them one by one.")
        #expect(try await desk.stored().isEmpty)
    }

    /// A table whose rows name two accounts.
    @Test func aTableOfSeveralAccountsIsRefusedForThat() async throws {
        var layout = Self.twoDates
        layout.header.append("Auftragskonto")
        layout.columns.accountIban = 6
        let desk = try await Self.desk(layouts: [layout])
        let result = try await desk.take(Q.table(["01.10.2025;01.10.2025;Fiktiv Laden;Eins;-1,00;EUR;DE09000000000000000001",
                                                  "02.10.2025;02.10.2025;Fiktiv Laden;Zwei;-2,00;EUR;DE79000000000000000002"],
                                                 header: layout.header.joined(separator: ";")))
        #expect(result.failed && result.error?.description(language: .english)
                == "This file has payments from several accounts. Nothing was imported. Export one account at a time.")
        #expect(try await desk.stored().isEmpty)
    }

    /// Before the Yes the window says, as the result does, that a known booking keeps the amount it is stored with.
    @Test func theWindowSaysThatAKnownAmountDiffers() async throws {
        var layout = Q.labelled
        layout.header.append("Referenz")
        layout.columns.reference = 5
        func file(_ cents: String) -> ImportFile {
            Q.table((1...4).map { "0\($0).10.2025;Fiktiv Laden;Einkauf;-\($0),\($0 == 4 ? cents : "00");GBP;FICT-\($0)" },
                    header: layout.header.joined(separator: ";"))
        }
        let desk = try await Self.desk(home: T.pounds, layouts: [layout])
        for (cents, notes) in [("00", []), ("50", ["1 already there with another day or amount"])] {
            #expect(try await desk.give(file(cents)) == nil)
            let window = try await desk.window(), question = try #require(window.question)
            #expect(window.stop == nil && window.canConfirm && FileCheckWording.notes(question, language: .english) == notes)
            #expect(ImportWording.differences([try await desk.yes(window)], language: .english) == notes)
        }
        #expect(try await desk.stored().last == "2025-10-04 -4.00")
    }

    // MARK: other columns than before

    private func asked(_ file: ImportFile, _ layout: CsvLayout, _ phone: PhoneBackend) async throws -> (FileQuestion, ImportAttempt) {
        let attempt = ImportAttempt(file: file, choice: ImportChoice(layout: layout))
        guard case let .question(question) = try await phone.answer(for: attempt, with: attempt.choice)
        else { throw EngineError.invalidAnswer("no question") }
        var confirmed = attempt
        confirmed.choice.yes = question.content
        return (question, confirmed)
    }

    /// On days nobody imported yet only a line tells that the confirmed columns read the table another way, while payments of its
    /// earlier files are there. What is confirmed is what the next file is read with.
    @Test func otherColumnsAreNamedOnNewDays() async throws {
        let desk = try await Self.desk(layouts: [Self.twoDates]), phone = desk.phone
        _ = try await desk.take(Self.dated(1...8, later: [3]))
        let file = Self.dated(20...25, later: [22, 23], name: "next.csv")
        var renamed = Self.twoDates
        (renamed.name, renamed.header) = ("Fiktivbank", ["BUCHUNGSTAG", "Wertstellung", "name", "Zweck", "Betrag", "Waehrung"])
        #expect(try await asked(file, renamed, phone).0.earlier == nil, "it reads the same")

        let (question, attempt) = try await asked(file, Self.byValueDate, phone)
        #expect(question.earlier == .date("Buchungstag") && question.stop == nil && question.content?.newCount == 6)
        let saved = try #require(try await phone.importFiles(attempts: [attempt]).first)
        #expect(saved.added == 6 && saved.newOnImportedDays == 0)
        #expect(try await phone.ledger.layouts().map(\.columns.date) == [1])
        #expect(try await asked(file, Self.byValueDate, phone).0.earlier == nil, "now it is the saved one")
        #expect(try await asked(file, Self.twoDates, phone).0.earlier == .date("Wertstellung"))

        // Nothing is left that was read the old way.
        for record in try await phone.ledger.importRecords() { try await phone.deleteImport(record.id, plan: try await phone.deletionPlan(record.id)) }
        #expect(try await asked(file, Self.twoDates, phone).0.earlier == nil)
    }

    /// A confirmed file of new days is interrupted, and a backup comes back whose files of this table were read another way: Retry
    /// writes nothing and shows that.
    @Test func anOldRetryAfterARestoreShowsTheOtherColumns() async throws {
        let backup = try await Self.desk(layouts: [Self.byValueDate])
        _ = try await backup.take(Self.dated(1...8, later: [3]))
        let desk = try await Self.desk(), work = PhoneWork(desk.phone), file = Self.dated(20...25, later: [22])
        #expect(try await desk.give(file) == nil)
        work.intercept[.importFiles] = { throw CancellationError() }
        await desk.imports.confirm(try #require(desk.imports.question), ImportChoice(layout: Self.twoDates))
        await desk.imports.pendingImportsFinished()
        #expect(desk.imports.canRetry)
        let restored = try await backup.phone.export()
        try await desk.phone.restore(restored.encoded())
        let before = try await desk.phone.export()
        await desk.imports.importAndWait()
        #expect(try await desk.phone.export() == before)
        let window = try await desk.window()
        #expect(window.whatChanged == "A backup was restored in the meantime. Please check this file again.")
        #expect(window.question?.earlier == .date("Wertstellung") && window.stop == nil && window.question?.content?.newCount == 6)
        #expect(try await desk.yes(window).added == 6)
        #expect(try await desk.phone.ledger.layouts().map(\.columns.date) == [0])
    }

    @Test func theLineNamesWhatEarlierFilesUsed() {
        let base = Self.twoDates
        func changed(_ change: (inout CsvLayout) -> Void) -> EarlierReading? {
            var layout = base
            change(&layout)
            return layout.difference(from: base)
        }
        #expect(changed { ($0.name, $0.profile, $0.currency, $0.idNumberFormat) = ("x", "y", "SEK", "en") } == nil)
        #expect(changed { $0.columns.date = 1 } == .date("Buchungstag"))
        #expect(changed { $0.dateFormat = "MM/DD/YYYY" } == .dateFormat("DD.MM.YYYY"))
        #expect(changed { $0.columns.amount = 3 } == .amount("Betrag"))
        #expect(changed { $0.numberFormat = "en" } == .numberFormat("de"))
        #expect(changed { $0.invertSign = true } == .direction && changed { $0.invertSign = false } == nil)
        #expect(changed { ($0.columns.counterparty, $0.columns.text) = ([3], [2]) } == .name("Name"))
        #expect(changed { $0.columns.text = nil } == .text("Zweck"))
        #expect(changed { $0.columns.currency = nil } == .currency("Währung"))
        #expect(changed { $0.columns.fees = [3] } == .otherwise)
        var columns = base
        (columns.columns.amount, columns.columns.debit, columns.columns.credit) = (nil, 3, 4)
        #expect(base.difference(from: columns) == .amounts(out: "Zweck", in: "Betrag"))
        #expect(FileCheckWording.earlier(.date("Buchungstag"), language: .english) == "Earlier files used “Buchungstag” as the date.")
        #expect(FileCheckWording.earlier(.dateFormat("DD/MM/YYYY"), language: .english) == "Earlier files were read with dates like 31/12/2026.")
        #expect(FileCheckWording.earlier(.amounts(out: "Soll", in: "Haben"), language: .german)
            == "Frühere Dateien haben „Soll“ als Ausgaben und „Haben“ als Einnahmen genommen.")
    }

    // MARK: the made-up files of real banks

    /// Each bank's files one after the other, in both orders and again: nothing stops.
    @Test(arguments: [["monzo.csv", "monzo.2.csv"], ["lloyds.csv", "lloyds.2.csv"], ["bofa.csv", "bofa.2.csv"], ["chase.csv", "chase.2.csv"],
                      ["barclays-uk.csv", "barclays-uk.whole.csv"], ["chase-card.csv"], ["uk-month-names.csv"]])
    func aBanksFilesFitEachOther(names: [String]) async throws {
        for order in [names, names.reversed()] {
            try await T.open(UkUsFiles.region(of: names[0])) {
                let desk = try await Self.desk(home: HomeProposal.current)
                for name in order + order {
                    let file = try UkUsFiles.file(name)
                    if try await desk.give(file) != nil { continue }
                    let window = try await desk.window()
                    #expect(window.stop == nil, "\(name) in \(order)")
                    if window.question?.content == nil, let first = window.account?.question.choices.first {
                        window.changeAccount(to: .stored(first.id))
                        await window.settled()
                    }
                    #expect(window.stop == nil && window.canConfirm, "\(name) in \(order)")
                    _ = try await desk.yes(window)
                }
            }
        }
    }

    /// German banks' files in every order: a CSV after an Excel file of the same days, a statement, a ZIP.
    @Test func germanFilesFitEachOther() async throws {
        let names = ["dkb.csv", "xlsx-dkb.xlsx", "vrbank.csv", "camt.xml", "zip-camt.zip"]
        for order in [names, names.reversed()] {
            let desk = try await Self.desk()
            for name in order + order { #expect(try await desk.give(PhoneTest.fixture(name)) != nil, "\(name) in \(order)") }
        }
    }

    /// The import is deleted while the window shows two rows read differently: a Yes to them writes nothing and the window shows what is so now.
    @Test func aYesToAStopIsForTheRowsItShowed() async throws {
        let desk = try await Self.desk(layouts: [Self.twoDates]), file = Self.dated(1...6, later: [2, 4])
        _ = try await desk.take(file)
        _ = try await desk.take(Self.dated(4...4, later: [4], name: "one.csv"))
        try await desk.phone.saveLayout(Self.byValueDate)
        let window = try await desk.stopped(file)
        #expect(window.canConfirm)
        let id = try #require(try await desk.phone.ledger.importRecords().last).id
        try await desk.phone.deleteImport(id, plan: try await desk.phone.deletionPlan(id))
        let before = try await desk.phone.export()
        #expect(await window.yes())
        await desk.imports.importAndWait()
        #expect(try await desk.phone.export() == before)
        let again = try await desk.window()
        #expect(again.whatChanged == "Your stored payments have changed. Please check this file again.")
        #expect(again.stop?.readDifferently?.rows.count == 1 && again.question?.content?.newCount == 6)
    }
}
