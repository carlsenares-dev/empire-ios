import Foundation
import Testing
@testable import Aresium

// One bank account whose files come in several formats: the bank's statement and tables of the same payments, which write the shops, the
// texts, the other side's number and the references their own way, leave some out and cut some off. What the tests about them share:
// the formats, a made-up life of payments, and a person who gives the files. What must happen is counted from the payments.

nonisolated enum SeveralFormats {
    // MARK: the formats

    /// A payment as one file writes it.
    nonisolated struct Row: Hashable, Sendable {
        let day: String, cents: Int
        /// Empty: the file has no name.
        let shop: String, text: String
        /// The other side's account number, and the bank's own id for the payment.
        var side: String?, reference: String?
        /// Nil: the file's.
        var code: String?

        init(_ day: String, _ cents: Int, _ shop: String, _ text: String = "Purchase", side: String? = nil, reference: String? = nil, code: String? = nil) {
            (self.day, self.cents, self.shop, self.text, self.side, self.reference, self.code) = (day, cents, shop, text, side, reference, code)
        }
        func line(_ code: String) -> String { OutsideBooking.line(day, Decimal(cents) / 100, self.code ?? code) }
    }

    nonisolated enum Format: String, CaseIterable, Sendable {
        /// The bank's statement, with the account's number.
        case statement, mt940
        /// A table the app knows, newest first, and one it learnt; without the account's number and with it.
        case table, other, numberedTable, numberedOther

        var hasNumber: Bool { self != .table && self != .other }
        /// Files of one kind go to one account.
        var kind: String { hasNumber ? "number" : rawValue }
    }

    /// The table the app learnt.
    static func layout(hasNumber: Bool) -> CsvLayout {
        let header = (hasNumber ? ["Account"] : []) + ["Date", "Name", "Text", "Amount", "Currency", "Other account", "Reference"], first = hasNumber ? 1 : 0
        return CsvLayout(separator: ";", header: header, dateFormat: "YYYY-MM-DD", numberFormat: "en",
                         columns: .init(date: first, amount: first + 3, counterparty: [first + 1], text: [first + 2], iban: first + 5,
                                        accountIban: hasNumber ? 0 : nil, currency: first + 4, reference: first + 6))
    }
    static let layouts = [layout(hasNumber: false), layout(hasNumber: true)]

    static func file(_ format: Format, _ rows: [Row], _ code: String, number: String = OutsideFiles.iban, name: String) -> ImportFile {
        let bookings = rows.map { OutsideBooking($0.day, $0.cents, $0.shop, $0.text, $0.code ?? code) }
        switch format {
        case .statement: return statement(rows, code, number: number, name: name)
        case .mt940: return OutsideFiles.mt940(bookings, code: code, number: number, name: name)
        case .table: return OutsideFiles.bank(bookings.reversed(), name: name)
        case .numberedTable: return OutsideFiles.bank(bookings.reversed(), number: number, name: name)
        case .other, .numberedOther:
            let cells = rows.map { row in
                (format == .other ? [] : [number]) + [row.day, row.shop, row.text, OutsideBooking(row.day, row.cents).amount, row.code ?? code, row.side ?? "", row.reference ?? ""]
            }
            return ImportFile(name: name, data: OutsideFiles.data([layout(hasNumber: format != .other).header] + cells))
        }
    }

    private static func statement(_ rows: [Row], _ code: String, number: String, name: String) -> ImportFile {
        let entries = rows.map { row in
            let party = row.cents < 0 ? "Cdtr" : "Dbtr", amount = OutsideBooking(row.day, row.cents).unsigned
            let who = (row.shop.isEmpty ? "" : "<\(party)><Nm>\(row.shop)</Nm></\(party)>")
                + (row.side.map { "<\(party)Acct><Id><IBAN>\($0)</IBAN></Id></\(party)Acct>" } ?? "")
            return """
            <Ntry><Amt Ccy="\(row.code ?? code)">\(amount)</Amt><CdtDbtInd>\(row.cents < 0 ? "DBIT" : "CRDT")</CdtDbtInd><Sts><Cd>BOOK</Cd></Sts>
            <BookgDt><Dt>\(row.day)</Dt></BookgDt><ValDt><Dt>\(row.day)</Dt></ValDt>\(row.reference.map { "<AcctSvcrRef>\($0)</AcctSvcrRef>" } ?? "")
            <NtryDtls><TxDtls>\(who.isEmpty ? "" : "<RltdPties>\(who)</RltdPties>")<RmtInf><Ustrd>\(row.text)</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>
            """
        }.joined()
        return ImportFile(name: name, data: Data("""
            <?xml version="1.0"?><Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.08"><BkToCstmrStmt><Stmt>
            <Id>1</Id><Acct><Id><IBAN>\(number)</IBAN></Id></Acct>\(entries)</Stmt></BkToCstmrStmt></Document>
            """.utf8))
    }

    /// A made-up account number that adds up.
    static func number(_ index: Int) -> String { String(format: "DE%02d%018d", 98 - (index * 1_000_000 + 131_400) % 97, index) }

    // MARK: a life

    /// One real payment. Every format writes it the same way each time.
    nonisolated struct Entry: Sendable {
        let place: Int, day: String, cents: Int, shop: String, text: String
        /// What the formats do to it, 0 to 7.
        let style: Int
        var side: String?
        /// It is in no file made before the 2nd of the next month.
        var isLate = false

        var month: Int { Int(day.dropFirst(5).prefix(2)) ?? 0 }
        func line(_ code: String) -> String { OutsideBooking.line(day, Decimal(cents) / 100, code) }

        func row(in format: Format) -> Row {
            var (shop, text) = (shop, text), reference: String?, side = side
            switch format {
            case .statement, .mt940:
                switch style {
                case 1: (shop, text) = ("QZ*\(shop.uppercased()) 4711", "Card payment")
                case 2: (shop, text) = ("", "KARTENZAHLUNG")
                case 3: (shop, text) = (String(shop.prefix(8)), String(text.prefix(6)))
                case 4: text = "REF \(4_000 + place) \(text)"
                case 5: (shop, text) = ("", "\(shop) \(text)")
                case 7: (shop, text) = ("", "BUCHUNG")
                default: break
                }
                if style % 2 == 0 { reference = "ST-\(place)" }
            case .table, .numberedTable:
                if style > 5 { (shop, text) = ("", style == 6 ? text : "Umsatz") }
            case .other, .numberedOther:
                switch style {
                case 1: shop = "QZ \(shop)"
                case 2: (shop, text) = (shop.uppercased(), "Order")
                case 3: text = "Order \(place)"
                case 4: (shop, side) = ("", SeveralFormats.number(90 + place))
                case 5: shop = String(shop.prefix(5))
                case 7: (shop, text) = ("Quarz Payments", "Order")
                default: break
                }
                if style % 3 == 0 { reference = "OT-\(place)" }
            }
            return Row(day, cents, shop, text, side: side, reference: reference)
        }
    }

    static func day(_ month: Int, _ day: Int) -> String { String(format: "2026-%02d-%02d", month, day) }

    /// An account's payments of these months: rent, power and a salary, two equal fees on one day, two equal purchases on another, the same
    /// amount in two shops, one paid back, and two that the bank shows only after the month, one of them equal to one that is there.
    static func life(_ months: ClosedRange<Int> = 1...12, seed: Int = 0) -> [Entry] {
        var numbers = TwoAccounts.Numbers(state: UInt64(20_260_000 + seed)), entries: [Entry] = []
        let shops = ["Quarz Grocer", "Quarz Cafe", "Tavrix Books", "Lumen Garden", "Tavrix Bakery", "Lumen Fuel", "Quarz Noodles", "Tavrix Trains"]
        for month in months {
            func add(_ day: Int, _ cents: Int, _ shop: String, _ text: String, _ style: Int, side: Int? = nil, isLate: Bool = false) {
                entries.append(Entry(place: entries.count, day: Self.day(month, day), cents: cents, shop: shop, text: text, style: style,
                                     side: side.map(number), isLate: isLate))
            }
            add(1, -65_000, "Quarzway Homes", "Rent", month % 8, side: 3)
            add(5, -6_200, "Quarz Energy", "Power", 1, side: 5)
            add(28, 245_000, "Lumen Works", "Salary", (month + 3) % 8, side: 4)
            add(25, -500, "Quarz Bank", "Account fee", 2)
            add(25, -500, "Quarz Bank", "Card fee", month % 2 == 0 ? 2 : 7)
            add(27, -(2_000 + month * 10), "Tavrix Trains", "Late \(month)", numbers.next(8), isLate: true)
            for place in 0..<8 {
                let day = place == 3 ? 24 + numbers.next(4) : 1 + numbers.next(28), cents = -(150 + numbers.next(7_500))
                let shop = numbers.next(shops.count), style = numbers.next(8), text = "Card \(month * 100 + place)"
                add(day, cents, shops[shop], text, style)
                switch place {
                case 0: add(day, cents, shops[shop], text, style)
                case 1: add(min(28, day + 3 * (month % 2)), -cents, shops[shop], "Refund \(month * 100 + place)", numbers.next(8))
                case 2: add(day, cents, shops[(shop + 1) % shops.count], "Card \(month * 100 + 50)", numbers.next(8))
                case 3 where month % 2 == 0: add(day, cents, shops[shop], text, style, isLate: true)
                default: break
                }
            }
        }
        // As a bank lists them.
        return entries.sorted { ($0.day, $0.place) < ($1.day, $1.place) }
    }

    /// One file: what the account has from one day to another in this format, made on the 1st after the month `made`.
    nonisolated struct Piece: Hashable, Sendable, CustomStringConvertible {
        let format: Format
        var from: String, to: String, made: Int

        func entries(of life: [Entry]) -> [Entry] {
            life.filter { (from...to).contains($0.day) && ($0.month < made || $0.month == made && !$0.isLate) }
        }
        /// With the days of the other one too.
        func covering(_ other: Piece) -> Piece {
            Piece(format: format, from: min(from, other.from), to: max(to, other.to), made: max(made, other.made))
        }
        var description: String { "\(format) \(from.dropFirst(5))…\(to.dropFirst(5)) made \(made)" }
    }

    nonisolated enum Way: String, CaseIterable, Sendable {
        /// Each month in the next format, from a week before.
        case turns
        /// Each month in every format.
        case both
        /// Each quarter from two weeks before, in the next format, and then all of them once more in another one.
        case quarters
        /// Twelve files of one to four months in any order. The first in each format has the days of the very first one too.
        case mixed
    }

    /// The year in this way, and at the end all of it in every format.
    static func pieces(_ way: Way, _ formats: [Format], seed: Int) -> [Piece] {
        var numbers = TwoAccounts.Numbers(state: UInt64(7_919 * (seed + 1)))
        _ = numbers.next(2)
        let formats = numbers.shuffle(formats), count = formats.count
        var pieces: [Piece] = switch way {
        case .turns:
            (1...12).map { Piece(format: formats[($0 - 1) % count], from: $0 == 1 ? day(1, 1) : day($0 - 1, 22), to: day($0, 31), made: $0) }
        case .both:
            (1...12).flatMap { month in formats.map { Piece(format: $0, from: day(month, 1), to: day(month, 31), made: month) } }
        case .quarters:
            formats.indices.flatMap { turn in
                (0..<4).map { Piece(format: formats[(turn + $0) % count], from: $0 == 0 ? day(1, 1) : day($0 * 3, 15), to: day($0 * 3 + 3, 31), made: $0 * 3 + 3) }
            }
        case .mixed:
            (0..<12).map { _ in
                let first = 1 + numbers.next(11), last = min(12, first + 1 + numbers.next(3))
                return Piece(format: formats[numbers.next(count)], from: day(first, numbers.next(2) == 0 ? 1 : 15), to: day(last, numbers.next(2) == 0 ? 14 : 31),
                             made: last + numbers.next(13 - last))
            }
        }
        if way == .mixed { pieces = joined(pieces) }
        return pieces + numbers.shuffle(formats).map { Piece(format: $0, from: day(1, 1), to: day(12, 31), made: 13) }
    }

    /// The first file in each format has the days of the very first file too, so there is something to ask about.
    static func joined(_ pieces: [Piece]) -> [Piece] {
        var seen: Set<Format> = []
        return pieces.enumerated().map { seen.insert($1.format).inserted && $0 > 0 ? $1.covering(pieces[0]) : $1 }
    }

    // MARK: a person who gives the files

    nonisolated struct Course: Sendable {
        var files = 0, questions = 0
        /// The files whose numbers a window could show before they were saved.
        var looks = 0
        /// A new kind of file shares too few payments with the account for a question, so it began one of its own.
        var isStoredAsTwo = false
        /// The first thing that isn't right.
        var wrong: String?
    }

    /// Gives the files in this order, as somebody who knows that all of them are one account's. After each of them every payment that was in a file
    /// counts once, and the numbers before and after the save are the ones counted from the payments. `byHand`: in pounds and dollars the
    /// account of a new kind of table is picked, not asked about. `movesAfter`: after so many files the person goes on with a
    /// restored backup.
    @MainActor static func live(_ pieces: [Piece], _ life: [Entry], _ home: String, byHand: Bool = false, movesAfter: Int? = nil) async throws -> Course {
        var desk = try await OutsideDesk.open(home, layouts: layouts), course = Course(), mine: Set<String> = [], kinds: Set<String> = []
        var stored: [String] = []
        for (index, piece) in pieces.enumerated() {
            if index == movesAfter {
                let next = try await OutsideDesk.open(nil)
                try await next.phone.restore(try await desk.phone.export().encoded())
                desk = next
            }
            let entries = piece.entries(of: life), lines = entries.map { $0.line(home) }, name = "\(index + 1). \(piece)"
            let new = missing(lines, in: stored), file = file(piece.format, entries.map { $0.row(in: piece.format) }, home, name: name)
            let isNew = kinds.insert(piece.format.kind).inserted, overlap = OutsideOverlap(lines, other: stored)
            let isPicked = byHand && isNew && !piece.format.hasNumber && home != "EUR" && index > 0
            let isAsked = isNew && index > 0 && !isPicked
            if isAsked, !overlap.asks { course.isStoredAsTwo = true; return course }

            let taken: OutsideDesk.Taken
            do { taken = try await desk.takes(file, to: mine, new: new.count, known: lines.count - new.count, byHand: isPicked) }
            catch let stuck as OutsideDesk.Stuck { course.wrong = "\(name): \(stuck.description)"; return course }
            course.files += 1
            course.looks += taken.looks
            course.questions += taken.asked.count { $0 != .yes }
            mine.insert(taken.result.accountID ?? "no account")
            stored += new
            var problems = taken.problems
            let asked: [OutsideQuestion] = isPicked ? [.account] : isAsked ? [.sameAccount(mine.min() ?? "", found: overlap.there)]
                : home == "EUR" || piece.format.hasNumber ? [] : [.yes]
            if taken.asked != asked { problems.append("asked \(taken.asked) instead of \(asked)") }
            if mine.count != 1 { problems.append("in \(mine.sorted())") }
            let counted = try await desk.countedLines()
            if counted != stored.sorted() {
                let twice = missing(counted, in: stored), lost = missing(stored, in: counted)
                problems.append("\(twice.count) count too often, such as \(twice.first ?? "none"), and \(lost.count) are lost, such as \(lost.first ?? "none")")
            }
            if !problems.isEmpty { course.wrong = "\(name): \(problems.joined(separator: "; "))"; return course }
        }
        // What the first screen adds up.
        let total = try await desk.phone.dashboard(language: .english).total, all = pieces.reduce(into: Set<Int>()) { $0.formUnion($1.entries(of: life).map(\.place)) }
        let sum = life.filter { all.contains($0.place) }.reduce(0) { $0 + $1.cents }, shown = Int(((total.income - total.expense) * 100).rounded())
        if shown != sum { course.wrong = "the total is \(shown) instead of \(sum)" }
        return course
    }

    /// The lines that aren't in the others, each compared once.
    static func missing(_ lines: [String], in others: [String]) -> [String] {
        var left = others.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        return lines.filter { line in
            guard let count = left[line], count > 0 else { return true }
            left[line] = count - 1
            return false
        }
    }
}

