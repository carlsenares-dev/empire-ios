import Foundation
import Testing
@testable import Aresium

@MainActor
struct CardPurchaseAnswerTests {
    @Test func holdsWhileItsAccountIsStoredAndNoOtherOneCounts() throws {
        typealias Accounts = CardPurchaseAnswer.Accounts
        let both = Accounts(stored: ["current", "reserve", "paypal"], counting: ["current", "reserve", "paypal"])
        let answer = try #require(CardPurchaseAnswer.given(for: "current", among: both))
        #expect(answer == .account(id: "current", knownAccounts: ["current", "reserve"]) && answer.kept(with: both) == answer)
        #expect(answer.kept(with: Accounts(stored: both.stored, counting: [])) == answer, "left out, both are still known")
        let gone = answer.kept(with: Accounts(stored: ["current"], counting: ["current"]))
        #expect(gone == .account(id: "current", knownAccounts: ["current"]) && gone?.kept(with: both) == nil)
        #expect(answer.kept(with: Accounts(stored: ["reserve"], counting: ["reserve"])) == nil)
        let three = both.stored.union(["card"])
        #expect(answer.kept(with: Accounts(stored: three, counting: both.counting)) == answer, "it doesn't count yet")
        #expect(answer.kept(with: Accounts(stored: three, counting: three)) == nil)

        // Its own account is known also when it is left out just then, any other left-out one isn't.
        #expect(CardPurchaseAnswer.given(for: "current", among: Accounts(stored: three, counting: ["reserve"]))
            == .account(id: "current", knownAccounts: ["current", "reserve"]))
        #expect(CardPurchaseAnswer.given(for: "paypal", among: both) == nil)
        #expect(CardPurchaseAnswer.given(for: "card", among: both) == nil)
        for accounts in [both, Accounts(stored: [], counting: [])] {
            #expect(CardPurchaseAnswer.given(for: nil, among: accounts) == .no && CardPurchaseAnswer.no.kept(with: accounts) == .no)
        }
    }

    @Test func defaultsKeepTheThreeStates() {
        let defaults = PhoneTest.defaults()
        #expect(CardPurchaseAnswer.read(from: defaults) == nil)
        let answer = CardPurchaseAnswer.account(id: "current", knownAccounts: ["current", "reserve"])
        for value in [CardPurchaseAnswer.no, answer, nil] {
            CardPurchaseAnswer.write(value, to: defaults)
            #expect(CardPurchaseAnswer.read(from: defaults) == value)
        }
        defaults.set(Data("old value".utf8), forKey: CardPurchaseAnswer.key)
        #expect(CardPurchaseAnswer.read(from: defaults) == nil)
    }

    /// A backup has no answer. A No stays on the phone; a Yes is about an account that an empty store doesn't have, so the
    /// question comes again.
    @Test(arguments: [true, false]) func restoreBringsNoAnswer(no: Bool) async throws {
        let source = try await PhoneTest.backend(chosen: ["groceries"])
        _ = try await source.setHomeCurrency(.euro)
        let today = try #require(ReceiptDay.date(source.today()))
        let current = try #require(try await source.importFiles([PaypalCardSample.account(now: today)]).first?.accountID)
        _ = try await source.importFiles([PhoneTest.vrBank([("02.09.2025", "Alder Books", "Made-up purchase", -1_200)])])
        let token = await source.ledger.batchObserver().token
        try await source.answerCardPurchases(paidFrom: current, matching: token)
        #expect(source.cardPurchaseAnswer?.accountID == current)
        let backup = try await source.export().encoded()
        #expect(!String(decoding: backup, as: UTF8.self).localizedCaseInsensitiveContains("cardPurchase"))

        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let defaults = PhoneTest.defaults()
        CardPurchaseAnswer.write(no ? .no : .account(id: current, knownAccounts: [current]), to: defaults)
        let holder = PhoneStoreHolder(dashboard: DashboardStore(showsCurrency: false), defaults: defaults, storage: storage,
                                      makeEngine: { try PhoneTest.engine() })
        await holder.start()
        let phone = try #require(holder.phone)
        try await phone.restore(backup)
        #expect(phone.cardPurchaseAnswer == (no ? .no : nil) && CardPurchaseAnswer.read(from: defaults) == phone.cardPurchaseAnswer)
        let accounts = try await phone.ledger.cardPurchaseAccounts()
        #expect(accounts.stored.count == 2 && accounts.counting == accounts.stored)
        let restored = await phone.ledger.batchObserver().token
        try await phone.answerCardPurchases(paidFrom: current, matching: restored)
        #expect(CardPurchaseAnswer.read(from: defaults) == .account(id: current, knownAccounts: accounts.stored))
        #expect(phone.dashboardPreferences.cardPurchasesPaidFrom(among: accounts) == current)
        try await phone.answerCardPurchases(paidFrom: nil, matching: restored)
        #expect(CardPurchaseAnswer.read(from: defaults) == .no)
    }

    /// Whatever can't be deleted, a kept answer never meets another store's payments.
    @Test func deletionClearsTheAnswerFirst() async throws {
        struct Denied: Error {}
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        let defaults = PhoneTest.defaults()
        CardPurchaseAnswer.write(.no, to: defaults)
        var denied = true
        let holder = PhoneStoreHolder(dashboard: DashboardStore(), defaults: defaults, storage: storage, deleteStore: {
            if denied { throw Denied() }
            try $0.delete()
        }, makeEngine: { try PhoneTest.engine() })
        await holder.start()
        #expect(holder.phone?.cardPurchaseAnswer == .no)
        await #expect(throws: Denied.self) { try await holder.deleteLocalData() }
        #expect(CardPurchaseAnswer.read(from: defaults) == nil)
        denied = false
        try await holder.deleteLocalData()
        #expect(holder.phone != nil)
        #expect(holder.phone?.cardPurchaseAnswer == nil)
        #expect(CardPurchaseAnswer.read(from: defaults) == nil)
    }

    @Test func aWidgetSnapshotThatStaysDoesNotKeepTheAnswer() async throws {
        let storage = PhoneTest.storage()
        let folder = storage.root.deletingLastPathComponent().appending(path: "widget-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: folder.appending(path: "widget-snapshot.json"))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            for url in [folder, storage.root] { try? FileManager.default.removeItem(at: url) }
        }
        let defaults = PhoneTest.defaults()
        CardPurchaseAnswer.write(.no, to: defaults)
        let publisher = WidgetSnapshotPublisher(store: WidgetSnapshotStore(directory: folder), reloadTimelines: {})
        let holder = PhoneStoreHolder(dashboard: DashboardStore(widgetPublisher: publisher), defaults: defaults, storage: storage,
                                      makeEngine: { try PhoneTest.engine() })
        await #expect(throws: (any Error).self) { try await holder.deleteLocalData() }
        #expect(CardPurchaseAnswer.read(from: defaults) == nil)
    }
}
