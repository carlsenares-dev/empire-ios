import Foundation
import Testing
@testable import Aresium

/// What a file's window showed is what is stored after its Yes: the payments, their account and currency, the columns and what
/// the store adds up in. With one of the answers missing nothing is stored at all. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportShownIsSavedOutsideTests {
    private typealias T = HomeTest
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    enum Kind: CaseIterable { case knownTable, unknownTable, unknownOpenTable, bank, camt, mt940, excel, openExcel, statements, zippedTable }

    /// Two equal coffees on one day, money in, and both sides of a month's end.
    private static func bookings(_ code: String?) -> [B] {
        [B("2026-03-04", -320, "Quarz Cafe", "Coffee", code), B("2026-03-04", -320, "Quarz Cafe", "Coffee", code),
         B("2026-03-17", 184_000, "Lumen Works", "Salary", code), B("2026-03-31", -4_599, "Tavrix Books", "Atlas", code),
         B("2026-04-01", -65_000, "Quarzway Homes", "Rent", code)]
    }

    private static func file(_ kind: Kind) -> (file: ImportFile, bookings: [B]) {
        let open = bookings(nil), stated = bookings("GBP")
        return switch kind {
        case .knownTable: (F.table(open, hasCurrency: false), open)
        case .unknownTable: (F.unknown(stated), stated)
        case .unknownOpenTable: (F.unknown(open, hasCurrency: false), open)
        case .bank: (F.bank(open), open)
        case .camt: (F.camt(open), open)
        case .mt940: (F.mt940(open, closing: "EUR"), open)
        case .excel: (F.excel(stated), stated)
        case .openExcel: (F.excel(open, hasCurrency: false), open)
        case .statements: (.zip([("march.xml", F.camt(Array(open.prefix(4))).data), ("april.xml", F.camt(Array(open.suffix(1))).data)]), open)
        case .zippedTable: (.zip([("march.csv", F.table(open, hasCurrency: false).data)]), open)
        }
    }

    private static func fields(_ payment: BankTxn) -> String {
        [payment.externalId, payment.day, payment.amount, payment.currency, payment.description, payment.counterparty ?? ""].joined(separator: " | ")
    }
    private static func fields(_ payment: LedgerPayment) -> String {
        [payment.externalId, String(payment.bookingDate.prefix(10)), payment.amount, payment.currency, payment.text, payment.counterparty ?? ""].joined(separator: " | ")
    }

    @Test(arguments: Kind.allCases, [nil, "EUR", "GBP", "USD"] as [String?])
    func theWindowIsWhatIsStored(_ kind: Kind, home: String?) async throws {
        try await T.open("GB") {
            let known = kind == .knownTable || kind == .zippedTable ? [F.layout(hasCurrency: false)] : []
            let desk = try await OutsideDesk.open(home, layouts: known), before = try await desk.phone.export()
            let (file, bookings) = Self.file(kind)
            await desk.give(file)
            let window = try await desk.window()
            await desk.pick(rows: "USD", account: .new("Shown account"), in: window)
            let question = try #require(window.question), shown = try #require(question.content), account = window.account
            #expect(try await desk.phone.export() == before, "looking stores nothing")
            // The window's own lines are the file's.
            let shownLines = shown.payments.map { B.line($0.day, Decimal(string: $0.amount) ?? 0, $0.currency) }.sorted()
            #expect(shownLines == bookings.lines(open: "USD"))
            #expect(shown.newCount == bookings.count && shown.alreadyCount == 0)
            #expect(!window.payments.isEmpty)
            for payment in window.payments { #expect(shown.payments.contains { Self.fields($0) == Self.fields(payment) }) }

            try await desk.yes(window)
            #expect(desk.imports.question == nil && !desk.imports.canRetry)
            #expect(try await desk.lines() == bookings.lines(open: "USD"))
            let stored = try await desk.payments()
            let storedFields = stored.map { Self.fields($0) }.sorted(), shownFields = shown.payments.map { Self.fields($0) }.sorted()
            #expect(storedFields == shownFields)
            #expect(stored.allSatisfy { $0.account == shown.account && $0.homeAtImport == shown.home.code })
            #expect(desk.result(of: file.name)?.added == bookings.count && desk.result(of: file.name)?.already == 0)

            let after = try await desk.phone.export()
            #expect(after.homeCurrency == shown.home.code)
            if let home { #expect(shown.home.code == home) }
            else { #expect(shown.home.code == (bookings[0].code ?? "USD"), "the file's own currency, or the answer's") }
            #expect(after.accounts.map(\.id) == [shown.account])
            if let account { #expect(after.accounts.first?.name == account.question.name && account.question.name == "Shown account") }
            #expect(after.imports.count == 1 && after.imports.first?.newCount == bookings.count && after.imports.first?.fileName == file.name)
            if let columns = question.layout {
                #expect(after.layouts.count == 1)
                let saved = try #require(after.layouts.first)
                #expect(saved.header == columns.header && saved.columns == columns.columns && saved.separator == columns.separator)
                #expect(saved.dateFormat == columns.dateFormat && saved.numberFormat == columns.numberFormat && saved.invertSign == columns.invertSign)
            } else {
                #expect(after.layouts.map(\.columns) == known.map(\.columns), "no columns were shown")
            }
        }
    }

    /// A pounds or dollars store asks which account a table without an account number is from; one with a number it knows.
    @Test(arguments: ["GBP", "USD"]) func onlyAFileWithoutANumberAsksForItsAccount(home: String) async throws {
        let desk = try await OutsideDesk.open(home, layouts: [F.layout(), F.layout(hasNumber: true)])
        let bookings = [B("2026-03-04", -320, "Quarz Cafe", "Coffee", home)]
        for file in [F.camt(bookings), F.mt940(bookings, code: home), F.table(bookings, number: F.iban), F.bank(bookings, number: F.iban)] {
            await desk.give(file)
            #expect(desk.imports.question == nil, "\(file.name)")
        }
        #expect(try await desk.phone.ledger.accounts().map(\.id) == ["iban:" + F.iban])
        for file in [F.table(bookings), F.bank(bookings)] {
            await desk.give(file)
            #expect(try await desk.window().account != nil, "\(file.name)")
            try await desk.skip()
        }
    }

    /// Nobody can tell whether two tables without an account number are one account's: a ZIP of them is refused whole.
    @Test(arguments: [nil, "EUR", "GBP"] as [String?]) func aZipOfTwoTablesWithoutANumberLeavesNothing(home: String?) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(home, layouts: [F.layout()]), before = try await desk.phone.export()
            let both = Self.bookings("GBP")
            await desk.give(.zip([("march.csv", F.table(Array(both.prefix(4))).data), ("april.csv", F.table(Array(both.suffix(1))).data)]))
            #expect(desk.imports.question == nil && desk.imports.canRetry)
            #expect(try await desk.phone.export() == before)
        }
    }

    // MARK: one answer missing

    enum Missing: CaseIterable { case yes, rows, account, home, layout }

    /// The answers differ from what the window proposes, so the file would be stored otherwise without one of them.
    @Test(arguments: Missing.allCases) func withoutOneAnswerNothingIsStored(_ missing: Missing) async throws {
        try await T.open("GB") {
            let isNew = missing == .home || missing == .layout
            let desk = try await OutsideDesk.open(isNew ? nil : "GBP", layouts: [F.layout(hasCurrency: false)])
            let file: ImportFile, bookings: [B]
            var choice: ImportChoice
            switch missing {
            case .home:
                // One payment in each currency: the file can't say what a new store adds up in.
                bookings = [B("2026-03-04", -320, "Quarz Cafe", "Coffee", "GBP"), B("2026-03-05", -500, "Tavrix", "Map", "EUR")]
                file = F.bank(bookings)
                choice = ImportChoice(home: .euro)
            case .layout:
                bookings = Self.bookings("GBP")
                file = F.unknown(bookings)
                await desk.give(file)
                choice = ImportChoice(layout: try #require(try await desk.window().question?.layout), goesTo: .new("Named by hand"))
                try await desk.skip()
            case .yes, .rows, .account:
                bookings = Self.bookings(nil)
                file = F.table(bookings, hasCurrency: false)
                choice = ImportChoice(rows: "USD", goesTo: .new("Named by hand"))
            }
            let whole = try await desk.phone.confirming(ImportAttempt(file: file, choice: choice))
            #expect(whole.choice.yes != nil)
            choice = whole.choice
            switch missing {
            case .yes: choice.yes = nil
            case .rows: choice.rows = nil
            case .account: choice.goesTo = nil
            case .home: choice.home = nil
            case .layout: choice.layout = nil
            }
            var partial = whole
            partial.choice = choice
            let before = try await desk.phone.export()
            let result = try #require(try await desk.phone.importFiles(attempts: [partial]).first)
            #expect(result.asks && result.added == 0 && !result.failed)
            #expect(try await desk.phone.export() == before)

            let saved = try #require(try await desk.phone.importFiles(attempts: [whole]).first)
            #expect(saved.added == bookings.count && !saved.asks)
            #expect(try await desk.lines() == bookings.lines(open: "USD"))
            #expect(try await desk.phone.ledger.homeCurrency()?.code == (missing == .home ? "EUR" : "GBP"))
            if missing != .home { #expect(try await desk.phone.ledger.accounts().map(\.name) == ["Named by hand"]) }
        }
    }

    /// A Yes belongs to the file it was given to: another file with the same name isn't stored by it.
    @Test func aYesDoesNotSaveAnotherFile() async throws {
        let desk = try await OutsideDesk.open("GBP", layouts: [F.layout()])
        let shown = try await desk.phone.confirming(ImportAttempt(file: F.table([B("2026-03-04", -320)])))
        let before = try await desk.phone.export()
        for other in [[B("2026-03-04", -321)], [B("2026-03-05", -320)], [B("2026-03-04", 320)], [B("2026-03-04", -320), B("2026-03-04", -320)],
                      [B("2026-03-04", -320, "Quarz Kiosk", "Purchase", "USD")]] {
            let result = try #require(try await desk.phone.importFiles(attempts: [ImportAttempt(file: F.table(other), choice: shown.choice)]).first)
            #expect(result.asks && result.added == 0)
        }
        #expect(try await desk.phone.export() == before)
        #expect(try await desk.phone.importFiles(attempts: [shown]).first?.added == 1)
    }

    /// A save that fails leaves nothing behind: no account, columns, home currency or payment. The same answers then save it all.
    @Test(arguments: [nil, "EUR", "GBP"] as [String?]) func aFailedSaveLeavesNothing(home: String?) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(home), bookings = Self.bookings("GBP")
            let before = try await desk.phone.export()
            await desk.give(F.unknown(bookings))
            let window = try await desk.window()
            await desk.phone.ledger.failNextSaveForTesting()
            try await desk.yes(window)
            #expect(try await desk.phone.export() == before)
            #expect(desk.imports.canRetry && desk.imports.question == nil && desk.imports.waitingCount == 1)
            await desk.retry()
            #expect(!desk.imports.canRetry && desk.imports.question == nil, "the answers are kept")
            #expect(try await desk.lines() == bookings.lines())
            let after = try await desk.phone.export()
            #expect(after.accounts.count == 1 && after.layouts.count == 1 && after.imports.count == 1 && after.homeCurrency == (home ?? "GBP"))
        }
    }
}