extension OutsideDesk {
    /// What was asked for a file, what became of it, and what isn't as it must be.
    nonisolated struct Taken: Sendable {
        var asked: [OutsideQuestion] = [], problems: [String] = []
        let result: PhoneImportResult
        /// 1: a window could show its numbers before the save.
        var looks = 0
    }

    /// What a window shows for a file before anything is answered, or with this account picked. Nothing is stored.
    func looks(at file: ImportFile, goesTo account: AccountPick? = nil) async throws -> FileQuestion {
        let attempt = ImportAttempt(file: file, choice: ImportChoice(goesTo: account))
        guard case let .question(question) = try await phone.answer(for: attempt, with: attempt.choice) else {
            throw Stuck(description: "\(file.name) can’t be read")
        }
        return question
    }

    /// Gives a file of the account `mine` and answers for it truly. Before the save and after it, `new` payments are new, `known` are there, each
    /// row as a payment of its own with the same day and amount, and nothing is left to check. `byHand`: the account is picked where a
    /// window asks something.
    func takes(_ file: ImportFile, to mine: Set<String>, new: Int, known: Int, marked: Int = 0, byHand: Bool = false) async throws -> Taken {
        var problems: [String] = [], looks = 0
        var shown = try await self.looks(at: file)
        if shown.stop != nil { problems.append("it is stopped") }
        if let overlap = shown.overlap, overlap.beginsAccount, mine.contains(overlap.account), overlap.adds != new {
            problems.append("the question says \(overlap.adds) are added, not \(new)")
        }
        if let id = mine.min(), shown.content.map({ !mine.contains($0.account) }) ?? true { shown = try await self.looks(at: file, goesTo: .stored(id)) }
        if let content = shown.content, mine.isEmpty || mine.contains(content.account) {
            looks = 1
            if content.newCount != new || content.alreadyCount != known {
                problems.append("the window says \(content.newCount) new and \(content.alreadyCount) known, not \(new) and \(known)")
            }
            let ids = content.outcomes.map { if case let .known(id) = $0 { id } else { "" } }, found = ids.filter { !$0.isEmpty }
            if Set(found).count != found.count { problems.append("two rows are one payment") }
            let payments = Dictionary(uniqueKeysWithValues: try await payments().map { ($0.id, $0) })
            for (row, id) in zip(content.payments, ids) where !id.isEmpty {
                guard let payment = payments[id] else { problems.append("a payment that isn’t there"); continue }
                if payment.bookingDate.prefix(10) != row.day || Decimal(string: payment.amount) != Decimal(string: row.amount) || payment.currency != row.currency {
                    problems.append("\(row.day) \(row.amount) is found as \(payment.bookingDate) \(payment.amount)")
                }
            }
        }

        let asked: [OutsideQuestion], result: PhoneImportResult
        if byHand, let id = mine.min() {
            guard let window = try await opens(file) else { throw Stuck(description: "no window to pick an account in") }
            await puts(into: .stored(id), in: window)
            guard window.stop == nil, window.canConfirm, await window.yes() else { throw Stuck(description: "it can’t be put there: \(window.problem ?? "no reason")") }
            await imports.pendingImportsFinished()
            guard imports.question == nil, let saved = self.result(of: file.name), !saved.failed else { throw Stuck(description: "it still asks") }
            (asked, result) = ([.account], saved)
        } else {
            (asked, result) = try await givesTruly(file, mine)
        }
        if result.added != new || result.already != known { problems.append("\(result.added) are new and \(result.already) known, not \(new) and \(known)") }
        if result.marked != marked { problems.append("\(result.marked) to check, not \(marked)") }
        if result.changedAmount != 0 || !result.leftOut.isEmpty { problems.append("\(result.changedAmount) with another amount, \(result.leftOut.count) left out") }
        return Taken(asked: asked, problems: problems, result: result, looks: looks)
    }

