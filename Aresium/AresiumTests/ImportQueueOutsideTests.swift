import Foundation
import Testing
@testable import Aresium

/// Several files at once, of which some ask: whatever the person does with the window, and wherever the import breaks off, each
/// file ends stored, skipped or in Retry, in one of them and once. Every file is made up.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportQueueOutsideTests {
    private typealias T = HomeTest
    private typealias F = OutsideFiles
    private typealias B = OutsideBooking

    /// The time iOS gives the app in the background; `expire` ends it.
    @MainActor private final class Background: ImportBackgroundActivity {
        private var expiration: (@MainActor () -> Void)?
        func begin(expiration: @escaping @MainActor () -> Void) { self.expiration = expiration }
        func end() { expiration = nil }
        func expire() { expiration?() }
    }

    /// A file of one booking whose currency is asked about (`asks`), or stated.
    private struct Entry {
        let file: ImportFile
        let booking: B?

        static func asks(_ day: Int) -> Entry { make(day, code: nil) }
        static func states(_ day: Int) -> Entry { make(day, code: "EUR") }
        static let damaged = Entry(file: F.damaged, booking: nil)

        private static func make(_ day: Int, code: String?) -> Entry {
            let booking = B("2026-03-0\(day)", -100 * day, "Quarz Kiosk", "Snack \(day)", code)
            return Entry(file: F.bank([booking], name: "\(code == nil ? "asks" : "states")-\(day).csv"), booking: booking)
        }
    }

    enum Files: CaseIterable { case firstAsks, damagedSecond, twoAsk, allAsk, lastAsks }

    private static func entries(_ files: Files) -> [Entry] {
        switch files {
        case .firstAsks: [.asks(1), .states(2), .states(3)]
        case .damagedSecond: [.asks(1), .damaged, .states(3)]
        case .twoAsk: [.asks(1), .states(2), .asks(3)]
        case .allAsk: [.asks(1), .asks(2), .asks(3)]
        case .lastAsks: [.states(1), .damaged, .asks(3)]
        }
    }

    /// Where every file is now: stored, waiting for Retry, or skipped by the person. Each is in one place, and what is stored
    /// is exactly the stored files' bookings.
    private func check(_ entries: [Entry], skipped: [String], in desk: OutsideDesk) async throws {
        let stored = try await desk.fileNames()
        let failed = desk.imports.canRetry ? desk.imports.banner?.results.filter(\.failed).map(\.name) ?? [] : []
        #expect((stored + failed + skipped).sorted() == entries.map(\.file.name).sorted(), "stored \(stored), Retry \(failed), skipped \(skipped)")
        #expect(desk.imports.question == nil && !desk.imports.isBusy && desk.imports.waitingCount == failed.count)
        #expect(try await desk.lines() == entries.filter { stored.contains($0.file.name) }.compactMap(\.booking).lines(open: "EUR"))
    }

    enum Act: CaseIterable { case answer, skip, closeAndAnswer, lookAroundAndSkip, answerFirstThenSkip, breakOff }

    @Test(arguments: Files.allCases, Act.allCases) func everyFileEndsInOnePlace(_ files: Files, _ act: Act) async throws {
        let desk = try await OutsideDesk.open("EUR"), entries = Self.entries(files)
        await desk.give(entries.map(\.file))
        var skipped: [String] = [], asked: [String] = []
        while desk.imports.question != nil, asked.count < 6 {
            let window = try await desk.window(), name = window.file.name
            asked.append(name)
            // What came before the question is stored, nothing after it.
            let place = try #require(entries.firstIndex { $0.file.name == name })
            let earlier = entries.prefix(place).filter { $0.booking != nil }.map(\.file.name).filter { !skipped.contains($0) }
            #expect(try await desk.fileNames() == earlier.sorted())
            switch act {
            case .answer: try await desk.yes(window)
            case .skip:
                window.cancel()
                skipped.append(name)
            case .closeAndAnswer:
                // The app locks, or goes to the background and comes back: the window is gone from the screen, not its question.
                await desk.pick(rows: "USD", in: window)
                #expect(await window.appeared())
                let again = desk.imports.window(for: try #require(desk.imports.question), phone: desk.phone)
                #expect(again === window && again.currency.rows == "USD", "nothing picked is lost")
                await desk.retry()
                #expect(desk.imports.question?.id == window.asked.id, "nothing overtakes the question")
                await desk.pick(rows: "EUR", in: again)
                try await desk.yes(again)
            case .lookAroundAndSkip:
                await desk.pick(rows: "USD", in: window)
                try await desk.skip()
                #expect(await window.yes() == false || desk.imports.question?.id != window.asked.id)
                skipped.append(name)
            case .answerFirstThenSkip:
                if asked.count == 1 { try await desk.yes(window) } else { window.cancel(); skipped.append(name) }
            case .breakOff:
                desk.work.intercept[.importFiles] = { throw CancellationError() }
                try await desk.yes(window)
                #expect(desk.imports.canRetry && desk.imports.question == nil)
                await desk.retry()
            }
            await desk.imports.pendingImportsFinished()
        }
        #expect(Set(asked).count == asked.count, "nobody is asked twice about a file")
        #expect(asked == entries.map(\.file.name).filter { $0.hasPrefix("asks") })
        try await check(entries, skipped: skipped, in: desk)
        // Trying again changes nothing.
        await desk.retry()
        try await check(entries, skipped: skipped, in: desk)
    }

    /// iOS ends the time in the background while the first, second or third file is about to be stored. Retry stores the rest;
    /// no file is there twice and none is lost.
    @Test(arguments: 1...3, [false, true]) func theBackgroundTimeEnds(at file: Int, firstAsks: Bool) async throws {
        let background = Background()
        let desk = try await OutsideDesk.open("EUR", activity: background)
        let entries = [firstAsks ? Entry.asks(1) : .states(1), .states(2), .states(3)]
        var count = 0
        let expire = { @MainActor () -> Void in
            count += 1
            if count == file { background.expire() }
        }
        if firstAsks {
            await desk.give(entries.map(\.file))
            let window = try await desk.window()
            await desk.pick(rows: "EUR", in: window)
            desk.phone.beforeStore = { expire() }
            try await desk.yes(window)
        } else {
            desk.phone.beforeStore = { expire() }
            await desk.give(entries.map(\.file))
        }
        #expect(count >= file)
        #expect(desk.imports.question == nil && desk.imports.canRetry)
        desk.phone.beforeStore = nil
        await desk.retry()
        try await check(entries, skipped: [], in: desk)
        #expect(!desk.imports.canRetry)
    }

    /// A file given while another one asks waits its turn; one given again after it was skipped asks again.
    @Test func filesThatComeLater() async throws {
        let desk = try await OutsideDesk.open("EUR"), entries = [Entry.asks(1), .states(2), .states(3)]
        await desk.give(entries[0].file)
        await desk.give(entries[1].file)
        await desk.give(entries[2].file)
        #expect(try await desk.fileNames().isEmpty)
        #expect(desk.imports.waitingCount == 2 && desk.imports.question != nil)
        try await desk.skip()
        try await check(entries, skipped: [entries[0].file.name], in: desk)
        await desk.give(entries[0].file)
        #expect(desk.imports.question != nil)
        try await desk.yes(try await desk.window())
        try await check(entries, skipped: [], in: desk)
    }

    /// Yes tapped twice, and Cancel right after it: the file is stored once.
    @Test func aSecondTapDoesNothing() async throws {
        let desk = try await OutsideDesk.open("EUR"), entries = [Entry.asks(1), .asks(2)]
        await desk.give(entries.map(\.file))
        let window = try await desk.window()
        #expect(await window.yes())
        #expect(await window.yes() == false)
        window.cancel()
        await desk.imports.pendingImportsFinished()
        #expect(desk.imports.question?.id != window.asked.id && desk.imports.question != nil, "the next file isn't skipped by it")
        #expect(await window.yes() == false)
        try await desk.yes(try await desk.window())
        try await check(entries, skipped: [], in: desk)
    }

    /// The same file twice in one go, both ask: the second window says that nothing in it is new.
    @Test(arguments: ["EUR", "GBP"]) func theSameFileTwiceInOneGo(home: String) async throws {
        let desk = try await OutsideDesk.open(home), file = Entry.asks(1).file
        await desk.give(file, file)
        let first = try await desk.window()
        await desk.pick(rows: home, account: .new("Mine"), in: first)
        try await desk.yes(first)
        let second = try await desk.window()
        await desk.pick(rows: home, in: second)
        #expect(second.question?.content?.newCount == 0 && second.question?.content?.alreadyCount == 1)
        try await desk.yes(second)
        #expect(try await desk.lines() == ["2026-03-01 -1 \(home)"])
        #expect(try await desk.phone.ledger.accounts().count == 1)
    }

    /// The first file makes an account, which the next file of the same table is proposed, though both came together.
    @Test func theNextFileKnowsTheAccountTheFirstOneMade() async throws {
        let desk = try await OutsideDesk.open("GBP")
        let march = [B("2026-03-01", -100), B("2026-03-20", -200)], april = [B("2026-03-20", -200), B("2026-04-02", -300)]
        await desk.give(F.unknown(march, name: "march.csv"), F.unknown(april, name: "april.csv"))
        let first = try await desk.window()
        #expect(first.file.name == "march.csv")
        await desk.pick(account: .new("Mine"), in: first)
        try await desk.yes(first)
        let second = try await desk.window()
        #expect(second.file.name == "april.csv" && second.account?.question.name == "Mine")
        #expect(second.question?.content?.newCount == 1)
        try await desk.yes(second)
        #expect(try await desk.lines() == [B("2026-03-01", -100), B("2026-03-20", -200), B("2026-04-02", -300)].lines())
        #expect(try await desk.phone.ledger.accounts().map(\.name) == ["Mine"])
    }

    /// The first file decides what a new store adds up in only by its Yes. Skipped, it decides nothing.
    @Test(arguments: [false, true]) func theFirstFileDecidesOnlyWithAYes(isSkipped: Bool) async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open(nil), entries = [Entry.asks(1), .states(2)]
            await desk.give(entries.map(\.file))
            let window = try await desk.window()
            await desk.pick(rows: "CHF", in: window)
            #expect(try await desk.phone.ledger.homeCurrency() == nil)
            if isSkipped { window.cancel(); await desk.imports.pendingImportsFinished() } else { try await desk.yes(window) }
            #expect(try await desk.phone.ledger.homeCurrency()?.code == (isSkipped ? "EUR" : "CHF"))
            let expected = isSkipped ? ["2026-03-02 -2 EUR"] : ["2026-03-01 -1 CHF", "2026-03-02 -2 EUR"]
            #expect(try await desk.lines() == expected)
        }
    }

    /// A refused file in the middle: the ones around it are stored, and it alone waits for Retry, without the others again.
    @Test func aRefusedFileHoldsNothingUp() async throws {
        try await T.open("GB") {
            let desk = try await OutsideDesk.open("GBP")
            let refused = try UkUsFiles.changed("paypal-gb.csv", [("\"Alex Example\",\"General Payment\",\"Completed\"", "\"Alex Example\",\"General Payment\",\"Pending\"")])
            let before = F.camt([B("2026-03-01", -100)], name: "before.xml"), after = F.camt([B("2026-03-02", -200)], name: "after.xml")
            await desk.give(before, refused, after)
            for _ in 0..<2 {
                #expect(desk.imports.question == nil && desk.imports.canRetry && desk.imports.waitingCount == 1)
                #expect(try await desk.fileNames() == ["after.xml", "before.xml"])
                #expect(try await desk.lines() == ["2026-03-01 -1 GBP", "2026-03-02 -2 GBP"])
                await desk.retry()
            }
            desk.imports.discard()
            #expect(desk.imports.waitingCount == 0 && !desk.imports.canRetry)
            #expect(try await desk.lines().count == 2)
        }
    }
}
