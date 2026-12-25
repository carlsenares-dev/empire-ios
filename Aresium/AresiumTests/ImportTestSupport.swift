import Foundation
import Testing
@testable import Aresium

// Files that leave their currency open, and the person's answer for them. Everything here is made up.

extension PhoneLedger {
    /// Saves payments in this account, as a file whose window the person confirmed. `home`: what the file decides in a store
    /// that adds up in nothing yet. `basis`: what it was read with, compared with the store first; nil: what the store has.
    /// `layout`: the columns the person confirmed.
    @discardableResult
    func add(_ file: BankFile, account: LedgerAccount, fileName: String, attemptID: UUID = UUID(),
             home: HomeCurrency = HomeProposal.current, expecting basis: ReadBasis? = nil, saving layout: CsvLayout? = nil,
             at date: Date = .now) throws -> AddedPayments {
        if let (_, counts) = try recordedImport(attemptID) { return counts }
        let check = (try? file.checkedCurrencies())
            ?? CurrencyCheck(votes: [:], fileCurrency: nil, proposed: HomeCurrency.euro.code, proposedFrom: .unknown, proposedRows: 0)
        let read = ReadFile(file: file, name: fileName, attemptID: attemptID, basis: try basis ?? readBasis(),
                            choice: ImportChoice(layout: layout), check: check, account: account, firstHome: .decided(home))
        if basis != nil { _ = try admit(read) }
        guard !file.transactions.isEmpty || file.statementProblems?.isEmpty == false else {
            return AddedPayments(accountName: account.name, skippedBookedCount: file.skippedBookedCount ?? 0)
        }
        return try save(read, as: plan(file, account: account, attemptID: attemptID), in: account, at: date)
    }
}

extension PhoneBackend {
    /// The attempt with a Yes to what its window would show for its answers.
    func confirming(_ attempt: ImportAttempt) async throws -> ImportAttempt {
        var attempt = attempt
        attempt.choice.yes = nil
        if case let .question(question) = try await answer(for: attempt, with: attempt.choice) { attempt.choice.yes = question.content }
        return attempt
    }

    /// Imports files whose open payments the person has confirmed to be in this currency.
    @discardableResult
    func importConfirmed(_ files: [ImportFile], in currency: String = "EUR") async throws -> [PhoneImportResult] {
        var results: [PhoneImportResult] = []
        for file in files {
            let attempt = try await confirming(ImportAttempt(file: file, choice: ImportChoice(rows: currency)))
            results += try await importFiles(attempts: [attempt])
        }
        return results
    }

    func answer(for attempt: ImportAttempt, assuming rows: String?, layout: CsvLayout?) async throws -> ReadAnswer {
        try await answer(for: attempt, with: ImportChoice(rows: rows, layout: layout))
    }
}

extension ImportQuestion {
    var attempt: ImportAttempt {
        switch self {
        case let .layout(request): request.attempt ?? ImportAttempt(file: request.file)
        case let .dates(request): request.attempt
        case let .confirm(request): request.attempt
        }
    }
}

extension ImportStore {
    /// The file whose columns have to be confirmed.
    var layoutRequest: LayoutRequest? {
        if case let .layout(request)? = question { request } else { nil }
    }

    /// The file that can be read and asks something else.
    var currencyRequest: ConfirmRequest? {
        if case let .confirm(request)? = question { request } else { nil }
    }

    /// The person confirms a file's window with these answers.
    func confirm(_ asked: ImportQuestion, _ choice: ImportChoice) async {
        var choice = choice
        if case let .question(shown)? = try? await phone?.answer(for: asked.attempt, with: choice) { choice.yes = shown.content }
        confirmed(asked, choice: choice)
    }

    /// Confirms a currency for the file that asks for one, and imports it. `goesTo`: its account; nil: the proposed one.
    func confirmCurrency(_ code: String = "EUR", goesTo: AccountPick? = nil) async throws {
        let request = try #require(currencyRequest)
        await confirm(.confirm(request), ImportChoice(rows: code, goesTo: goesTo))
        await importAndWait()
    }
}

extension FileCheckModel {
    /// The person says Yes once the window shows what that does.
    func confirms() async -> Bool {
        await settled()
        return await yes()
    }

    /// The person says whose payments the other account's are; a reading is confirmed before that. Returns whether that was all.
    func says(_ answer: ImportAnswers.Overlap.Answer) async -> Bool {
        await settled()
        goOn()
        return await say(answer)
    }
}

extension ImportFile {
    /// A ZIP of these files, stored without compression.
    static func zip(_ files: [(name: String, data: Data)], name zipName: String = "fiktiv.zip") -> ImportFile {
        func number(_ value: Int, _ bytes: Int) -> [UInt8] { (0..<bytes).map { UInt8(value >> (8 * $0) & 0xFF) } }
        func checksum(_ data: Data) -> UInt32 {
            var value = UInt32.max
            for byte in data {
                value ^= UInt32(byte)
                for _ in 0..<8 { value = value & 1 == 1 ? value >> 1 ^ 0xEDB8_8320 : value >> 1 }
            }
            return ~value
        }
        var archive = Data(), directory = Data()
        for (name, data) in files {
            // Version, flags, method, time and date, checksum, both sizes, the lengths of the name and of what follows it.
            var entry = number(20, 2) + number(0, 8)
            entry += number(Int(checksum(data)), 4) + number(data.count, 4) + number(data.count, 4)
            entry += number(name.utf8.count, 2) + number(0, 2)
            directory.append(contentsOf: number(0x0201_4B50, 4) + number(20, 2))
            directory.append(contentsOf: entry)
            directory.append(contentsOf: number(0, 10) + number(archive.count, 4))
            directory.append(contentsOf: name.utf8)
            archive.append(contentsOf: number(0x0403_4B50, 4))
            archive.append(contentsOf: entry)
            archive.append(contentsOf: name.utf8)
            archive.append(data)
        }
        var end = number(0x0605_4B50, 4) + number(0, 4)
        end += number(files.count, 2) + number(files.count, 2)
        end += number(directory.count, 4) + number(archive.count, 4) + number(0, 2)
        return ImportFile(name: zipName, data: archive + directory + Data(end))
    }

    /// An Excel file with these sheets, each its rows of text.
    static func workbook(_ sheets: [[[String]]], name: String = "fiktiv.xlsx") -> ImportFile {
        func escaped(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        }
        func each(_ part: (Int) -> String) -> String { sheets.indices.map { part($0 + 1) }.joined() }
        let parts = [
            ("[Content_Types].xml", "<Types/>"),
            ("xl/workbook.xml", "<workbook><sheets>\(each { "<sheet name=\"Sheet \($0)\" r:id=\"r\($0)\"/>" })</sheets></workbook>"),
            ("xl/_rels/workbook.xml.rels", "<Relationships>\(each { "<Relationship Id=\"r\($0)\" Target=\"worksheets/sheet\($0).xml\" Type=\"x/worksheet\"/>" })</Relationships>"),
        ] + sheets.enumerated().map { index, rows in
            let cells = rows.map { row in
                "<row>\(row.map { "<c t=\"inlineStr\"><is><t>\(escaped($0))</t></is></c>" }.joined())</row>"
            }
            return ("xl/worksheets/sheet\(index + 1).xml", "<worksheet><sheetData>\(cells.joined())</sheetData></worksheet>")
        }
        return zip(parts.map { (name: $0.0, data: Data($0.1.utf8)) }, name: name)
    }
}