    /// The same, where all of it has to be right.
    @discardableResult
    func brings(_ file: ImportFile, to mine: Set<String>, new: Int, known: Int = 0, marked: Int = 0, byHand: Bool = false,
                at place: SourceLocation = #_sourceLocation) async throws -> Taken {
        let taken = try await takes(file, to: mine, new: new, known: known, marked: marked, byHand: byHand)
        #expect(taken.problems.isEmpty, "\(file.name): \(taken.problems.joined(separator: "; "))", sourceLocation: place)
        return taken
    }

    /// Another phone with this one's backup.
    func restoredElsewhere() async throws -> OutsideDesk {
        let new = try await OutsideDesk.open(nil)
        try await new.phone.restore(try await phone.export().encoded())
        return new
    }
}

/// The formats above hold what the tests say, and write most payments differently.
@MainActor
@Suite(.ownHomeCurrency)
struct ImportFormatsDeskOutsideTests {
    private typealias S = SeveralFormats

    @Test(arguments: S.Format.allCases) func everyFormatHoldsThePayments(_ format: SeveralFormats.Format) async throws {
        let engine = try PhoneTest.engine(), life = S.life(1...4), rows = life.map { $0.row(in: format) }
        let file = S.file(format, rows, "EUR", name: "\(format)")
        let read = try await engine.readBankFile(file.data, layouts: S.layouts, options: ReadBasis().options())
        #expect(read.needsLayout == nil)
        #expect(read.transactions.map { OutsideBooking.line($0.day, Decimal(string: $0.amount) ?? 0, $0.currency) }.sorted() == life.map { $0.line("EUR") }.sorted())
        // The names, and none where the file has none.
        #expect(read.transactions.map { $0.counterparty ?? "" }.sorted() == rows.map(\.shop).sorted())
        #expect(rows.contains { $0.shop.isEmpty })
    }

