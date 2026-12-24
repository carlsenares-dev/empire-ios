import Foundation
import SwiftData
import Testing
@testable import Aresium

private extension PhoneLedger {
    /// A layout as an earlier version stored it: the id of a table without headings said nothing about its width.
    func insertLayoutForTest(_ layout: CsvLayout, id: String) throws {
        modelContext.insert(StoredLayout(id: id, layout: try JSONEncoder().encode(layout), savedAt: .distantPast))
        try saveChanges()
    }

    func recordForTest(_ id: UUID) throws -> LedgerImport? { try importRecords().first { $0.id == id } }
}

/// What an import remembers about the file it was read from and about what its result said. Everything is made up.
@MainActor
@Suite(.serialized)
struct ImportRecordTests {
    private typealias T = HomeTest
    private typealias Q = ImportQuestionTests

    private static let tables = [FileTable(header: ["Date", "Name ", "Betrag (€)"], separator: ","),
                                 FileTable(header: [], separator: ";", columns: 7)]
    private static let fields = ["tables", "keptOtherCurrency", "sameDayOtherCurrency", "changedAmount", "newOnImportedDays"]

    /// Three payments in pounds; the next file has the first in dollars, the second with another amount and a twin of the
    /// third in dollars.
    private static let stored = T.file([T.row("one"), T.row("two", amount: "-7.00"), T.row("three", amount: "-9.00")])
    private static func differing(tables: [FileTable]? = tables) -> BankFile {
        var file = T.file([T.row("one", "USD"), T.row("two", amount: "-8.00"), T.row("four", "USD", amount: "-9.00")])
        file.tables = tables
        return file
    }

    private func add(_ file: BankFile, to phone: PhoneBackend, as id: UUID = UUID()) async throws -> AddedPayments {
        try await phone.ledger.add(file, account: T.account, fileName: "fictional.csv", attemptID: id)
    }

