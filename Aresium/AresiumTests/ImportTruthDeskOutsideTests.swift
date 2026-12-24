import Foundation
import Testing
@testable import Aresium

// What the tests about accounts share: somebody who knows which bank account every file and every stored account is and answers
// each window by that, and what another account has of a file, counted from the made-up bookings.

/// One thing a window wanted to know.
nonisolated enum OutsideQuestion: Equatable, Sendable {
    /// Whether the file is from this stored account, which has so many of its payments.
    case sameAccount(String, found: Int)
    /// Whether these are the payments the other account has.
    case samePayments(String, found: Int)
    /// The account had to be picked or changed.
    case account
    /// The file doesn't fit its account.
    case stop
    /// Nothing but a Yes.
    case yes

    /// The account whose payments it was about.
    var other: String? {
        switch self {
        case let .sameAccount(id, _), let .samePayments(id, _): id
        case .account, .stop, .yes: nil
        }
    }
}

/// How many of a file's rows another account has that the file's own doesn't, and how many it doesn't have on days on which it has
/// something. Rows are lines (`OutsideBooking.line`), each compared once.
nonisolated struct OutsideOverlap: Equatable, Sendable {
    let there: Int, missing: Int
    var asks: Bool { there >= 3 && there > missing }

    init(_ file: [String], own: [String] = [], other: [String]) {
        func counts(_ lines: [String]) -> [String: Int] { lines.reduce(into: [:]) { $0[$1, default: 0] += 1 } }
        let rows = counts(file), own = counts(own), other = counts(other), days = Set(other.keys.map { $0.prefix(10) })
        there = rows.reduce(0) { $0 + min(max(0, $1.value - own[$1.key, default: 0]), other[$1.key, default: 0]) }
        missing = rows.filter { days.contains($0.key.prefix(10)) }.reduce(0) { $0 + max(0, $1.value - other[$1.key, default: 0]) }
    }
}

extension OutsideDesk {
    /// Why somebody who knows better can't go on.
    nonisolated struct Stuck: Error, CustomStringConvertible { let description: String }

    /// Answers the windows of the files that were given. `mine`: the stored accounts that are the file's bank account; `name`: what
    /// a new one is called.
    @discardableResult
    func answersTruly(_ mine: Set<String>, name: String = "Mine") async throws -> [OutsideQuestion] {
        var asked: [OutsideQuestion] = []
        while imports.question != nil {
            guard asked.count < 9 else { throw Stuck(description: "it asks without end: \(asked)") }
            let window = try await window(), question = window.question
            let right = mine.min().map(AccountPick.stored) ?? .new(name)
            if let overlap = question?.overlap {
                if !overlap.beginsAccount, case let .stored(id)? = question?.account?.chosen, !mine.contains(id) {
                    asked.append(.account)
                    window.changeAccount(to: right)
                    continue
                }
                let isMine = mine.contains(overlap.account)
                asked.append(overlap.beginsAccount ? .sameAccount(overlap.account, found: overlap.rows.count)
                    : .samePayments(overlap.account, found: overlap.rows.count))
                _ = await window.says(isMine ? (overlap.beginsAccount ? .sameAccount : .leaveOut) : .other)
                // Saved, or read again because the store has changed.
                await imports.pendingImportsFinished()
                continue
            }
            let isRight = switch question?.account?.chosen {
            case let .stored(id)?: mine.contains(id)
            case .new?: mine.isEmpty
            // No line about the account, or one that is open.
            case nil: question?.account == nil && question?.content.map { $0.newAccount != nil || mine.contains($0.account) } != false
            }
            if !isRight {
                asked.append(.account)
                window.changeAccount(to: right)
                await window.settled()
                continue
            }
            if window.stop != nil {
                asked.append(.stop)
                _ = await window.importAnyway()
                await imports.pendingImportsFinished()
                continue
            }
            guard window.canConfirm else { throw Stuck(description: "it can’t be confirmed: \(window.problem ?? "no reason")") }
            if asked.isEmpty { asked.append(.yes) }
            guard await window.yes() else { throw Stuck(description: "the Yes isn’t taken: \(window.problem ?? "no reason")") }
            await imports.pendingImportsFinished()
        }
        return asked
    }

