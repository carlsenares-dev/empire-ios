import Foundation
import Testing
@testable import Aresium

/// Columns the person confirmed for an unknown table are used for its next files unasked. Confirmed wrongly they are no dead end:
/// a file they can't read asks how it looks, and they go with the last import that was read with them. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportSavedColumnsTests {
    /// Every day is a month too, so the dates read both ways.
    nonisolated private static let short = [
        FitRow("2026-03-02", -1_250, "Quarz Cafe"), FitRow("2026-03-04", 184_000, "Lumen Works", "Salary"),
        FitRow("2026-03-07", -4_599, "Tavrix Books"), FitRow("2026-03-09", -700, "Quarz Kiosk"),
    ]
    /// The same rows and later ones, which read only one way.
    nonisolated private static let full = short + [FitRow("2026-03-18", -2_000, "Quarz Garden"), FitRow("2026-03-27", -65_000, "Quarzway Homes", "Rent")]

    /// The person confirms the columns by hand: as they are, or read this other way.
    private static func confirm(_ other: FitReading?, _ window: FileCheckModel, in desk: OutsideDesk) async throws {
        while window.step != .columns {
            try #require(window.canSayNo)
            window.no()
            await window.settled()
        }
        let columns = try #require(window.columns)
        await columns.settled()
        await (other ?? .dayAndMonth).putRight(columns)
        switch other {
        case .dayAndMonth: columns.setDateFormat("MM/DD/YYYY")
        case .outAndIn:
            columns.choose(.debit, column: 5)
            columns.choose(.credit, column: 4)
        case .valueDate, nil: break
        }
        await columns.settled()
        try #require(await columns.confirm(), "\(columns.previewProblem ?? "\(String(describing: columns.stop))")")
        await desk.imports.pendingImportsFinished()
    }

    /// A short file is read wrongly, then a fuller one comes. Whatever the person does next, both files end up with the right payments.
    @Test(arguments: [FitReading.dayAndMonth, .outAndIn], ["EUR", "GBP", "USD"])
    func wrongColumnsAreNoDeadEnd(_ other: FitReading, home: String) async throws {
        let desk = try await OutsideDesk.open(home), short = Self.short.in(home), full = Self.full.in(home)
        try await Self.confirm(other, try #require(try await desk.opens(FitTable.file(short, name: "short"))), in: desk)
        #expect(try await desk.lines() == short.map(other.read).lines().map { $0.replacingOccurrences(of: "GBP", with: home) })

        let window = try await desk.opens(FitTable.file(full, name: "full"))
        if other == .dayAndMonth {
            // 18 and 27 are no months: the window asks how the file looks, and its first suggestion reads it.
            let window = try #require(window, "the file is refused")
            #expect(window.problem == nil && window.payments.first?.day == "2026-03-02")
            // Pounds and dollars ask for the account where none of the payments are in it.
            if window.account?.question.chosen == nil {
                let account = try #require(try await desk.phone.ledger.accounts().first)
                await desk.pick(account: .stored(account.id), in: window)
            }
            // Right, but it has the short file's rows, which are stored differently: that import has to go.
            #expect(window.stop?.readDifferently?.earlier.imports.map(\.name) == ["short"] && !window.canConfirm)
            try await desk.skip()
        } else if let window {
            // The saved columns read it, as wrongly as before.
            try await desk.yes(window)
        }
        #expect(try await desk.phone.ledger.layouts().count == 1)
        for name in try await desk.fileNames() { try await desk.deleteImport(of: name) }
        #expect(try await desk.phone.ledger.layouts().isEmpty)

        try await Self.confirm(nil, try #require(try await desk.opens(FitTable.file(short, name: "short again")), "it asks again"), in: desk)
        try await desk.fits(FitTable.file(full, name: "full again"), added: 2, already: 4)
        #expect(try await desk.lines() == full.lines())
    }

    /// The person deletes nothing first: what they confirm for the fuller file replaces the saved columns.
    @Test func aYesReplacesTheSavedColumns() async throws {
        let desk = try await OutsideDesk.open("EUR"), later = Self.full.suffix(2).map { $0.in("EUR") }
        try await Self.confirm(.dayAndMonth, try #require(try await desk.opens(FitTable.file(Self.short.in("EUR"), name: "short"))), in: desk)
        #expect(try await desk.phone.ledger.layouts().map(\.dateFormat) == ["MM/DD/YYYY"])
        try await Self.confirm(nil, try #require(try await desk.opens(FitTable.file(later, name: "later")), "the file is refused"), in: desk)
        #expect(try await desk.phone.ledger.layouts().map(\.dateFormat) == ["DD/MM/YYYY"])
        #expect(try await desk.lines().filter { later.lines().contains($0) } == later.lines())
    }

    /// A file that nothing reads says what is wrong with it, not how it could look.
    @Test func aDamagedFileIsStillRefused() async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: [FitTable.layout()])
        let whole = String(decoding: FitTable.file(Self.full.in("EUR"), name: "").data, as: UTF8.self)
        #expect(try await desk.opens(ImportFile(name: "cut", data: Data((whole + "\"28/03/2026\";\"28/03/2026\";\"Quarz\"\n").utf8))) == nil)
        #expect(desk.result(of: "cut")?.failed == true)
    }

    /// While another import of the table is there its columns stay, also when that one was left out.
    @Test func columnsStayWithTheirImports() async throws {
        let desk = try await OutsideDesk.open("EUR", layouts: [FitTable.layout(), OutsideFiles.layout()])
        try await desk.fits(FitTable.file(Self.short.in("EUR"), name: "one"), added: 4)
        try await desk.fits(FitTable.file(Self.full.in("EUR"), name: "two"), added: 2, already: 4)
        try await desk.leaveOut("two")
        try await desk.deleteImport(of: "one")
        #expect(try await desk.phone.ledger.layouts().count == 2)
        try await desk.deleteImport(of: "two")
        // Nothing was read with the other table's columns, so they weren't meant.
        #expect(try await desk.phone.ledger.layouts().map(\.header) == [OutsideFiles.layout().header])
    }
}