    private func restored(_ data: Data, _ engine: AresiumEngine) async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend(engine: engine)
        try await phone.restore(data)
        return phone
    }

    private func expectRefused(_ data: Data, _ engine: AresiumEngine, _ comment: Comment) async throws {
        do {
            _ = try await restored(data, engine)
            Issue.record("restored: \(comment)")
        } catch LedgerError.invalidExport {
        } catch { Issue.record("\(comment): \(error)") }
    }

    // MARK: kept

    @Test func aRecordComesThroughSaveRelaunchAndBackup() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        try await T.open {
            let phone = try await PhoneTest.backend(storage: storage), id = UUID(), again = UUID(), counted = UUID()
            _ = try await add(Self.stored, to: phone)
            _ = try await add(Self.differing(), to: phone, as: id)
            let record = try #require(try await phone.ledger.recordForTest(id))
            #expect(record.tables == Self.tables)
            #expect(record.keptOtherCurrency == 1 && record.sameDayOtherCurrency == 1 && record.changedAmount == 1)
            #expect(record.newOnImportedDays == nil)

            // Nothing new in it, and its tables are kept all the same.
            #expect(try await add(Self.differing(), to: phone, as: again).added == 0)
            #expect(try await phone.ledger.recordForTest(again)?.tables == Self.tables)
            try await phone.ledger.insertImportForTest(LedgerImport(id: counted, account: T.account.id, fileName: "counted.csv",
                importedAt: .now, earlier: false, newCount: 3, alreadyCount: 0, markedCount: 0, tables: [], newOnImportedDays: 2))

            let records = try await phone.ledger.importRecords()
            await phone.ledger.end()
            let next = try await PhoneTest.backend(storage: storage)
            #expect(try await next.ledger.importRecords() == records)
            let backup = try await next.export()
            let other = try await restored(backup.encoded(), next.engine)
            #expect(try await other.ledger.importRecords() == records)
            #expect(try await other.export() == backup)
            let last = try #require(try await other.ledger.recordForTest(counted))
            #expect(last.newOnImportedDays == 2 && last.tables == [], "an empty list stays one")
        }
    }

    @Test func aCountBelowNoneIsRefused() async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend()
            _ = try await add(Self.stored, to: phone)
            let good = try await phone.export()
            for field: WritableKeyPath<LedgerImport, Int?> in [\.keptOtherCurrency, \.sameDayOtherCurrency, \.changedAmount, \.newOnImportedDays] {
                var file = good
                file.imports[0][keyPath: field] = -1
                try await expectRefused(file.encoded(), phone.engine, "\(field)")
            }
            _ = try await restored(good.encoded(), phone.engine)
        }
    }

    // MARK: older stores and backups

    @Test func anOlderStoreKnowsNoneOfIt() async throws {
        let storage = PhoneTest.storage(), id = UUID()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        try await T.writeV10(storage) { context in
            context.insert(LedgerSchemaV10.Account(id: "fictional", name: "Fictional", iban: nil, bank: nil, currency: "EUR"))
            context.insert(LedgerSchemaV10.ImportRecord(LedgerImport(id: id, account: "fictional", fileName: "f.csv",
                importedAt: .distantPast, earlier: false, newCount: 0, alreadyCount: 4, markedCount: 0)))
        }
        let ledger = try await T.opened(storage)
        let record = try #require(try await ledger.recordForTest(id))
        #expect(record.tables == nil && record.resultCounts.isEmpty && record.alreadyCount == 4)
        let counts = try #require(try await ledger.recordedImport(id)?.1)
        #expect(counts.already == 4 && counts.keptOtherCurrency == 0 && counts.sameDayOtherCurrency == 0 && counts.changedAmount == 0)
    }

    @Test(arguments: [11, 12]) func anOlderBackupHasNoneOfIt(schema: Int) async throws {
        let phone = try await PhoneCountingTests.backend()
        _ = try await add(T.file([T.row("one", "EUR")]), to: phone)
        let old = try await phone.export().beforeHomeCurrency(schema: schema).encoded()
        #expect(Self.fields.allSatisfy { !String(decoding: old, as: UTF8.self).contains($0) })
        let record = try #require(try await restored(old, phone.engine).ledger.importRecords().first)
        #expect(record.tables == nil && record.resultCounts.isEmpty && record.newCount == 1)
        let plain = try #require(JSONSerialization.jsonObject(with: old) as? [String: Any])
        for name in Self.fields {
            let filled: Any = if name == "tables" { [Any]() } else { 1 }
            for value in [filled, NSNull()] {
                var file = plain
                var imports = try #require(file["imports"] as? [[String: Any]])
                imports[0][name] = value
                file["imports"] = imports
                try await expectRefused(JSONSerialization.data(withJSONObject: file), phone.engine, "\(name) = \(value) in \(schema)")
            }
        }
    }

    // MARK: a replay

    @Test func aReplaySaysTheSameAfterARelaunch() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        try await T.open {
            let phone = try await PhoneTest.backend(storage: storage)
            let attempt = ImportAttempt(file: ImportFile(name: "fictional.csv", data: Data()))
            _ = try await add(Self.stored, to: phone)
            let first = try await add(Self.differing(), to: phone, as: attempt.id)
            // Stopped here: the result was never shown.
            await phone.ledger.end()
            let next = try await PhoneTest.backend(storage: storage)
            // It says what it said then, whatever the store adds up in by now.
            _ = try await next.ledger.setHomeCurrency(.euro)
            let replay = try await add(Self.differing(), to: next, as: attempt.id)
            #expect(replay.added == first.added && replay.already == first.already)
            #expect(replay.keptOtherCurrency == 1 && replay.sameDayOtherCurrency == 1 && replay.changedAmount == 1)
            let result = try #require(try await next.importFiles(attempts: [attempt]).first)
            #expect(result.replayedAttempt && ImportWording.differences([result], language: .english).count == 3)
        }
    }

    // MARK: the tables of a file

    @Test func theEngineNamesTheTables() throws {
        func read(_ more: String) throws -> BankFile {
            try JSONDecoder().decode(BankFile.self, from: Data(#"{"format":"csv","transactions":[]\#(more)}"#.utf8))
        }
        let named = #"[{"header":["Date","Name ","Betrag (€)"],"separator":","},{"header":[],"separator":";","columns":7}]"#
        #expect(try read(#","tables":\#(named)"#).tables == Self.tables)
        #expect(try read(#","tables":[]"#).tables == [])
        #expect(try read("").tables == nil && read(#","tables":null"#).tables == nil)
    }

    /// A table without headings with this many columns: the amount is the last one.
    private static func bare(_ width: Int) -> CsvLayout {
        CsvLayout(separator: ";", header: [], columnCount: width, dateFormat: "DD.MM.YYYY", numberFormat: "de",
                  columns: .init(date: 0, amount: width - 1, counterparty: [1], text: [2]))
    }

    private static func bareFile(_ width: Int) -> ImportFile {
        let more = String(repeating: ";x", count: width - 4)
        let rows = ["01.10.2025;Fiktiv Laden;Eins\(more);-12,00", "02.10.2025;Fiktiv Kiosk;Zwei\(more);-3,50"]
        return ImportFile(name: "bare-\(width).csv", data: Data((rows.joined(separator: "\n") + "\n").utf8))
    }

    /// A bank statement has no table, which is known; a table file the engine names none for says nothing about it.
    @Test func anImportKeepsTheTablesTheEngineNames() async throws {
        let phone = try await PhoneCountingTests.backend()
        for layout in [Q.german, Self.bare(5)] { try await phone.saveLayout(layout) }
        for file in [Q.open, Q.open, Self.bareFile(5), Q.camt([("A", "EUR")]), Q.mt940, Q.paypal] {
            let result = try #require(try await phone.importConfirmed([file]).first)
            #expect(!result.failed && !result.asks, "\(file.name)")
        }
        let records = try await phone.ledger.importRecords().sorted { $0.importedAt < $1.importedAt }
        try #require(records.count == 6)
        #expect(records[1].newCount == 0 && records[1].alreadyCount == 2)
        let open = [FileTable(header: Q.german.header, separator: ";")]
        let paypal = [FileTable(header: ["Datum", "Name", "Typ", "Währung", "Brutto", "Netto", "Transaktionscode",
                                         "Auswirkung auf Guthaben", "Absender E-Mail-Adresse"], separator: ",")]
        #expect(records.map(\.tables) == [open, open, [FileTable(header: [], separator: ";", columns: 5)], [], [], paypal])
        #expect(T.file([T.row("one")]).knownTables == nil)
    }

    // MARK: tables without headings

    @Test func twoWidthsWithoutHeadingsKeepTheirColumns() async throws {
        let phone = try await PhoneCountingTests.backend()
        #expect(PhoneLedger.tableKey(Self.bare(4)) != PhoneLedger.tableKey(Self.bare(5)))
        // With headings the width says nothing.
        #expect(PhoneLedger.tableKey(FileTable(header: ["A"], separator: ";", columns: 4))
            == PhoneLedger.tableKey(FileTable(header: ["a", ""], separator: ";")))
        // A file's own headings are neither trimmed nor cut; a layout's are.
        #expect(PhoneLedger.tableKey(FileTable(header: [" Datum ", "Text", "Betrag (€)", " ", ""], separator: ";"))
            == PhoneLedger.tableKey(FileTable(header: ["Datum", "Text", "Betrag (€)"], separator: ";")))
        // An answer about sending a format holds for the same tables as before.
        #expect(BankFormat.key(of: Self.bare(4)) == BankFormat.key(of: Self.bare(5)))

        try await phone.ledger.insertLayoutForTest(Self.bare(4), id: ";")
        try await phone.saveLayout(Self.bare(5))
        #expect(try await phone.ledger.layouts() == [Self.bare(5), Self.bare(4)])
        var other = Self.bare(4)
        other.name = "Fiktiv"
        try await phone.saveLayout(other)
        #expect(try await phone.ledger.layouts() == [other, Self.bare(5)], "the same width is replaced")

        for width in [4, 5, 4] {
            let result = try #require(try await phone.importConfirmed([Self.bareFile(width)]).first)
            #expect(!result.asks && result.added + result.already == 2, "\(width) columns")
        }
        let backup = try await phone.export()
        #expect(Set(backup.layouts.map(\.columnCount)) == [4, 5])
        #expect(try await restored(backup.encoded(), phone.engine).ledger.layouts().count == 2)
    }
}