    /// Gives one file and answers for it.
    @discardableResult
    func givesTruly(_ file: ImportFile, _ mine: Set<String>, name: String = "Mine") async throws -> (asked: [OutsideQuestion], result: PhoneImportResult) {
        await give(file)
        let asked = try await answersTruly(mine, name: name)
        guard let result = result(of: file.name), !result.failed else {
            throw Stuck(description: "\(file.name) isn’t stored: \(result(of: file.name)?.displayMessage ?? "no result")")
        }
        return (asked, result)
    }

    /// The person picks the account in a window, whether or not it has a line about it. `rows`: the currency of open payments.
    func puts(into account: AccountPick, rows: String? = nil, in window: FileCheckModel) async {
        await pick(rows: rows, in: window)
        window.changeAccount(to: account)
        await window.settled()
    }

    /// Answers "the same payment?" for each new payment that looks like a stored one. `real`: how often that payment is in its
    /// account. Returns how many there were.
    func checksTruly(_ real: (LedgerPayment) -> Int) async throws -> Int {
        var count = 0
        while let mark = try await phone.ledger.importMarks().first {
            guard count < 300 else { throw Stuck(description: "payments to check without end") }
            let payment = mark.payment, line = try line(payment)
            let there = try await payments().filter { $0.account == payment.account }.count { try self.line($0) == line }
            let same = there > real(payment) ? try mark.candidates.first { try self.line($0.payment) == line && $0.conflicts.isEmpty } : nil
            if let same {
                try await phone.answerImportMark(payment.id, keeping: same.id, plan: try await phone.mergePlan(payment.id, keeping: same.id))
            } else {
                try await phone.answerImportMark(payment.id, keeping: nil)
            }
            count += 1
        }
        return count
    }

    func line(_ payment: LedgerPayment) throws -> String {
        OutsideBooking.line(String(payment.bookingDate.prefix(10)), try #require(Decimal(string: payment.amount)), payment.currency)
    }

    /// The payments that count now, those of an import that is left out not, as lines for each account.
    func counted() async throws -> [String: [String]] {
        try await phone.ledger.countedPayments().rows.reduce(into: [:]) { $0[$1.account, default: []].append(try line($1)) }
    }
    func countedLines(in account: String? = nil) async throws -> [String] {
        try await counted().filter { account == nil || $0.key == account }.flatMap(\.value).sorted()
    }

    /// What an account has of a file that holds exactly its payments, one for each day, in their order.
    func rowsHad(byAll account: String) async throws -> [Int: String] {
        let ids = try await payments().filter { $0.account == account }.sorted { $0.bookingDate < $1.bookingDate }.map(\.id)
        return Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($0.offset, $0.element) })
    }

    func record(_ name: String) async throws -> LedgerImport {
        try #require(try await phone.ledger.importRecords().last { $0.fileName == name }, "no import \(name)")
    }
}

/// The counting above, by hand.
@Suite struct ImportTruthDeskOutsideTests {
    @Test func whatAnotherAccountHasIsCounted() {
        let file = ["2026-03-01 -1 EUR", "2026-03-01 -1 EUR", "2026-03-02 -2 EUR", "2026-03-03 -3 EUR", "2026-03-04 -4 EUR"]
        // One of the two equal rows; the 2nd is there, the 3rd has something else, and nothing is known of the 4th.
        let other = ["2026-03-01 -1 EUR", "2026-03-02 -2 EUR", "2026-03-03 -9 EUR", "2026-03-20 -5 EUR"]
        let all = OutsideOverlap(file, other: other)
        #expect(all.there == 2 && all.missing == 2 && !all.asks)
        // What its own account has isn't there any more, and is missing all the same.
        let own = OutsideOverlap(file, own: ["2026-03-02 -2 EUR"], other: other)
        #expect(own.there == 1 && own.missing == 2)
        #expect(OutsideOverlap(file, other: file).asks && OutsideOverlap(file, own: file, other: file).there == 0)
    }
}
