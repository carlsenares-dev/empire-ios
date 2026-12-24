import Foundation
import Testing
@testable import Aresium

// What the tests of a file beside the stored payments share: a table whose rows can be read in more than one way, and a desk
// that says whether a file was stopped. What a test expects is counted from the rows by hand or by a small sum.

/// One row of a made-up bank's table.
nonisolated struct FitRow: Hashable, Sendable {
    let booking: OutsideBooking
    /// Its value date; the booking day where a test doesn't care.
    let valued: String
    /// The bank's own id for the booking.
    var reference: String?

    init(_ day: String, _ cents: Int, _ shop: String, _ text: String = "Purchase", valued: String? = nil, reference: String? = nil) {
        booking = OutsideBooking(day, cents, shop, text)
        self.valued = valued ?? day
        self.reference = reference
    }

    func `in`(_ code: String) -> FitRow {
        var row = FitRow(booking.day, booking.cents, booking.shop, booking.text, valued: valued, reference: reference)
        row.code = code
        return row
    }
    var code = "GBP"

    /// `04/03/2026`
    static func written(_ day: String) -> String { day.split(separator: "-").reversed().joined(separator: "/") }
}

/// The bank's table: dates as in the UK, money out and money in apart, and a value date beside the booking day.
nonisolated enum FitTable {
    static let headings = ["Booked", "Valued", "Name", "Details", "Money out", "Money in", "Currency"]

    static func layout(hasReference: Bool = false, hasHeadings: Bool = true) -> CsvLayout {
        CsvLayout(separator: ";", header: hasHeadings ? headings + (hasReference ? ["Reference"] : []) : [],
                  columnCount: hasHeadings ? nil : headings.count, dateFormat: "DD/MM/YYYY", numberFormat: "en",
                  columns: .init(date: 0, valueDate: 1, debit: 4, credit: 5, counterparty: [2], text: [3], currency: 6,
                                 reference: hasReference ? 7 : nil))
    }

    static func cells(_ rows: [FitRow], hasReference: Bool = false) -> [[String]] {
        rows.map { row in
            let booking = row.booking
            return [FitRow.written(booking.day), FitRow.written(row.valued), booking.shop, booking.text,
                    booking.cents < 0 ? booking.unsigned : "", booking.cents < 0 ? "" : booking.unsigned, row.code]
                + (hasReference ? [row.reference ?? ""] : [])
        }
    }

    /// `headings`: nil for none.
    static func file(_ rows: [FitRow], hasReference: Bool = false, headings: [String]? = headings, separator: String = ";",
                     name: String) -> ImportFile {
        let first = headings.map { [$0 + (hasReference ? ["Reference"] : [])] } ?? []
        return ImportFile(name: name, data: OutsideFiles.data(first + cells(rows, hasReference: hasReference), separator: separator))
    }
}

/// Another way to read the same table.
nonisolated enum FitReading: CaseIterable, Sendable {
    case dayAndMonth, outAndIn, valueDate

    func turned(_ layout: CsvLayout) -> CsvLayout {
        var layout = layout
        switch self {
        case .dayAndMonth: layout.dateFormat = "MM/DD/YYYY"
        case .outAndIn: (layout.columns.debit, layout.columns.credit) = (layout.columns.credit, layout.columns.debit)
        case .valueDate: (layout.columns.date, layout.columns.valueDate) = (layout.columns.valueDate ?? 1, layout.columns.date)
        }
        return layout
    }

    /// What the row says when it is read this way.
    func read(_ row: FitRow) -> OutsideBooking {
        let booking = row.booking, parts = booking.day.split(separator: "-")
        return switch self {
        case .dayAndMonth: OutsideBooking("\(parts[0])-\(parts[2])-\(parts[1])", booking.cents, booking.shop, booking.text, row.code)
        case .outAndIn: OutsideBooking(booking.day, -booking.cents, booking.shop, booking.text, row.code)
        case .valueDate: OutsideBooking(row.valued, booking.cents, booking.shop, booking.text, row.code)
        }
    }

    /// Back to the columns the table really has.
    @MainActor func putRight(_ columns: ColumnCheckModel) async {
        switch self {
        case .dayAndMonth: columns.setDateFormat("DD/MM/YYYY")
        case .outAndIn:
            columns.choose(.debit, column: 4)
            columns.choose(.credit, column: 5)
        case .valueDate:
            columns.choose(.date, column: 0)
            columns.choose(.valueDate, column: 1)
        }
        await columns.settled()
    }
}