    @Test func mostPaymentsAreWrittenDifferently() {
        let life = S.life()
        #expect((200...240).contains(life.count) && life.count { $0.isLate } == 18)
        for (one, other) in [(S.Format.statement, S.Format.table), (.table, .other), (.statement, .other)] {
            #expect(life.count { ($0.row(in: one).shop, $0.row(in: one).text) != ($0.row(in: other).shop, $0.row(in: other).text) } > life.count / 2)
        }
        // Two, three or more equal ones on a day.
        let groups = Dictionary(grouping: life) { $0.line("EUR") }
        #expect(groups.values.count { $0.count > 1 } >= 40 && groups.values.contains { $0.count > 1 && $0.contains { $0.isLate } })
        #expect(S.number(2) == OutsideFiles.iban)
    }

    /// In every way the last files have the whole year, and nobody is asked about too little.
    @Test(arguments: S.Way.allCases) func theFilesAreAYear(_ way: SeveralFormats.Way) {
        let life = S.life(), pieces = S.pieces(way, [.statement, .table, .other], seed: 1)
        #expect(pieces.suffix(3).allSatisfy { $0.entries(of: life).count == life.count } && Set(pieces.suffix(3).map(\.format)).count == 3)
        #expect(pieces.allSatisfy { $0.from <= $0.to && $0.entries(of: life).count >= 10 })
        #expect(S.missing(["a", "a", "b"], in: ["a", "c"]) == ["a", "b"])
    }
}
