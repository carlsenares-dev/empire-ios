import Foundation
import Testing
@testable import Aresium

/// What the question about another account says is what the save does, for one payment and for many, in both languages. What was left out
/// is said in the result and on the import's own page, and before an import is deleted whose payments others left out. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportLeftOutWordsOutsideTests {
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    private static let number = "iban:" + F.iban
    private static let languages = [AppLanguage.english, .german]

    private static func month(_ month: Int, _ count: Int, _ code: String) -> [B] {
        (0..<count).map { B(String(format: "2026-%02d-%02d", month, $0 % 28 + 1), -(month * 10_000 + $0 * 10), "Quarz Shop \($0)", "Purchase", code) }
    }
    private static func numbers(_ text: String?) -> [Int] {
        (text ?? "").split { !$0.isNumber }.compactMap { Int($0) }
    }

    /// How many payments the other account has, and how many are new. `isTwice`: one that is there is in the file twice, as two purchases;
    /// `isZipped`: the file is two statements that overlap.
    nonisolated struct Size: Sendable { let there: Int, new: Int, isTwice: Bool, isZipped: Bool }
    nonisolated static let sizes = [
        Size(there: 3, new: 0, isTwice: false, isZipped: false), Size(there: 3, new: 1, isTwice: false, isZipped: false),
        Size(there: 3, new: 2, isTwice: true, isZipped: false), Size(there: 60, new: 180, isTwice: false, isZipped: false),
        Size(there: 12, new: 5, isTwice: false, isZipped: true),
    ]

    private struct Case {
        let desk: OutsideDesk, table: String, march: [B], rows: [B], file: ImportFile
        /// How many of the file's payments the table has.
        let there: Int
    }
    /// The table's account, called "Table" where the person names it, has March; the file has it too and goes on.
    private static func open(_ size: Size, _ home: String, own: Bool) async throws -> Case {
        let desk = try await OutsideDesk.open(home), march = month(3, size.there, home), april = month(4, size.new, home)
        if own { try await desk.take(F.camt(month(1, 4, home), name: "january")) }
        let table = try #require(try await desk.take(F.bank(march, name: "table"), to: .new("Table")).accountID)
        let rows = march + (size.isTwice ? [march[0]] : []) + april, half = rows.count / 2
        let file = size.isZipped ? ImportFile.zip([("a.xml", F.camt(Array(rows.prefix(half + 3))).data), ("b.xml", F.camt(Array(rows.dropFirst(half))).data)], name: "file")
            : F.camt(rows, name: "file")
        return Case(desk: desk, table: table, march: march, rows: rows, file: file, there: size.there)
    }

    // MARK: the window

    @Test(arguments: sizes, ["EUR", "GBP"]) func aNewAccountsNumbers(_ size: Size, home: String) async throws {
        for answer in [ImportAnswers.Overlap.Answer.sameAccount, .other] {
            let it = try await Self.open(size, home, own: false), window = try #require(try await it.desk.opens(it.file))
            let overlap = try #require(window.overlap)
            #expect(overlap.beginsAccount && overlap.account == it.table && overlap.pairs.count == 3)
            for language in Self.languages {
                let words = OverlapWords(overlap, language: language)
                #expect(Self.numbers(words.found) == [it.there, it.rows.count], "\(words.found)")
                #expect(Self.numbers(words.yesDoes) == [it.rows.count - it.there], "\(words.yesDoes ?? "")")
                #expect(Self.numbers(words.noDoes) == [it.rows.count, it.there], "\(words.noDoes ?? "")")
                #expect(words.found.contains(overlap.name) && words.yesDoes?.contains(overlap.name) == true)
                #expect(words.number?.replacingOccurrences(of: " ", with: "").contains(F.iban) == true, "the file shows its number")
            }
            #expect(await window.says(answer))
            await it.desk.imports.pendingImportsFinished()
            let result = try #require(it.desk.result(of: "file")), isSame = answer == .sameAccount
            #expect(result.added == (isSame ? it.rows.count - it.there : it.rows.count))
            #expect(result.already == (isSame ? it.there : 0) && result.leftOut == [])
            #expect(try await it.desk.lines() == (isSame ? it.rows : it.march + it.rows).lines())
        }
    }

    /// One payment is one, in the sentence too.
    @Test func oneIsAdded() async throws {
        let it = try await Self.open(Self.sizes[1], "EUR", own: false), window = try #require(try await it.desk.opens(it.file))
        let overlap = try #require(window.overlap)
        func does(_ language: AppLanguage) -> String { OverlapWords(overlap, language: language).yesDoes ?? "" }
        #expect(does(.english).hasPrefix("Adds 1 to “\(overlap.name)”."))
        // The German sentence for one says "1 kommt", not "1 kommen".
        #expect(does(.german).hasPrefix("1 kommt zu „\(overlap.name)“"), "\(does(.german))")
    }

    @Test(arguments: sizes, ["EUR", "GBP"]) func aStoredAccountsNumbers(_ size: Size, home: String) async throws {
        for answer in [ImportAnswers.Overlap.Answer.leaveOut, .other] {
            let it = try await Self.open(size, home, own: true), desk = it.desk, window = try #require(try await desk.opens(it.file))
            let overlap = try #require(window.overlap), january = Self.month(1, 4, home)
            #expect(!overlap.beginsAccount && overlap.account == it.table)
            for language in Self.languages {
                let words = OverlapWords(overlap, language: language)
                #expect(Self.numbers(words.found) == [it.there, it.rows.count] && Self.numbers(words.yes) == [it.there], "\(words.found) \(words.yes)")
            }
            #expect(await window.says(answer))
            await desk.imports.pendingImportsFinished()
            let result = try #require(desk.result(of: "file")), isLeft = answer == .leaveOut
            #expect(result.added == (isLeft ? it.rows.count - it.there : it.rows.count) && result.already == 0)
            let theirs = try await desk.payments().filter { $0.account == it.table }.map(\.id)
            #expect(result.leftOut.map(\.account) == (isLeft ? [it.table] : []) && result.leftOut.map(\.name) == (isLeft ? [overlap.name] : []))
            #expect(result.leftOut.flatMap(\.payments).sorted() == (isLeft ? theirs.sorted() : []), "each of them once")
            #expect(try await desk.lines(in: Self.number).count == january.count + result.added)
            #expect(try await desk.lines() == (january + it.rows + (isLeft ? [] : it.march)).lines())

            // The result, the import's page, and the page after a restore.
            let new = try await OutsideDesk.open(nil)
            try await new.phone.restore(try await desk.phone.export().encoded())
            for language in Self.languages {
                let said = ImportWording.leftOut(result.leftOut, language: language)
                #expect(said.count == (isLeft ? 1 : 0))
                if isLeft { #expect(Self.numbers(said[0]) == [it.there] && said[0].contains(overlap.name), "\(said)") }
                if isLeft, language == .english { #expect(said == ["\(it.there) left out: they are in “\(overlap.name)”."]) }
                for each in [desk, new] {
                    let page = try await Self.page("file", in: each, language)
                    #expect(said.allSatisfy { page.contains($0) } && page.contains("“\(overlap.name)”") == (isLeft && language == .english), "\(page)")
                }
            }
        }
    }

    private static func entry(_ name: String, in desk: OutsideDesk) async throws -> ImportListEntry {
        try #require(try await desk.phone.ledger.importList().last { $0.record.fileName == name })
    }
    private static func page(_ name: String, in desk: OutsideDesk, _ language: AppLanguage) async throws -> String {
        ImportPresentation.facts(try await entry(name, in: desk), language: language).map(\.value).joined(separator: "\n")
    }

    // MARK: deleting

    /// What the page says before an import is deleted.
    private static func deletion(_ name: String, in desk: OutsideDesk, _ language: AppLanguage) async throws -> [String] {
        let entry = try await entry(name, in: desk)
        return ImportPresentation.deletion(try await desk.phone.deletionPlan(entry.id), earlier: entry.record.earlier, language: language).items
    }

    /// Two files of the statement's account left out payments that a table has. Before that is deleted it names them and says how many;
    /// importing them again brings the payments back.
    @Test(arguments: ["EUR", "GBP"]) func deletingWhatOthersLeftOut(home: String) async throws {
        let march = Self.month(3, 9, home), april = Self.month(4, 5, home), january = Self.month(1, 4, home), desk = try await OutsideDesk.open(home, layouts: [F.layout()])
        try await desk.take(F.camt(january, name: "january"))
        let table = try #require(try await desk.take(F.bank(march + april, name: "table"), to: .new("Table")).accountID)
        try await desk.take(F.table(Self.month(6, 3, home), name: "other"), to: .new("Other"))
        for name in try await desk.fileNames() { #expect(try await Self.deletion(name, in: desk, .english).allSatisfy { !$0.contains("left out") }, "\(name)") }
        let files = [F.camt(march, name: "march"), F.camt(april + Self.month(5, 1, home), name: "april")]
        for file in files { #expect(try await desk.givesTruly(file, [table, Self.number]).asked.count == 1) }

        let said = try await Self.deletion("table", in: desk, .english).filter { $0.contains("left out") }
        #expect(said == ["14 payments were left out of “april” and “march” because they are here. Import those files again afterwards."])
        let german = try await Self.deletion("table", in: desk, .german).filter { Self.numbers($0).contains(14) }
        #expect(german == ["14 Buchungen wurden aus „april“ und „march“ weggelassen, weil sie hier stehen. Importiere diese Dateien danach noch einmal."])
        for name in ["january", "march", "april", "other"] {
            #expect(try await Self.deletion(name, in: desk, .english).allSatisfy { !$0.contains("left out") }, "\(name)")
        }

        try await desk.deleteImport(of: "table")
        #expect(try await Self.page("march", in: desk, .english).contains("9 left out"), "it still says so")
        for file in files {
            let again = try await desk.givesTruly(ImportFile(name: file.name + " again", data: file.data), [Self.number])
            #expect(again.asked == [] && again.result.added == (file.name == "march" ? 9 : 5))
        }
        #expect(try await desk.countedLines(in: Self.number) == (january + march + april + Self.month(5, 1, home)).lines())
    }

    /// The other account has the payments from two imports. While both are there, deleting one of them takes nothing away, and nothing is said
    /// about importing again; it is said before the last of them goes.
    @Test func twoImportsHaveThem() async throws {
        let march = Self.month(3, 9, "EUR"), july = Self.month(7, 3, "EUR"), desk = try await OutsideDesk.open("EUR")
        try await desk.take(F.camt(Self.month(1, 4, "EUR"), name: "january"))
        let table = try #require(try await desk.take(F.bank(march, name: "table")).accountID)
        try await desk.take(F.bank(march, name: "once more"))
        try await desk.take(F.bank(july, name: "july"))
        #expect(try await desk.givesTruly(F.camt(march, name: "march"), [table, Self.number]).result.leftOut.map(\.count) == [9])
        for name in ["table", "once more"] {
            #expect(try await Self.deletion(name, in: desk, .english).allSatisfy { !$0.contains("left out") }, "\(name)")
        }
        try await desk.deleteImport(of: "once more")
        #expect(try await Self.deletion("table", in: desk, .english).contains { $0.contains("9 payments were left out of “march”") })
        #expect(try await desk.countedLines() == (Self.month(1, 4, "EUR") + march + july).lines())
    }

    /// The other import has only some of them, so the rest goes with this one: that is said.
    @Test func anotherImportHasSomeOfThem() async throws {
        let march = Self.month(3, 9, "EUR"), desk = try await OutsideDesk.open("EUR")
        try await desk.take(F.camt(Self.month(1, 4, "EUR"), name: "january"))
        let table = try #require(try await desk.take(F.bank(march, name: "table")).accountID)
        try await desk.take(F.bank(Array(march.suffix(5)), name: "some"))
        #expect(try await desk.givesTruly(F.camt(march, name: "march"), [table, Self.number]).result.leftOut.map(\.count) == [9])
        #expect(try await Self.deletion("some", in: desk, .english).allSatisfy { !$0.contains("left out") }, "nothing goes with it")
        #expect(try await Self.deletion("table", in: desk, .english).contains { $0.contains("4 payments were left out of “march”") },
                "four go with it")
        try await desk.deleteImport(of: "table")
        #expect(try await desk.givesTruly(F.camt(march, name: "again"), [table, Self.number]).asked == [.samePayments(table, found: 5)])
        #expect(try await desk.countedLines() == (Self.month(1, 4, "EUR") + march).lines())
    }

    /// The import that left them out is gone: nobody has to be told.
    @Test func theFileThatLeftThemOutIsGone() async throws {
        let march = Self.month(3, 9, "EUR"), april = Self.month(4, 5, "EUR"), desk = try await OutsideDesk.open("EUR")
        try await desk.take(F.camt(Self.month(1, 4, "EUR"), name: "january"))
        let table = try #require(try await desk.take(F.bank(march + april, name: "table")).accountID)
        for (name, rows) in [("march", march), ("april", april)] { try await desk.givesTruly(F.camt(rows, name: name), [table, Self.number]) }
        try await desk.deleteImport(of: "march")
        #expect(try await Self.deletion("table", in: desk, .english).contains { $0.contains("5 payments were left out of “april”") })
        try await desk.deleteImport(of: "april")
        #expect(try await Self.deletion("table", in: desk, .english).allSatisfy { !$0.contains("left out") })
    }
}
