import Foundation
import Testing
import UIKit
@testable import Aresium

// Written from what the screens promise, not from how they are built. Every name and amount is made up.

/// Texts as a person reads them: the spaces that hold a date together and the curly apostrophe are plain ones here.
private nonisolated func plain(_ text: String) -> String {
    text.replacingOccurrences(of: "\u{a0}", with: " ").replacingOccurrences(of: "\u{202f}", with: " ")
        .replacingOccurrences(of: "\u{2019}", with: "'")
}

/// An old balance says from when it is.
@MainActor
@Suite(.ownHomeCurrency)
struct BalanceDayOutsideTests {
    private let current = LedgerAccount(id: "bank:fictional-current", name: "Fictional Current")
    private let savings = LedgerAccount(id: "bank:fictional-savings", name: "Fictional Savings")

    @Test func twoAccountsWithDifferentDaysNameTheOldest() async throws {
        let phone = try await phone()
        try await add([booking("2025-08-31", "-20.00", balance: "500.00")], to: current, in: phone)
        try await add([booking("2025-10-20", "-30.00", balance: "200.00")], to: savings, in: phone)
        let store = try await shown(phone)

        #expect(store.dashboard?.accounts?.latest.totalCents == 70_000)
        try expect(current, says: "As of 31 August", in: store)
        try expect(savings, says: "As of 20 October", in: store)
        #expect(try total(store) == "Oldest balance: 31 August")

        // A month that is over is called what it always was.
        let september = try #require(store.accountPage(current.id, month: "2025-09", language: .english))
        #expect(september.month == "2025-09" && !plain(september.when).contains("As of"))
    }

    @Test func accountsOfTheSameDayShareItAndTodayStaysToday() async throws {
        let phone = try await phone()
        try await add([booking("2025-10-20", "-20.00", balance: "500.00")], to: current, in: phone)
        try await add([booking("2025-10-20", "-30.00", balance: "200.00")], to: savings, in: phone)
        var store = try await shown(phone)
        try expect(current, says: "As of 20 October", in: store)
        try expect(savings, says: "As of 20 October", in: store)
        #expect(try total(store) == "As of 20 October")

        // One of them reaches today, the other doesn't.
        try await add([booking("2025-10-30", "-1.00")], to: current, in: phone)
        store = try await shown(phone)
        try expect(current, says: "Today", in: store)
        try expect(savings, says: "As of 20 October", in: store)
        #expect(try total(store) == "Oldest balance: 20 October")

        try await add([booking("2025-10-30", "-2.00")], to: savings, in: phone)
        store = try await shown(phone)
        #expect(store.dashboard?.accounts?.latest.totalCents == 69_700)
        try expect(current, says: "Today", in: store)
        try expect(savings, says: "Today", in: store)
        #expect(try total(store) == "Today on your accounts")
    }

    @Test func aTypedBalanceIsAsNewAsTheNewestBookingInIt() async throws {
        let phone = try await phone()
        try await add([booking("2025-10-02", "-20.00"), booking("2025-10-12", "-30.00")], to: current, in: phone)
        let store = try await shown(phone)

        // Typed before the newest booking, which is counted on top.
        try await type("2025-10-05", 10_000, for: current, in: store)
        #expect(store.dashboard?.accounts?.latest.totalCents == 7_000)
        try expect(current, says: "As of 12 October", in: store)
        #expect(try total(store) == "As of 12 October")

        // Typed after every booking.
        try await type("2025-10-20", 9_000, for: current, in: store)
        #expect(store.dashboard?.accounts?.latest.totalCents == 9_000)
        try expect(current, says: "As of 20 October", in: store)

        try await type("2025-10-30", 8_000, for: current, in: store)
        try expect(current, says: "Today", in: store)
        #expect(try total(store) == "Today on your accounts")
    }

    enum Stray: CaseIterable { case otherCurrency, future, cash }

