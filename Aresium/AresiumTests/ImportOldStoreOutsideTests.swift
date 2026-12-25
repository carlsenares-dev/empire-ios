import Foundation
import Testing
@testable import Aresium

/// Stores that are older than what an import remembers of its file today: a restored backup, imports without the newer fields, and one
/// "earlier" import for everything. Files that fit are still not stopped, and files that don't still are, as far as the store can
/// tell. Everything is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportOldStoreOutsideTests {
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    /// `backup`: as it is made today. `withoutFields`: the imports don't say which table they came from. `schema12`: a backup from
    /// before other home currencies. `earlier`: one import for all payments of the account.
    nonisolated enum Age: CaseIterable { case backup, withoutFields, schema12, earlier }

    /// The desk's backup as a store of that age would have made it, restored on another phone.
    private static func restored(_ desk: OutsideDesk, _ age: Age) async throws -> OutsideDesk {
        var export = try await desk.phone.export()
        switch age {
        case .backup: break
        case .withoutFields:
            for index in export.imports.indices {
                (export.imports[index].tables, export.imports[index].changedAmount, export.imports[index].newOnImportedDays) = (nil, nil, nil)
                (export.imports[index].keptOtherCurrency, export.imports[index].sameDayOtherCurrency) = (nil, nil)
            }
        case .schema12: export = export.beforeHomeCurrency(schema: 12)
        case .earlier:
            let account = try #require(export.imports.first).account, id = UUID()
            #expect(export.accounts.count == 1)
            export.imports = [LedgerImport(id: id, account: account, fileName: nil, importedAt: Date(timeIntervalSince1970: 1_770_000_000), earlier: true,
                                           newCount: export.payments.count, alreadyCount: 0, markedCount: 0)]
            for index in export.payments.indices {
                export.payments[index].importIDs = [id]
                export.payments[index].keyImports = export.payments[index].keyImports?.mapValues { _ in [id] }
            }
        }
        let new = try await OutsideDesk.open(nil)
        try await new.phone.restore(try export.encoded())
        #expect(try await new.homes() == desk.homes())
        return new
    }

    private static func month(_ month: Int, _ days: ClosedRange<Int>, _ code: String, shop: String = "Quarz Shop") -> [B] {
        days.map { B(String(format: "2026-%02d-%02d", month, $0), -(month * 1_000 + $0), "\(shop) \($0)", "Purchase", code) }
    }

    /// Ages with the currencies they can be in.
    nonisolated static let cases = Age.allCases.flatMap { age in (age == .schema12 ? ["EUR"] : ["EUR", "GBP"]).map { (age, $0) } }

    /// January and March are there. The same files again, February between them, and a file over all of it are no reason to stop, and
    /// nothing counts twice.
    @Test(arguments: cases) func filesThatFit(_ age: Age, home: String) async throws {
        for isStatement in [false, true] {
            func file(_ bookings: [B], _ name: String) -> ImportFile { isStatement ? F.camt(bookings, name: name) : F.table(bookings, name: name) }
            let old = try await OutsideDesk.open(home, layouts: [F.layout()])
            let january = Self.month(1, 1...20, home), february = Self.month(2, 3...22, home), march = Self.month(3, 1...20, home)
            try await old.fits(file(january, "january"), added: 20, to: .new("Mine"))
            try await old.fits(file(march, "march"), added: 20)
            let desk = try await Self.restored(old, age), homes = try await desk.homes()

            try await desk.fits(file(march, "march again"), added: 0, already: 20, late: 0)
            try await desk.fits(file(february, "february"), added: 20, late: 0)
            let all = january + february + march, april = Self.month(4, 1...5, home)
            try await desk.fits(file(all + april, "all"), added: 5, already: 60, late: 0)
            #expect(try await desk.lines() == (all + april).lines(), "\(isStatement)")
            let now = try await desk.homes()
            #expect(homes.allSatisfy { now[$0.key] == $0.value } && Set(now.values).count == 1)
        }
    }

    /// Payments the account never had, on days between the first and the last booking of an import. The one "earlier" import says nothing
    /// about its days: it doesn't stop them, but the next import speaks for its own days.
    @Test(arguments: cases) func manyThatWereNeverThere(_ age: Age, home: String) async throws {
        let old = try await OutsideDesk.open(home, layouts: [F.layout()]), march = Self.month(3, 1...20, home)
        try await old.fits(F.table(march, name: "march"), added: 20, to: .new("Mine"))
        let desk = try await Self.restored(old, age)
        // With one payment that is there, so its account is known.
        let others = [march[4]] + Self.month(3, 6...11, home, shop: "Tavrix Shop").map { B($0.day, $0.cents - 400, $0.shop, $0.text, home) }
        if age == .earlier {
            try await desk.fits(F.table(others, name: "others"), added: 6, already: 1, late: 0)
            // The import just made goes from the 5th to the 11th.
            let more = (6...9).map { B("2026-03-0\($0)", -9_000 - $0, "Lumen Shop \($0)", "Order", home) }
            let window = try await desk.stops(F.table([march[4]] + more, name: "more"))
            #expect(window.stop?.knownDays.map { [$0.missing, $0.rows] } == [4, 4])
        } else {
            let window = try await desk.stops(F.table(others, name: "others"))
            #expect(window.stop?.knownDays.map { [$0.missing, $0.rows] } == [6, 7])
            #expect(desk.choices(window).newPayments == 6)
            try await desk.yes(window)
            #expect(try await desk.lines() == (march + others.dropFirst()).lines())
        }
    }

    /// The rows are kept with the payments, however old the import is: read another way they are recognised.
    @Test(arguments: cases) func theSameRowsReadAnotherWay(_ age: Age, home: String) async throws {
        let rows = (2...9).map { FitRow("2026-03-0\($0)", -100 - $0, "Quarz Shop \($0)") }.filter { $0.booking.day != "2026-03-03" }.in(home)
        for other in FitReading.allCases where other != .valueDate {
            let old = try await OutsideDesk.open(home, layouts: [FitTable.layout()])
            try await old.fits(FitTable.file(rows, name: "march"), added: 7, to: .new("Mine"))
            let desk = try await Self.restored(old, age)
            try await desk.phone.saveLayout(other.turned(FitTable.layout()))
            let window = try await desk.stops(FitTable.file(rows, name: "again")), reread = try #require(window.stop?.readDifferently)
            #expect(reread.rows.count == 7 && reread.isCertain && desk.choices(window).newPayments == nil)
            #expect(reread.earlier.imports.map(\.name) == [age == .earlier ? nil : "march"])
            #expect(reread.earlier.loss.payments == 7)
            // Its words name the days where there is no name.
            let words = ImportWording.readDifferently(reread, language: .english)
            #expect(words.remedy.contains(age == .earlier ? "Mar" : "march"), "\(words.remedy)")
        }
    }
}
