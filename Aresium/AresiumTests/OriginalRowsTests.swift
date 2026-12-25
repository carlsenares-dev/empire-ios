import Foundation
import Testing
@testable import Aresium

/// The original rows of stored payments: when two are the same text, and how long reading those of a full account takes.
/// Every file is made up and read by the real engine.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct OriginalRowsTests {
    private typealias Q = ImportQuestionTests

    /// The rows of a file as text, in its order.
    private func texts(_ file: ImportFile, _ engine: AresiumEngine, layouts: [CsvLayout] = []) async throws -> [String?] {
        let read = try await engine.readBankFile(file.data, layouts: layouts, options: ReadBasis().options())
        #expect(read.transactions.count >= 2, "\(file.name)")
        var originals = OriginalRows()
        return read.transactions.map { originals.text(of: $0.raw) }
    }

    /// The same export has the same rows. A bank's Excel file writes days and amounts another way than its CSV file, so
    /// their rows are never the same.
    @Test func aRowIsTheSameInTheSameKindOfFileOnly() async throws {
        let engine = try PhoneTest.engine()
        let csv = try PhoneTest.fixture("dkb.csv"), excel = try PhoneTest.fixture("xlsx-dkb.xlsx")
        let rows = try await texts(csv, engine), cells = try await texts(excel, engine)
        #expect(rows.allSatisfy { $0 != nil } && cells.allSatisfy { $0 != nil })
        #expect(try await texts(csv, engine) == rows)
        #expect(try await texts(excel, engine) == cells)
        #expect(rows.count == cells.count && Set(rows).isDisjoint(with: Set(cells)))
        #expect(rows.contains { $0?.contains("06.02.25") == true } && cells.contains { $0?.contains("2025-02-06") == true })
    }

    /// Spelling and order of the headings and empty cells make no difference; a cell's text does. What a store keeps of a
    /// row is the same text as the row itself.
    @Test func headingsAreComparedAsTablesAre() throws {
        var originals = OriginalRows()
        func text(_ fields: [String: String]) -> String? { originals.text(of: .object(fields.mapValues { .string($0) })) }
        let row = text(["Buchungstag": "01.10.2025", "Empfänger": "Fiktiv Laden", "Betrag (€)": "-12,00"])
        #expect(row != nil)
        #expect(text(["BUCHUNGSTAG ": "01.10.2025", "Empfaenger": "Fiktiv Laden", "Betrag (€)": "-12,00", "Column 4": ""]) == row)
        #expect(text(["Buchungstag": "01.10.2025", "Empfänger": "Fiktiv Laden", "Betrag (€)": "-12,01"]) != row)
        #expect(text(["Buchungstag": "Fiktiv Laden", "Empfänger": "01.10.2025", "Betrag (€)": "-12,00"]) != row)
        let stored = try JSONEncoder().encode(JSONValue.object(["Betrag (€)": .string("-12,00"), "Empfänger": .string("Fiktiv Laden"),
                                                                "Buchungstag": .string("01.10.2025")]))
        #expect(originals.text(of: stored) == row)
        #expect(originals.text(of: try JSONEncoder().encode(JSONValue.null)) == nil)
        #expect(originals.text(of: .object(["Amt": .object(["#text": .string("5.00")])])) == nil, "a CAMT entry")
    }

    // MARK: a full account

    /// 5,000 bookings of two years with the twelve columns of a bank's file, in as many files.
    private static func files(_ count: Int) -> [ImportFile] {
        let header = "Buchungsdatum;Wertstellung;Status;Zahlungspflichtige*r;Zahlungsempfänger*in;Verwendungszweck;Umsatztyp;IBAN;Betrag (€);Gläubiger-ID;Mandatsreferenz;Kundenreferenz"
        let rows = (0..<5_000).map { index -> String in
            let month = index * 24 / 5_000, day = index * 24 % 5_000 * 28 / 5_000 + 1
            let date = String(format: "%02d.%02d.%02d", day, month % 12 + 1, 23 + month / 12)
            return "\(date);\(date);Gebucht;Erika Mustermann;Fiktiv Laden \(index % 97);Einkauf Nummer \(index) im fiktiven Laden;Ausgang;DE79000000000000000002;-\(index % 90 + 1),\(10 + index % 90);DE98ZZZ09999999999;FICT-MANDAT-\(index % 97);FICT-\(index)"
        }
        let size = (rows.count + count - 1) / count
        return stride(from: 0, to: rows.count, by: size).map { start in
            ImportFile(name: "\(start).csv", data: Data(([header] + rows[start..<min(start + size, rows.count)]).joined(separator: "\n").utf8))
        }
    }

    // Limits are multiples of a plain reading of the same rows, in processor time: a busy or slower machine changes both alike.

    /// The shortest of three runs, in seconds of processor time.
    private func time(_ work: () async throws -> Void) async rethrows -> Double {
        var times: [Double] = []
        for _ in 0..<3 {
            let start = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
            try await work()
            times.append(Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - start) / 1e9)
        }
        return times.min()!
    }

    private func plainReading(of rows: [Data]) async -> Double {
        await time { #expect(rows.count { (try? JSONDecoder().decode(JSONValue.self, from: $0)) != nil } == rows.count) }
    }

    /// Every original row of the account is read to compare a file with it, and to know the tables of imports that kept none.
    @Test func theRowsOfAFullAccountAreReadInTime() async throws {
        let phone = try await PhoneTest.backend()
        _ = try await phone.setHomeCurrency(.euro)
        for file in Self.files(24) {
            var read = try await phone.engine.readBankFile(file.data, layouts: [], options: ReadBasis().options())
            read.tables = nil
            _ = try await phone.ledger.add(read, account: LedgerAccount(id: "bank:old", name: "Old"), fileName: file.name)
        }
        let raws = try await phone.ledger.rawRowsForTest()
        #expect(raws.count == 5_000)

        let fast = await time {
            var originals = OriginalRows()
            #expect(raws.count { originals.text(of: $0) != nil } == 5_000)
        }
        let plain = await plainReading(of: raws)
        let tables = try await time {
            let known = try await phone.ledger.tablesForTest()
            #expect(known.count == 24 && known.allSatisfy { $0.isCertain && $0.rowHeadings.count == 1 })
        }
        print("ORIGINAL ROWS 5000: text \(fast) s, as any JSON \(plain) s, tables of 24 imports \(tables) s")
        #expect(fast < 4 * plain && tables < 15 * plain)
    }

    /// A file of new days beside the full account: what it would do is known at once.
    @Test func aFileBesideAFullAccountIsJudgedInTime() async throws {
        let phone = try await PhoneTest.backend()
        _ = try await phone.setHomeCurrency(.euro)
        func made(_ file: ImportFile) async throws -> ReadFile {
            var read = try await phone.engine.readBankFile(file.data, layouts: [], options: ReadBasis().options())
            read.tables = nil
            return ReadFile(file: read, name: file.name, attemptID: UUID(), basis: try await phone.ledger.readBasis(), choice: ImportChoice(),
                            check: try read.checkedCurrencies(), account: AccountKey.account(for: read), firstHome: .decided(.euro))
        }
        let files = Self.files(25)
        for file in files.dropLast() {
            let read = try await made(file)
            _ = try await phone.ledger.add(read.file, account: read.account, fileName: file.name)
        }
        let last = try await made(#require(files.last))
        let judged = try await time {
            guard case let .ready(content) = try await phone.ledger.admit(last) else { Issue.record("it asks"); return }
            #expect(content.newCount == 200 && content.alreadyCount == 0)
        }
        let plain = await plainReading(of: try await phone.ledger.rawRowsForTest(last.account.id))
        print("JUDGED beside 4800: \(judged) s, the rows as any JSON \(plain) s")
        #expect(judged < 40 * plain)
    }
}

private extension PhoneLedger {
    func rawRowsForTest(_ account: String = "bank:old") throws -> [Data] { try storedPayments(of: account).map(\.raw) }

    func tablesForTest() throws -> [ImportTables] {
        try importTables(of: importRecords(), payments: ["bank:old": storedPayments(of: "bank:old")]).map(\.tables)
    }
}