    @Test(arguments: Stray.allCases)
    func whatIsNotInTheBalanceMovesNoDay(stray: Stray) async throws {
        let phone = try await phone()
        try await add([booking("2025-10-03", "-20.00", balance: "500.00")], to: current, in: phone)
        switch stray {
        case .otherCurrency: try await add([booking("2025-10-21", "-7.00", currency: "USD")], to: current, in: phone)
        case .future: try await add([booking("2025-11-05", "-7.00")], to: current, in: phone)
        case .cash:
            _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 7, date: "2025-10-28", what: "Fictional stall"))
        }
        let store = try await shown(phone)
        #expect(store.dashboard?.accounts?.latest.totalCents == 50_000)
        try expect(current, says: "As of 3 October", in: store)
        #expect(try total(store) == "As of 3 October")

        if stray == .future {
            // On a later day the same booking is in the balance.
            let later = PhoneBackend(ledger: phone.ledger, engine: phone.engine, defaults: PhoneTest.defaults())
            later.today = { "2025-11-06" }
            try await later.load()
            try await later.refresh()
            let then = try await shown(later)
            #expect(then.dashboard?.accounts?.latest.totalCents == 49_300)
            try expect(current, says: "As of 5 November", in: then)
        } else {
            // An ordinary booking does move it.
            try await add([booking("2025-10-22", "-7.00")], to: current, in: phone)
            let then = try await shown(phone)
            #expect(then.dashboard?.accounts?.latest.totalCents == 49_300)
            try expect(current, says: "As of 22 October", in: then)
        }
    }

    /// With the file left out the app may know the balance or not; it never dates it by a booking that isn't in it.
    @Test func aLeftOutFilesBookingsDateNothing() async throws {
        let phone = try await phone()
        let later = UUID()
        try await add([booking("2025-10-02", "-20.00"), booking("2025-10-12", "-30.00")], to: current, in: phone)
        try await add([booking("2025-10-20", "-5.00")], to: current, in: phone, id: later)
        let typing = try await shown(phone)
        try await type("2025-10-05", 10_000, for: current, in: typing)
        try expect(current, says: "As of 20 October", in: typing)

        try await phone.setImportLeftOut(later, to: true)
        let without = try await shown(phone)
        let page = try #require(without.accountPage(current.id, month: nil, language: .english))
        #expect(plain(page.when) == (page.balance == nil ? "Today" : "As of 12 October"))
        let row = try #require(without.accountsTab(language: .english)?.rows.first { $0.id == current.id })
        #expect(!plain(row.spoken).contains("20 October"))

        try await phone.setImportLeftOut(later, to: false)
        try expect(current, says: "As of 20 October", in: try await shown(phone))
    }

    @Test func anAccountWithoutABalanceHasNoDay() async throws {
        let phone = try await phone()
        try await add([booking("2025-10-03", "-20.00", balance: "500.00")], to: current, in: phone)
        try await add([booking("2025-10-20", "-30.00")], to: savings, in: phone)
        let store = try await shown(phone)
        try expect(current, says: "As of 3 October", in: store)

        let page = try #require(store.accountPage(savings.id, month: nil, language: .english))
        #expect(page.balance == nil && page.offersBalanceEntry, "it still asks for the balance")
        #expect(page.when == "Today" && page.months.map(\.name) == ["Today"])
        let row = try #require(store.accountsTab(language: .english)?.rows.first { $0.id == savings.id })
        #expect(row.balance == nil && !plain(row.spoken).localizedCaseInsensitiveContains("as of"))
    }

    @Test func aDayOfAnotherYearNamesItsYear() async throws {
        let phone = try await phone(today: "2026-01-15")
        try await add([booking("2025-12-28", "-20.00", balance: "500.00")], to: current, in: phone)
        var store = try await shown(phone)
        try expect(current, says: "As of 28 December 2025", in: store)
        #expect(try total(store) == "As of 28 December 2025")

        try await add([booking("2026-01-10", "-30.00", balance: "200.00")], to: savings, in: phone)
        store = try await shown(phone)
        try expect(savings, says: "As of 10 January", in: store)
        #expect(try total(store) == "Oldest balance: 28 December 2025")
    }

    @Test func theDaysInGerman() async throws {
        let phone = try await phone(today: "2026-01-15")
        try await add([booking("2025-10-31", "-20.00", balance: "500.00")], to: current, in: phone)
        try await add([booking("2026-01-10", "-30.00", balance: "200.00")], to: savings, in: phone)
        let store = try await shown(phone)
        try expect(current, says: "Stand 31. Oktober 2025", in: store, language: .german)
        try expect(savings, says: "Stand 10. Januar", in: store, language: .german)
        #expect(try total(store, language: .german) == "Ältester Stand: 31. Oktober 2025")
    }

    // MARK: helpers

    private func phone(today: String = "2025-10-30") async throws -> PhoneBackend {
        let phone = try await PhoneTest.backend()
        phone.today = { today }
        return phone
    }

    private func booking(_ day: String, _ amount: String, balance: String? = nil, currency: String = "EUR") -> BankTxn {
        BankTxn(externalId: "\(day) \(amount) \(currency)", bookingDate: day, amount: amount, balance: balance,
                currency: currency, description: "Fictional purchase", counterparty: "Fictional Shop")
    }

    private func add(_ rows: [BankTxn], to account: LedgerAccount, in phone: PhoneBackend, id: UUID = UUID()) async throws {
        _ = try await phone.ledger.add(HomeTest.file(rows), account: account, fileName: "\(id).csv", attemptID: id, home: .euro)
        try await phone.refresh()
    }

    private func type(_ day: String, _ cents: Int, for account: LedgerAccount, in store: DashboardStore) async throws {
        try await store.setTypedBalance(TypedBalance(day: day, cents: cents), accountID: account.id,
                                        matching: try #require(store.currentLedgerRevision))
    }

    private func shown(_ phone: PhoneBackend) async throws -> DashboardStore {
        let store = DashboardStore(phone: phone)
        await store.reload()
        try #require(store.error == nil && store.dashboard?.accounts?.error == nil)
        return store
    }

    /// The caption of the total over all accounts.
    private func total(_ store: DashboardStore, language: AppLanguage = .english) throws -> String {
        let tab = try #require(store.accountsTab(language: language))
        try #require(tab.total != nil, "every balance is known")
        return plain(tab.caption)
    }

    /// The account's own caption and its row for now in Months say `words`, a date also for VoiceOver; no older month does.
    private func expect(_ account: LedgerAccount, says words: String, in store: DashboardStore,
                        language: AppLanguage = .english, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let page = try #require(store.accountPage(account.id, month: nil, language: language), sourceLocation: sourceLocation)
        #expect(page.balance != nil, "a known balance", sourceLocation: sourceLocation)
        #expect(plain(page.when) == words, sourceLocation: sourceLocation)
        let now = page.months.first { $0.key == page.month }
        #expect(now.map { plain($0.name) } == words, sourceLocation: sourceLocation)
        let older = page.months.filter { $0.key != page.month }.map { plain($0.name) }
        #expect(older.allSatisfy { !$0.contains("As of") && !$0.contains("Stand") }, "\(older)", sourceLocation: sourceLocation)
        guard words != "Today" else { return }
        let row = try #require(store.accountsTab(language: language)?.rows.first { $0.id == account.id },
                               sourceLocation: sourceLocation)
        #expect(plain(row.spoken).localizedCaseInsensitiveContains(words), "\(plain(row.spoken))", sourceLocation: sourceLocation)
        let month = plain(now?.spoken ?? "")
        #expect(month.localizedCaseInsensitiveContains(words), "\(month)", sourceLocation: sourceLocation)
    }
}

/// A second share of one repayment adds to the first.
@MainActor
@Suite(.ownHomeCurrency)
struct SecondShareOutsideTests {
    /// From the expense's page and from the money's: 60 and then 40 of the same 100.
    @Test(arguments: [("trip", "friend"), ("friend", "trip")])
    func theSecondShareAddsToTheFirst(page id: String, other: String) async throws {
        let (phone, store) = try await setup()
        let (_, first) = try await share(on: id, with: other, in: store)
        first.amountText = "60"
        #expect(await first.confirm())
        #expect(try await links(phone) == [LedgerPayback(payment: "trip", amount: "60.00")])
        #expect(october(store) == [40, 40])

        let (page, second) = try await share(on: id, with: other, in: store)
        second.amountText = "40"
        #expect(second.canConfirm)
        #expect(await second.confirm())
        #expect(try await links(phone) == [LedgerPayback(payment: "trip", amount: "100.00")])
        #expect(october(store) == [0, 0])

        // What it says is what was added, and Undo takes only that away.
        let offer = try #require(page.paybacks.undo)
        #expect(offer.message.contains("€40.00") && !offer.message.contains("100"), "\(offer.message)")
        await offer.undo?()
        #expect(try await links(phone) == [LedgerPayback(payment: "trip", amount: "60.00")])
        #expect(october(store) == [40, 40])
    }

