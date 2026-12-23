import Foundation
import Testing
@testable import Aresium

@MainActor
@Suite(.serialized)
struct HomeCurrencyCountingOutsideTests {
    private typealias Fixtures = HomeCurrencyTestData

    @Test func yenOverlapCountsOnceAndForeignAmountsKeepTheirPrecision() async throws {
        try await HomeProposal.$region.withValue(Locale.Region("JP")) {
            try await HomeCurrency.$screen.withValue(.init()) {
                let phone = try await PhoneCountingTests.backend()
                let first = UUID(), second = UUID()
                let train = Fixtures.row("train", "-1250", "JPY")
                let ceramic = Fixtures.row("ceramic", "-1.231", "KWD", text: "Orchard ceramics")
                let imported = try await Fixtures.add([
                    train,
                    Fixtures.row("income", "4000", "JPY", day: "2025-10-06"),
                    Fixtures.row("euro-book", "-13.25", "EUR"),
                    ceramic
                ], to: phone, as: "first.csv", id: first)
                #expect(imported.firstHome?.code == "JPY")
                let overlap = try await Fixtures.add([
                    train,
                    Fixtures.row("tea", "-250", "JPY", day: "2025-10-05"),
                    Fixtures.row("pottery", "-1.234", "KWD", text: "Orchard ceramics")
                ], to: phone, as: "overlap.csv", id: second, order: 2)
                #expect(overlap.already == 1 && overlap.added == 2 && overlap.marked == 0)
                let store = DashboardStore(phone: phone)
                await store.reload()
                #expect(store.dashboard?.homeCurrency.code == "JPY" && HomeCurrency.current.code == "JPY")
                #expect(store.dashboard?.total.expense == 1500 && store.dashboard?.total.income == 4000)
                #expect(store.dashboard?.accounts?.months["2025-10"]?.bookedChangeCents == 250_000)
                let foreignAmounts = store.foreignCurrency(month: "2025-10")?.sums.map { $0.text(language: .english) }
                #expect(Set(foreignAmounts ?? []) == ["EUR\u{a0}13.25", "KWD\u{a0}2.465"])
                let backup = try await phone.export()
                let foreign = backup.payments.filter { $0.currency == "KWD" }
                #expect(Set(foreign.map(\.amount)) == ["-1.231", "-1.234"])
                #expect(foreign.allSatisfy { $0.paysBack?.isEmpty != false && $0.homeAtImport == "JPY" })
                #expect(try await phone.ledger.importMarks().isEmpty)

                try await store.changeHome(to: .euro)
                #expect(store.dashboard?.total.expense == 13.25 && store.dashboard?.total.income == 0)
                try await store.changeHome(to: Fixtures.currency("JPY"))
                #expect(store.dashboard?.total.expense == 1500 && store.dashboard?.total.income == 4000)
                #expect(try await phone.export() == backup)

                try await phone.deleteImport(first, plan: phone.deletionPlan(first))
                #expect(store.dashboard?.total.expense == 1500 && store.dashboard?.total.income == 0)
                #expect(try await phone.ledger.payments().filter { $0.currency == "KWD" }.map(\.amount) == ["-1.234"])
                #expect(try await phone.ledger.payments().first { $0.externalId == train.externalId }?.importIDs == [second])
            }
        }
    }

    @Test(arguments: [false, true])
    func interruptedCurrencyChangeClearsNumbersAndDiscardsAnOlderReload(cancel: Bool) async throws {
        try await HomeCurrency.$screen.withValue(.init()) {
            let phone = try await PhoneCountingTests.backend()
            _ = try await Fixtures.add([
                Fixtures.row("euro-books", "-17.00", "EUR"),
                Fixtures.row("pound-train", "-46.00", "GBP")
            ], to: phone, as: "travel.csv", home: .euro)

            let temporary = WidgetSnapshotPublisher.temporary()
            var widgetPublications: [(currency: String, expense: Double?)] = []
            let publisher = WidgetSnapshotPublisher(store: temporary.store, gate: temporary.gate, reloadTimelines: {
                widgetPublications.append((HomeCurrency.current.code, temporary.store.load()?.expense))
            })
            let store = DashboardStore(phone: phone, widgetPublisher: publisher)
            let center = FakeMessageCenter()
            let now = try #require(ReceiptDay.date("2025-11-02"))
            let defaults = PhoneTest.defaults()
            let history = MessageHistory(accountImports: [Fixtures.account.id: now])
            defaults.set(try JSONEncoder().encode(history), forKey: AresiumMessages.historyKey)
            let messages = AresiumMessages(defaults: defaults, center: center,
                                           now: { now }, calendar: { ReceiptDay.calendar })
            messages.setContext(MessageContext(storeOpen: true, language: .english))
            messages.setStore(phone.ledger)
            messages.setPreferences(MessagePreferences(enabled: true, interval: .fortnight))
            store.messages = messages
            let reviewID = "aresium.review.2025-10"

            await store.reload()
            await messages.idle()
            #expect(store.dashboard?.total.expense == 17 && HomeCurrency.current.code == "EUR")
            #expect(temporary.store.load()?.expense == 17)
            let review = try #require(await center.requests().first { $0.identifier == reviewID })
            #expect(review.body.contains("17 €"))

            let oldReady = TestSignal(), releaseOld = TestSignal()
            let newReady = TestSignal(), releaseNew = TestSignal()
            defer {
                releaseOld.send()
                releaseNew.send()
            }
            var heldOld = false
            var heldNew = false
            store.beforePublish = { candidate in
                if candidate.homeCurrency == .euro {
                    heldOld = true
                    oldReady.send()
                    await releaseOld.wait()
                } else if cancel {
                    heldNew = true
                    newReady.send()
                    await releaseNew.wait()
                }
            }
            let old = Task {
                defer { oldReady.send() }
                await store.reload()
            }
            await oldReady.wait()
            #expect(heldOld)
            widgetPublications.removeAll()
            let gbp = try Fixtures.currency("GBP")
            if cancel {
                let change = Task {
                    defer { newReady.send() }
                    try await store.changeHome(to: gbp)
                }
                await newReady.wait()
                #expect(heldNew)
                #expect(store.dashboard == nil && temporary.store.load() == nil)
                change.cancel()
                releaseNew.send()
                try await change.value
            } else {
                phone.beforeWork = { work in
                    if work == .dashboard { throw PhoneWork.Failure() }
                }
                try await store.changeHome(to: gbp)
                phone.beforeWork = nil
            }
            releaseOld.send()
            await old.value
            store.beforePublish = nil
            await messages.idle()

            #expect(try await phone.ledger.homeCurrency() == gbp)
            #expect(HomeCurrency.current == gbp)
            #expect(store.error != nil)
            #expect(store.dashboard == nil && temporary.store.load() == nil)
            #expect(widgetPublications.allSatisfy { $0.expense == nil })
            #expect(await center.requests().allSatisfy { $0.identifier != reviewID })

            await store.reload()
            #expect(store.dashboard?.homeCurrency == gbp && store.dashboard?.total.expense == 46)
            #expect(HomeCurrency.current == gbp && temporary.store.load()?.expense == 46)
            #expect(widgetPublications.last?.currency == "GBP" && widgetPublications.last?.expense == 46)
        }
    }
}