extension [FitRow] {
    /// The rows as they are meant.
    func lines() -> [String] { map { OutsideBooking.line($0.booking.day, Decimal($0.booking.cents) / 100, $0.code) }.sorted() }
    func `in`(_ code: String) -> [FitRow] { map { $0.in(code) } }
}

extension OutsideDesk {
    /// Gives one file; its window, if it opens one.
    func opens(_ file: ImportFile) async throws -> FileCheckModel? {
        await give(file)
        return imports.question == nil ? nil : try await window()
    }

    /// Whether the window needs more than a Yes: a stop, or an account nobody can propose.
    func isStopped(_ window: FileCheckModel) -> Bool { window.stop != nil || !window.canConfirm }

    /// Gives a file that fits. Euros ask nothing, unless several accounts took its table; other currencies open the window
    /// with the account line, which proposes the right one and says nothing against the file. `to`: picked, where the window
    /// rightly leaves the account open.
    @discardableResult
    func fits(_ file: ImportFile, added: Int, already: Int = 0, late: Int? = nil, to pick: AccountPick? = nil,
              at place: SourceLocation = #_sourceLocation) async throws -> PhoneImportResult {
        if let window = try await opens(file) {
            let isEuro = try await phone.ledger.homeCurrency() == .euro
            let hasSeveral = try await phone.ledger.accounts().contains { $0.id.hasPrefix("acct:") }
            #expect(!isEuro || hasSeveral, "\(file.name): euros don’t ask", sourceLocation: place)
            if let pick { await self.pick(account: pick, in: window) }
            #expect(window.stop == nil, "\(file.name) is stopped", sourceLocation: place)
            #expect(window.canConfirm, "\(file.name) needs more than a Yes", sourceLocation: place)
            try await yes(window)
        }
        #expect(imports.question == nil, "\(file.name) still asks", sourceLocation: place)
        let result = try #require(result(of: file.name), sourceLocation: place)
        #expect(result.added == added && result.already == already, "\(file.name): \(result.added) new, \(result.already) there",
                sourceLocation: place)
        if let late { #expect(result.newOnImportedDays == late, "\(file.name)", sourceLocation: place) }
        return result
    }

    /// Gives a file that doesn't fit: its window says so, and nothing is written, neither before an answer nor by a Yes that
    /// isn't offered. `in`: the account picked, where the window leaves it open.
    func stops(_ file: ImportFile, in account: AccountPick? = nil, at place: SourceLocation = #_sourceLocation) async throws -> FileCheckModel {
        let before = try await phone.export()
        let window = try #require(try await opens(file), "\(file.name) is stored without a word", sourceLocation: place)
        if let account, window.account?.question.chosen != account { await pick(account: account, in: window) }
        #expect(window.stop != nil, "\(file.name) isn’t stopped", sourceLocation: place)
        #expect(try await phone.export() == before, sourceLocation: place)
        return window
    }

    /// What the window's buttons offer.
    func choices(_ window: FileCheckModel) -> FileCheckChoices {
        FileCheckChoices(window.question, canChangeColumns: window.question?.columns != nil)
    }

    func leaveOut(_ name: String) async throws {
        let record = try #require(try await phone.ledger.importRecords().first { $0.fileName == name }, "no import \(name)")
        try await phone.setImportLeftOut(record.id, to: true)
    }
}

/// The table above says what it should: read by the engine alone, each reading gives the bookings the tests expect of it.
@MainActor
@Suite(.ownHomeCurrency)
struct ImportFitDeskOutsideTests {
    @Test(arguments: [nil] + FitReading.allCases.map(Optional.some)) func theTableReadsAsTheTestsSay(_ other: FitReading?) async throws {
        let engine = try PhoneTest.engine()
        let rows = [FitRow("2026-02-03", -320, "Quarz Cafe", valued: "2026-02-04"), FitRow("2026-03-05", 184_000, "Lumen Works"),
                    FitRow("2026-05-05", -1_250, "Tavrix")]
        let expected = rows.map { (other?.read($0) ?? $0.booking).line() }.sorted()
        for hasHeadings in [true, false] {
            let right = FitTable.layout(hasHeadings: hasHeadings), layout = other?.turned(right) ?? right
            let file = FitTable.file(rows, headings: hasHeadings ? FitTable.headings : nil, name: "table")
            let read = try await engine.readBankFile(file.data, layouts: [layout], options: ReadBasis().options())
            #expect(read.transactions.map { OutsideBooking.line($0.day, Decimal(string: $0.amount) ?? 0, $0.currency) }.sorted() == expected)
        }
    }
}