    @Test func aboveTheRestNothingIsSaved() async throws {
        let (phone, store) = try await setup()
        _ = try await store.setPayback(from: "friend", to: "trip", amount: 60)
        let (_, window) = try await share(on: "trip", with: "friend", in: store)
        window.amountText = "40.01"
        #expect(window.check == .tooMuch && !window.canConfirm)
        #expect(await window.confirm() == false)
        await #expect(throws: (any Error).self) {
            _ = try await store.setPayback(from: "friend", to: "trip", amount: 40.01, adding: true)
        }
        #expect(try await links(phone) == [LedgerPayback(payment: "trip", amount: "60.00")])
        #expect(october(store) == [40, 40])
    }

    enum Taken: CaseIterable { case ofTheExpense, ofTheMoney }

    /// While the window offers 40, 15 of them go elsewhere: refused, never saved as the 25 that are left.
    @Test(arguments: Taken.allCases)
    func aRestThatShrankMeanwhileIsRefused(taken: Taken) async throws {
        let (phone, store) = try await setup()
        _ = try await store.setPayback(from: "friend", to: "trip", amount: 60)
        let (_, window) = try await share(on: "trip", with: "friend", in: store)
        window.amountText = "40"
        #expect(window.canConfirm)
        switch taken {
        case .ofTheExpense: _ = try await store.setPayback(from: "colleague", to: "trip", amount: 15)
        case .ofTheMoney: _ = try await store.setPayback(from: "friend", to: "dinner", amount: 15)
        }
        #expect(await window.confirm() == false)
        #expect(window.problem != nil, "it says that nothing was saved")
        #expect(try await links(phone).first { $0.payment == "trip" }?.amount == "60.00")
        #expect(try await links(phone).first { $0.payment == "dinner" }?.amount == (taken == .ofTheMoney ? "15.00" : nil))
    }

    /// What is added to is the link as it is stored then, not as the window saw it.
    @Test func theShareIsAddedToTheLinkOfThatMoment() async throws {
        let (phone, store) = try await setup()
        _ = try await store.setPayback(from: "friend", to: "trip", amount: 60)
        let (_, window) = try await share(on: "friend", with: "trip", in: store)
        window.amountText = "40"
        _ = try await store.setPayback(from: "friend", to: "trip", amount: 30)
        #expect(await window.confirm())
        #expect(try await links(phone) == [LedgerPayback(payment: "trip", amount: "70.00")])
        #expect(october(store) == [30, 30])
    }

    @Test func thePenStillSetsTheAmount() async throws {
        let (phone, store) = try await setup()
        _ = try await store.setPayback(from: "friend", to: "trip", amount: 60)
        let row = try #require(store.dashboard?.transactions.first { $0.id == "trip" })
        let page = store.transactionDetailStore(for: row)
        await page.load()
        await page.paybacks.load()
        let detail = try #require(page.detail)
        let link = try #require(PaybackSectionContent(detail: detail, state: page.paybacks.state).links.first)
        page.paybacks.edit(link, detail: detail)
        let window = try #require(page.paybacks.window)
        await window.load()
        #expect(window.isEditing && window.amountText == "60.00")
        window.amountText = "25"
        #expect(await window.confirm())
        #expect(try await links(phone) == [LedgerPayback(payment: "trip", amount: "25.00")])
        #expect(october(store) == [75, 75])
    }

    @Test(arguments: [([0.1, 0.2], "0.30"), ([33.33, 33.33, 33.34], "100.00"), ([19.99, 0.01, 0.07], "20.07")])
    func sharesAddUpToTheCent(shares: [Double], stored: String) async throws {
        let (phone, store) = try await setup()
        for share in shares { _ = try await store.setPayback(from: "friend", to: "trip", amount: share, adding: true) }
        #expect(try await links(phone) == [LedgerPayback(payment: "trip", amount: stored)])
    }

    // MARK: helpers

    /// October has a trip of 100 and 100 from a friend. A dinner of 50 and a colleague's 50 are in September, so they are
    /// not in October's sums.
    private func setup() async throws -> (PhoneBackend, DashboardStore) {
        func payment(_ id: String, _ amount: String, day: String, category: String) -> LedgerPayment {
            LedgerPayment(id: id, account: "fictional-bank", source: "bank", externalId: "fictional-" + id, bookingDate: day,
                          amount: amount, currency: "EUR", text: "Fictional payment " + id, counterparty: "Fictional " + id,
                          category: category, categorySource: .manual, extraCategories: [], sequence: 0)
        }
        let phone = try await PhoneTest.backend()
        let chosen = ["other", "groceries", "salary"].enumerated().map { ChosenCategory(id: $0.element, order: $0.offset) }
        let payments = [payment("trip", "-100.00", day: "2025-10-10", category: "groceries"),
                        payment("friend", "100.00", day: "2025-10-12", category: "salary"),
                        payment("colleague", "50.00", day: "2025-09-12", category: "salary"),
                        payment("dinner", "-50.00", day: "2025-09-10", category: "groceries")]
        try await phone.ledger.restore(LedgerExport(schema: 10, exported: "2025-10-27",
            accounts: [LedgerAccount(id: "fictional-bank", name: "Fictional Bank")], payments: payments,
            categories: chosen, learned: [], layouts: []), catalog: #require(phone.catalog))
        try await phone.refresh()
        let store = DashboardStore(phone: phone)
        await store.reload()
        try #require(store.error == nil)
        return (phone, store)
    }

    /// The window "Also pays back…" / "Also paid back by…" with the other payment picked, at its amount.
    private func share(on id: String, with other: String,
                       in store: DashboardStore) async throws -> (TransactionDetailStore, PaybackWindow) {
        let row = try #require(store.dashboard?.transactions.first { $0.id == id })
        let page = store.transactionDetailStore(for: row)
        await page.load()
        await page.paybacks.load()
        page.paybacks.begin(detail: try #require(page.detail))
        let window = try #require(page.paybacks.window)
        await window.load()
        window.toggle(try #require(window.suggestions?.first { $0.id == other }))
        window.next()
        return (page, window)
    }

    /// What October counts as spent and as received.
    private func october(_ store: DashboardStore) -> [Double] {
        (store.dashboard?.byMonth["2025-10"]).map { [$0.expense, $0.income] } ?? []
    }

    private func links(_ phone: PhoneBackend) async throws -> [LedgerPayback] {
        try await phone.ledger.payment("friend")?.paysBack ?? []
    }
}

/// Unticking a category of one's own asks before it is gone.
@MainActor
@Suite(.ownHomeCurrency)
struct UntickOwnCategoryOutsideTests {
    enum Held: CaseIterable {
        case nothing, payment, cashEntry, receipt, extra, joinedReceipt
        /// Something would be left without a category: the sheet asks where it goes. Otherwise a question is enough.
        var asksWhere: Bool { [.payment, .cashEntry, .receipt].contains(self) }
    }

    @Test(arguments: Held.allCases)
    func untickingAsksAndCancelKeepsEverything(held: Held) async throws {
        let (phone, own) = try await filled(with: held)
        let before = try await phone.ledger.export(on: .distantPast)
        let picker = try await picker(phone)

        await picker.toggle(own)
        if held.asksWhere {
            #expect(picker.removal == nil)
            let asked = try #require(picker.untick)
            #expect(plain(asked.title(language: .english)) == "Delete Fictional Craft?")
            #expect(asked.categoryID == own && asked.count == 1)
            #expect(asked.targets.contains { $0.id == "household" } && !asked.targets.contains { $0.id == own })
        } else {
            #expect(picker.untick == nil)
            let asked = try #require(picker.removal)
            #expect(plain(asked.title(language: .english)) == "Delete Fictional Craft?")
            #expect(asked.id == own)
            let message = asked.message(language: .english).lowercased()
            #expect(message.contains("learned"), "what was learned for it goes too: \(message)")
            if held == .extra { #expect(message.contains("payment"), "\(message)") }
            if held == .joinedReceipt { #expect(message.contains("receipt"), "\(message)") }
        }

        // Done and Back both save what is waiting: an open question is not an answer.
        #expect(await picker.flush())
        #expect(try await phone.ledger.export(on: .distantPast) == before)
        if held.asksWhere { picker.cancelUntick() } else { picker.cancelRemoval() }
        #expect(picker.untick == nil && picker.removal == nil)
        #expect(await picker.flush())
        #expect(picker.list?.isChosen(own) == true && picker.custom.map(\.id) == [own])
        #expect(try await phone.ledger.export(on: .distantPast) == before)
    }

    @Test(arguments: Held.allCases)
    func theAnswerDeletesItAndWhatItHeldIsKept(held: Held) async throws {
        let (phone, own) = try await filled(with: held)
        let payments = try await phone.ledger.payments().count, receipts = try await phone.receipts().count
        try await phone.ledger.remember(["fictional press": own])
        let picker = try await picker(phone)

        await picker.toggle(own)
        if held.asksWhere {
            let work = picker.resolve(try #require(picker.untick), moveTo: "household")
            #expect(await work?.value == true)
        } else {
            let work = picker.confirmRemoval(try #require(picker.removal))
            #expect(await work?.value == true)
        }
        #expect(await picker.flush())
        #expect(try await isChosen(own, in: phone) == false)
        #expect(try await phone.categories().custom.isEmpty)
        #expect(try await phone.ledger.learned().values.contains(own) == false, "what was learned for it is gone")
        #expect(try await phone.ledger.payments().count == payments)
        #expect(try await phone.receipts().count == receipts)

        let payment = try await phone.ledger.payments().first, receipt = try await phone.receipts().first
        switch held {
        case .nothing: break
        case .payment: #expect(payment?.category == "household")
        case .cashEntry, .receipt: #expect(receipt?.category == "household")
        case .extra: #expect(payment?.category == "groceries" && payment?.extraCategories == [])
        case .joinedReceipt:
            #expect(payment?.category == "groceries")
            #expect(receipt?.paymentID == payment?.id && receipt?.category != own)
        }
    }

    /// An answer belongs to the question it was given to: not to the next one, whether that is about another category or
    /// about the same one, and to none once that question was cancelled.
    @Test func anAnswerToAnOlderQuestionDeletesNothing() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let first = try await phone.addCustom(named: "Fictional Craft", side: .spend)
        let second = try await phone.addCustom(named: "Fictional Sport", side: .spend)
        let picker = try await picker(phone)

        await picker.toggle(first)
        let old = try #require(picker.removal)
        picker.cancelRemoval()
        _ = await picker.confirmRemoval(old)?.value
        #expect(try await isChosen(first, in: phone), "cancelled")

        await picker.toggle(second)
        let other = try #require(picker.removal)
        try #require(other.id == second)
        _ = await picker.confirmRemoval(old)?.value
        #expect(try await isChosen(first, in: phone))
        #expect(try await isChosen(second, in: phone))
        #expect(picker.removal == other, "its own question still waits")
        picker.cancelRemoval()

        await picker.toggle(first)
        let again = try #require(picker.removal)
        _ = await picker.confirmRemoval(old)?.value
        #expect(try await isChosen(first, in: phone))
        #expect(await picker.confirmRemoval(again)?.value == true)
        #expect(await picker.flush())
        #expect(try await isChosen(first, in: phone) == false)
        #expect(try await isChosen(second, in: phone))
    }

    @Test func aMoveAnsweredForAnOlderSheetMovesNothing() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries", "household"])
        let first = try await phone.addCustom(named: "Fictional Craft", side: .spend)
        let second = try await phone.addCustom(named: "Fictional Sport", side: .spend)
        _ = try await phone.importFiles([PhoneTest.vrBank([("01.10.2025", "Fictional Kiosk", "Paper", -1000),
                                                           ("02.10.2025", "Fictional Rink", "Skates", -2000)])])
        for payment in try await phone.ledger.payments() {
            try await phone.ledger.setCategory(payment.id, category: payment.amountValue == -10 ? first : second, source: .manual)
        }
        try await phone.refresh()
        let before = try await phone.ledger.payments()
        let picker = try await picker(phone)

        await picker.toggle(first)
        let old = try #require(picker.untick)
        picker.cancelUntick()
        await picker.toggle(second)
        try #require(picker.untick?.categoryID == second)
        _ = await picker.resolve(old, moveTo: "household")?.value
        #expect(await picker.flush())
        #expect(try await isChosen(first, in: phone))
        #expect(try await isChosen(second, in: phone))
        #expect(try await phone.ledger.payments() == before)
    }

    /// The category offered as the target is gone by the time of the answer.
    @Test func aTargetThatIsGoneTakesNothing() async throws {
        let (phone, own) = try await filled(with: .payment)
        let picker = try await picker(phone)
        await picker.toggle(own)
        let asked = try #require(picker.untick)
        try #require(asked.targets.contains { $0.id == "household" })
        _ = try await phone.unchoose("household", moveTo: nil)

        let work = picker.resolve(asked, moveTo: "household")
        #expect(await work?.value != true)
        #expect(try await isChosen(own, in: phone), "not deleted either")
        #expect(try await phone.ledger.payments().first?.category == own)
    }

    @Test func aReadyMadeCategoryKeepsItsWays() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries", "gifts", "household"])
        _ = try await phone.importFiles([PhoneTest.vrBank([("01.10.2025", "Fictional Kiosk", "Paper", -1000)])])
        let payment = try #require(try await phone.ledger.payments().first)
        try await phone.ledger.setCategory(payment.id, category: "groceries", source: .manual)
        try await phone.refresh()
        let picker = try await picker(phone)

        // Nothing in it: gone from the list at once, and back at the next tap.
        await picker.toggle("gifts")
        #expect(picker.removal == nil && picker.untick == nil)
        #expect(picker.list?.isChosen("gifts") == false)
        await picker.toggle("gifts")
        #expect(picker.list?.isChosen("gifts") == true)

        // A payment in it: the sheet asks, and nothing is called deleted.
        await picker.toggle("groceries")
        let asked = try #require(picker.untick)
        #expect(picker.removal == nil && !asked.title(language: .english).contains("Delete"))
        #expect(await picker.resolve(asked, moveTo: "household")?.value == true)
        #expect(await picker.flush())
        #expect(try await phone.payment(payment.id)?.category == "household")
    }

    // MARK: helpers

    /// A store with the category "Fictional Craft", which has this and nothing else in it.
    private func filled(with held: Held) async throws -> (phone: PhoneBackend, own: String) {
        let phone = try await PhoneTest.backend(chosen: ["groceries", "household"])
        let own = try await phone.addCustom(named: "Fictional Craft", side: .spend)
        func receipt(_ method: ReceiptMethod) -> ReceiptDraft {
            ReceiptDraft(date: "2025-10-26", shop: "MUSTERMARKT LINDE", total: 27.65, currency: "EUR", method: method,
                         category: own, categorySource: .manual, rows: [], from: "text")
        }
        switch held {
        case .nothing: break
        case .payment, .extra, .joinedReceipt:
            _ = try await phone.importFiles([PhoneTest.vrBank([("27.10.2025", "MUSTERMARKT LINDE", "Kartenzahlung", -2765)])])
            let payment = try #require(try await phone.ledger.payments().first)
            try await phone.ledger.setCategory(payment.id, category: held == .payment ? own : "groceries",
                                               extras: held == .extra ? [own] : [], source: .manual)
            if held == .joinedReceipt {
                _ = try await phone.saveReceipt(receipt(.card))
                let joined = try #require(try await phone.receipts().first)
                try #require(joined.paymentID == payment.id && joined.category == own)
                try #require(try await phone.payment(payment.id)?.category == "groceries")
            }
        case .cashEntry:
            _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 4, date: "2025-10-20",
                                                           what: "Fictional stall", category: own))
        case .receipt: _ = try await phone.saveReceipt(receipt(.cash))
        }
        try await phone.refresh()
        return (phone, own)
    }

    private func picker(_ phone: PhoneBackend) async throws -> CategoryPickerModel {
        let picker = CategoryPickerModel(phone: phone) {}
        await picker.load()
        try #require(picker.list != nil && picker.problem == nil)
        return picker
    }

    private func isChosen(_ id: String, in phone: PhoneBackend) async throws -> Bool {
        try await phone.ledger.chosen().contains { $0.id == id }
    }
}

/// The lock doesn't move to a new iPhone, and the app says so once.
@MainActor
@Suite(.serialized)
struct LockLeftBehindOutsideTests {
    private typealias T = LockTest

    @Test func aMarkerWithoutALockIsToldOnceAndNeverLocks() throws {
        let (folder, marker) = try moved()
        defer { T.remove(folder) }
        let keychain = T.Storage()
        let lock = T.lock(keychain, marker: marker)
        #expect(!lock.isOn && !lock.isLocked && !lock.unreadable && !lock.hidesAmounts)
        lock.storeOpened(payments: 4)
        #expect(lock.lockOffNoticePending)
        #expect(!lock.isLocked && keychain.state == nil)
        #expect(try !marker.isPresent())

        lock.endLockOffNotice()
        #expect(!lock.lockOffNoticePending)
        #expect(!started(marker, keychain).lockOffNoticePending, "answered: not at the next start")
    }

    @Test func unansweredItIsStillThereAtTheNextStarts() throws {
        let (folder, marker) = try moved()
        defer { T.remove(folder) }
        let keychain = T.Storage()
        for _ in 0..<3 {
            let lock = started(marker, keychain)
            #expect(lock.lockOffNoticePending && !lock.isLocked)
        }
        started(marker, keychain).endLockOffNotice()
        #expect(!started(marker, keychain).lockOffNoticePending)
    }

    @Test(arguments: [false, true])
    func aKeychainThatCannotBeReadSaysNothing(hasLock: Bool) throws {
        let (folder, marker) = try moved()
        defer { T.remove(folder) }
        let keychain = T.Storage(hasLock ? T.coded() : nil)
        keychain.readFails = true
        let lock = T.lock(keychain, marker: marker)
        #expect(lock.unreadable && lock.isLocked && !lock.lockOffNoticePending)
        #expect(try marker.isPresent(), "the marker waits for a clear answer")

        keychain.readFails = false
        let next = started(marker, keychain)
        #expect(next.isLocked == hasLock && next.lockOffNoticePending == !hasLock)
    }

    @Test(arguments: [false, true])
    func aLockSwitchedOffByHandIsNoNews(faceID: Bool) async throws {
        let folder = try T.folder()
        defer { T.remove(folder) }
        let marker = LockInstallMarker(url: folder.appending(path: "Aresium").appending(path: LockInstallMarker.fileName))
        try FileManager.default.createDirectory(at: marker.root, withIntermediateDirectories: true)
        let keychain = T.Storage()
        let lock = started(marker, keychain)
        #expect(!lock.lockOffNoticePending, "an app that never had a lock")
        if faceID {
            #expect(await lock.setFaceID(true))
            #expect(lock.isOn)
            #expect(try marker.isPresent())
            #expect(await lock.setFaceID(false))
        } else {
            try await lock.setCode(T.code)
            #expect(lock.isOn)
            #expect(try marker.isPresent())
            try lock.removeCode()
        }
        #expect(!lock.isOn && !lock.lockOffNoticePending)
        #expect(!started(marker, keychain).lockOffNoticePending)
    }

    @Test func turningTheLockOnEndsIt() async throws {
        let (folder, marker) = try moved()
        defer { T.remove(folder) }
        let keychain = T.Storage()
        let lock = started(marker, keychain)
        try #require(lock.lockOffNoticePending)
        try await lock.setCode(T.code)
        #expect(lock.isOn && !lock.lockOffNoticePending)
        let next = started(marker, keychain)
        #expect(next.isLocked && !next.lockOffNoticePending)
        #expect(await next.enterCode(T.code) == .right)
        try next.removeCode()
        #expect(!next.lockOffNoticePending && !started(marker, keychain).lockOffNoticePending)
    }

    @Test func aStartWithoutPaymentsEndsIt() throws {
        let (folder, marker) = try moved()
        defer { T.remove(folder) }
        let keychain = T.Storage()
        let lock = T.lock(keychain, marker: marker)
        lock.storeOpened(payments: 0)
        #expect(!lock.lockOffNoticePending)
        #expect(!started(marker, keychain).lockOffNoticePending, "also once payments are there")
    }

    /// The app's own store, opened as at a start: with a payment the notice waits, without one it is over.
    @Test(arguments: [false, true])
    func theRealStoreDecides(hasPayment: Bool) async throws {
        let (folder, marker) = try moved()
        defer { T.remove(folder) }
        let keychain = T.Storage()
        let lock = T.lock(keychain, marker: marker)
        let holder = try await opened(PhoneStorage(root: marker.root), lock, hasPayment: hasPayment)
        try #require(holder.state == .open)
        #expect(lock.lockOffNoticePending == hasPayment)
        #expect(!lock.isLocked)
        #expect(started(marker, keychain).lockOffNoticePending == hasPayment)
    }

    /// "Delete everything", in Settings and as the way out of a forgotten code.
    @Test(arguments: [false, true])
    func deletingEverythingEndsIt(withTheLock: Bool) async throws {
        let (folder, marker) = try moved()
        defer { T.remove(folder) }
        let keychain = T.Storage()
        let lock = T.lock(keychain, marker: marker)
        let holder = try await opened(PhoneStorage(root: marker.root), lock, hasPayment: true)
        try #require(lock.lockOffNoticePending)
        if withTheLock { try await holder.deleteLocalDataAndReset(lock) } else { try await holder.deleteLocalData() }
        #expect(!lock.lockOffNoticePending && !lock.isLocked)
        #expect(!started(marker, keychain).lockOffNoticePending, "also once new payments are there")
    }

    @Test func theNoticeSaysItInItsWordsAndOnlyOnce() async throws {
        let (folder, marker) = try moved()
        defer { T.remove(folder) }
        let app = try await ShownApp(lockMarker: marker)
        defer { app.close() }
        try await app.wait("the notice") { app.windows.last is UIAlertController && app.rests }
        let alert = try #require(app.windows.last as? UIAlertController)
        let texts = ([alert.title, alert.message].compactMap(\.self) + app.controls(" ").compactMap(\.accessibilityLabel)).map(plain)
        #expect(texts.contains("Aresium's lock is off"), "\(texts)")
        #expect(texts.contains("It doesn't move to a new iPhone. You can turn it on again in Settings."), "\(texts)")
        #expect(Set(alert.actions.compactMap(\.title)) == ["Settings", "OK"])
        #expect(!app.lock.isLocked)
        try await app.tap("OK")
        try await app.wait("the notice to close") { app.windows.isEmpty && app.rests }
        #expect(!app.lock.lockOffNoticePending && !app.cover.showsSettings)
        #expect(!started(marker, T.Storage()).lockOffNoticePending)
    }

    // MARK: helpers

    /// The files of an iPhone that had a lock, as they arrive on a new one: the marker came along, the lock didn't.
    private func moved() throws -> (folder: URL, marker: LockInstallMarker) {
        let folder = try T.folder()
        let marker = LockInstallMarker(url: folder.appending(path: "Aresium").appending(path: LockInstallMarker.fileName))
        try FileManager.default.createDirectory(at: marker.root, withIntermediateDirectories: true)
        try marker.set(true)
        return (folder, marker)
    }

    /// The app started again on these files, its store open with payments.
    private func started(_ marker: LockInstallMarker, _ keychain: LockTest.Storage) -> AppLock {
        let lock = T.lock(keychain, marker: marker)
        lock.storeOpened(payments: 4)
        return lock
    }

    /// The app's store, opened as at a start, with one payment in it or none.
    private func opened(_ storage: PhoneStorage, _ lock: AppLock, hasPayment: Bool) async throws -> PhoneStoreHolder {
        let phone = try await PhoneTest.backend(storage: storage)
        if hasPayment { _ = try await phone.importFiles([PhoneTest.vrBank([("01.10.2025", "Fictional Kiosk", "Paper", -250)])]) }
        let holder = PhoneStoreHolder(dashboard: DashboardStore(widgetPublisher: .temporary()), defaults: PhoneTest.defaults(),
                                      storage: storage, makeEngine: { try PhoneTest.engine() })
        holder.launchLock = lock
        await holder.start()
        return holder
    }
}

/// The sum of a search counts every name found, not only the 50 listed.
@MainActor
@Suite(.ownHomeCurrency)
struct SearchSumOutsideTests {
    /// The names cost 1, 2, 3, … euros, so the sum of all is n(n + 1) / 2.
    @Test(arguments: [(50, 1_275.0, nil), (51, 1_326, "50 of 51 names shown"), (63, 2_016, "50 of 63 names shown")]
          as [(Int, Double, String?)])
    func theSumIsOverEveryName(names: Int, sum: Double, line: String?) async throws {
        let found = try await store(names).searchMatches("Stationers")
        #expect(found.count == names && found.rows.count == 50)
        #expect(found.total == ListTotal(amount: -sum, payments: names))
        #expect(found.limitLine(language: .english).map(plain) == line)
    }

    @Test func aShortListNeedsNoLine() async throws {
        let found = try await store(3).searchMatches("Stationers")
        #expect(found.count == 3 && found.rows.count == 3 && found.limitLine(language: .english) == nil)
        #expect(found.total == ListTotal(amount: -6, payments: 3))
    }

    @Test func theLineInGerman() async throws {
        let found = try await store(63).searchMatches("Stationers")
        #expect(found.limitLine(language: .german).map(plain) == "50 von 63 Namen")
    }

    /// Fifty names that count on no side stand above the one that counts, which the list doesn't reach.
    @Test func theOnlyCountedNameBelowTheCutIsInTheSum() async throws {
        let store = try await store(51)
        let phone = try #require(store.phone)
        // The oldest payment comes last among names that match equally well.
        let payments = try await phone.ledger.payments()
        let counted = try #require(payments.min { $0.bookingDate < $1.bookingDate })
        try #require(payments.filter { $0.bookingDate == counted.bookingDate }.count == 1)
        for payment in payments where payment.id != counted.id {
            try await phone.ledger.setCategory(payment.id, category: CategoryCatalog.savings, source: .manual)
        }
        try await phone.refresh()
        await store.reload()

        let found = store.searchMatches("Stationers")
        #expect(found.count == 51 && found.rows.count == 50)
        let shownCountNothing = found.rows.allSatisfy { $0.notCounted }
        try #require(shownCountNothing, "the counted name is the one cut off")
        #expect(found.total == ListTotal(amount: counted.amountValue, payments: 1))
        #expect(found.limitLine(language: .english).map(plain) == "50 of 51 names shown")
    }

    /// Payments to that many shops whose names share their second word; the first is the oldest.
    private func store(_ count: Int) async throws -> DashboardStore {
        let starts = ["Bal", "Dor", "Fen", "Gil", "Hup", "Jas", "Kor", "Lim", "Nov"]
        let ends = ["abo", "ilda", "ombe", "urit", "esk", "anto", "uvel"]
        let names = ends.flatMap { end in starts.map { "\($0)\(end) Stationers" } }
        try #require(count <= names.count)
        let rows = names.prefix(count).enumerated().map { index, name -> (String, String, String, Int) in
            (index == 0 ? "01.09.2025" : String(format: "%02d.10.2025", index % 27 + 1), name, "Fictional order", -(index + 1) * 100)
        }
        let phone = try await PhoneTest.backend()
        _ = try await phone.importFiles([PhoneTest.vrBank(rows)])
        let store = DashboardStore(phone: phone)
        await store.reload()
        try #require(store.error == nil)
        return store
    }
}

/// The source of cash spent, when the day moves before it.
@MainActor
@Suite(.ownHomeCurrency)
struct CashSourceOutsideTests {
    /// A withdrawal and cash received, both on 2 October.
    nonisolated static let kinds: [CashMovement.Kind] = [.withdrawal, .received]

    @Test(arguments: kinds)
    func addingBeforeTheSourceGoesBackToAutomatic(kind: CashMovement.Kind) async throws {
        let (phone, source) = try await setup(kind)
        let window = CashEntryModel(phone: phone, today: try day("2025-10-06"), language: .english)
        await window.load()
        window.amountText = "12.50"
        window.paidFrom = source
        window.date = try day("2025-10-04")
        #expect(window.paidFrom == source, "still after it")
        window.date = try day("2025-10-01")
        #expect(window.paidFrom == nil && window.paidFromName == "Automatic")
        let draft = try #require(window.draft())
        #expect(draft.paidFrom == nil)
        window.date = try day("2025-10-06")
        #expect(window.paidFrom == nil, "the choice is gone, not only hidden")

        window.date = try day("2025-10-01")
        let saved = try #require(await window.save(), "\(window.problem ?? "")")
        let stored = try #require(try await phone.receipt(saved.id))
        #expect(stored.paidFrom == nil && stored.date == "2025-10-01" && stored.totalValue == 12.5)
    }

    @Test(arguments: kinds)
    func aSourceOfTheSameDayStays(kind: CashMovement.Kind) async throws {
        let (phone, source) = try await setup(kind)
        let window = CashEntryModel(phone: phone, today: try day("2025-10-06"), language: .english)
        await window.load()
        window.amountText = "12.50"
        window.paidFrom = source
        window.date = try day("2025-10-02")
        #expect(window.paidFrom == source)
        let saved = try #require(await window.save(), "\(window.problem ?? "")")
        #expect(try await phone.receipt(saved.id)?.paidFrom == source)
    }

    @Test(arguments: kinds)
    func editingBeforeTheSourceGoesBackToAutomatic(kind: CashMovement.Kind) async throws {
        let (phone, source) = try await setup(kind)
        let entry = try await spent(from: source, in: phone)
        let window = CashEntryModel(editing: entry, phone: phone, language: .english)
        await window.load()
        #expect(window.paidFrom == source && !window.hasChanges)
        window.date = try day("2025-10-02")
        #expect(window.paidFrom == source, "the same day")
        window.date = try day("2025-10-01")
        #expect(window.paidFrom == nil && window.paidFromName == "Automatic")
        #expect(await window.save() != nil, "\(window.problem ?? "")")
        let stored = try #require(try await phone.receipt(entry.id))
        #expect(stored.paidFrom == nil && stored.date == "2025-10-01")
    }

    /// Without its list the window can't know the source's day.
    @Test(arguments: kinds)
    func aListThatDidNotLoadClearsNothing(kind: CashMovement.Kind) async throws {
        let (phone, source) = try await setup(kind)
        let edit = CashEntryModel(editing: try await spent(from: source, in: phone), phone: phone, language: .english)
        try #require(edit.sources == nil && edit.paidFrom == source)
        edit.date = try day("2025-10-01")
        #expect(edit.paidFrom == source)

        let add = CashEntryModel(phone: phone, today: try day("2025-10-06"), language: .english)
        add.paidFrom = source
        add.date = try day("2025-10-01")
        #expect(add.sources == nil && add.paidFrom == source)
    }

    /// The cash received was moved after what was paid from it: a new text leaves the choice alone, a new day doesn't.
    @Test func onlyTheEntrysOwnDayClearsASourceThatMovedLater() async throws {
        let (phone, source) = try await setup(.received)
        let entry = try await spent(from: source, in: phone)
        try await phone.updateCashEntry(source, with: CashEntryDraft(direction: .in, amount: 50, date: "2025-10-10",
                                                                     what: "Fictional gift"))
        try #require(try await phone.receipt(entry.id)?.paidFrom == source)

        let text = CashEntryModel(editing: entry, phone: phone, language: .english)
        await text.load()
        text.what = "Fictional fair"
        #expect(text.paidFrom == source)
        #expect(await text.save() != nil, "\(text.problem ?? "")")
        let renamed = try #require(try await phone.receipt(entry.id))
        #expect(renamed.shop == "Fictional fair" && renamed.paidFrom == source && renamed.date == "2025-10-06")

        let moved = CashEntryModel(editing: renamed, phone: phone, language: .english)
        await moved.load()
        moved.date = try day("2025-10-05")
        #expect(moved.paidFrom == nil)
        #expect(await moved.save() != nil, "\(moved.problem ?? "")")
        let stored = try #require(try await phone.receipt(entry.id))
        #expect(stored.paidFrom == nil && stored.date == "2025-10-05")
    }

    // MARK: helpers

    private func day(_ day: String) throws -> Date { try #require(ReceiptDay.date(day)) }

    /// A store with both sources, and the id of the one of this kind.
    private func setup(_ kind: CashMovement.Kind) async throws -> (PhoneBackend, String) {
        let phone = try await PhoneTest.backend(chosen: ["groceries", "cash", "eating-out", "salary"])
        _ = try await phone.importFiles([PhoneTest.vrBank([("02.10.2025", "Geldautomat Fiktivbank", "Bargeldauszahlung", -10_000)])])
        _ = try await phone.addCashEntry(CashEntryDraft(direction: .in, amount: 50, date: "2025-10-02", what: "Fictional gift"))
        let sources = try await phone.cashSources(onOrBefore: "2025-10-06")
        let source = try #require(sources.first { $0.kind == kind })
        try #require(source.date == "2025-10-02")
        return (phone, source.id)
    }

    private func spent(from source: String, in phone: PhoneBackend) async throws -> LedgerReceipt {
        let entry = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 12, date: "2025-10-06",
                                                                what: "Fictional stall", paidFrom: source))
        try #require(entry.paidFrom == source)
        return entry
    }
}

/// A receipt's date that hasn't come yet was read wrongly.
@MainActor
@Suite(.ownHomeCurrency)
struct FutureReceiptDateOutsideTests {
    /// At any hour of the day: it is the calendar day that counts.
    @Test(arguments: [0, 9, 23])
    func todaysReceiptKeepsItsDateAndTime(hour: Int) async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let check = ReceiptCheckModel(reading: reading("2025-10-27"), phone: phone, today: try now(hour), language: .english)
        await check.load()
        #expect(check.mark(.date) == .sure && check.note(.date) == nil)
        #expect(ReceiptDay.day(check.date) == "2025-10-27")
        #expect(await check.save() == .cash)
        let stored = try #require(try await phone.receipts().first)
        #expect(stored.date == "2025-10-27" && stored.time == "18:40")
    }

    @Test(arguments: [("2025-10-28", 0, true), ("2025-10-28", 9, false), ("2025-10-28", 23, true), ("2026-04-01", 9, true)])
    func aLaterDateCountsAsNotFound(read: String, hour: Int, sure: Bool) async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let check = ReceiptCheckModel(reading: reading(read, sure: sure), phone: phone, today: try now(hour), language: .english)
        await check.load()
        #expect(check.mark(.date) == .missing && check.fieldsToCheck.contains(.date) && !check.fieldsRead.contains(.date))
        #expect(check.note(.date) == "Not found on the receipt.")
        #expect(ReceiptDay.day(check.date) == "2025-10-27")
        #expect(check.shop == "MUSTERMARKT LINDE" && check.totalText == "27.65", "the rest stays as read")
        #expect(await check.save() == .cash)
        let stored = try #require(try await phone.receipts().first)
        #expect(stored.date == "2025-10-27" && stored.time == nil, "the time belonged to the date")
    }

    @Test func anEarlierDateIsAsBefore() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let check = ReceiptCheckModel(reading: reading("2025-10-02", sure: false), phone: phone, today: try now(9), language: .english)
        await check.load()
        #expect(check.mark(.date) == .unsure && ReceiptDay.day(check.date) == "2025-10-02")
        #expect(await check.save() == .cash)
        let stored = try #require(try await phone.receipts().first)
        #expect(stored.date == "2025-10-02" && stored.time == "18:40")
    }

    /// A date saved before stays, however far ahead it is.
    @Test func editingASavedReceiptChangesNoDate() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let draft = ReceiptDraft(date: "2041-03-04", time: "18:40", shop: "MUSTERMARKT LINDE", total: 27.65, currency: "EUR",
                                 method: .cash, category: "groceries", categorySource: .starter,
                                 rows: ["MUSTERMARKT LINDE", "SUMME EUR 27,65"], from: "text")
        let receipt = draft.receipt()
        try await phone.ledger.addReceipt(receipt)
        try await phone.refresh()

        let check = ReceiptCheckModel(editing: receipt, phone: phone, language: .english)
        await check.load()
        #expect(ReceiptDay.day(check.date) == "2041-03-04" && !check.hasChanges)
        #expect(check.fieldsToCheck.isEmpty && check.note(.date) == nil)
        check.shop = "Fictional Kiosk"
        #expect(await check.save() != nil, "\(check.problem ?? "")")
        let stored = try #require(try await phone.receipt(receipt.id))
        #expect(stored.shop == "Fictional Kiosk" && stored.date == "2041-03-04" && stored.time == "18:40")
    }

    // MARK: helpers

    private func now(_ hour: Int) throws -> Date {
        let day = try #require(ReceiptDay.date("2025-10-27"))
        return try #require(ReceiptDay.calendar.date(bySettingHour: hour, minute: 5, second: 0, of: day))
    }

    private func reading(_ date: String, sure: Bool = true) -> ReceiptReading {
        ReceiptReading(shop: "MUSTERMARKT LINDE", categoryId: "groceries", date: date, time: "18:40", total: 27.65, currency: "EUR",
                       method: .cash, language: "de", from: "text", rows: ["MUSTERMARKT LINDE", "SUMME EUR 27,65"],
                       sure: .init(shop: true, date: sure, total: true, method: true))
    }
}
