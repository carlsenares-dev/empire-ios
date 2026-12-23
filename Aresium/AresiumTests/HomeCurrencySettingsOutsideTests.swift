import Foundation
import Testing
@testable import Aresium

@MainActor @Suite(.ownHomeCurrency)
struct HomeCurrencySettingsOutsideTests {
    @Test func settingsRebuildTheWidgetReviewAndAccountListFromTheSamePayments() async throws {
        let pounds = try #require(HomeCurrency("GBP"))
        try await AppLanguage.$scoped.withValue(.english) {
            let storage = PhoneTest.storage()
            defer { try? FileManager.default.removeItem(at: storage.root) }
            let phone = try await PhoneTest.backend(storage: storage, chosen: ["groceries"])
            let euroFile = HomeCurrencyStatementTest.vr("violet.csv", [
                ("05", "Violet Paper Works", "Cards", "12,00", "EUR"),
            ], iban: "DE95000000000000000005")
            let poundFile = HomeCurrencyStatementTest.vr("bramble.csv", [
                ("08", "Bramble Pigments", "Paint", "37,50", "GBP"),
            ], iban: "DE45000000000000000006")
            _ = try await phone.importFiles([euroFile, poundFile])
            let accounts = try await phone.ledger.accounts()
            let euroAccount = try #require(accounts.first { $0.currency == "EUR" })
            let original = try await phone.export()

            let widgetDirectory = storage.root.appending(path: "widget")
            try FileManager.default.createDirectory(at: widgetDirectory, withIntermediateDirectories: true)
            let files = WidgetSnapshotStore(directory: widgetDirectory)
            var publications: [WidgetSnapshot?] = []
            let widget = WidgetSnapshotPublisher(store: files, gate: WidgetGate(allowsAmounts: true),
                                                 reloadTimelines: { publications.append(files.load()) })
            let store = DashboardStore(phone: phone, widgetPublisher: widget)
            let now = try #require(ReceiptDay.date("2025-11-02"))
            let center = FakeMessageCenter()
            let messages = AresiumMessages(defaults: PhoneTest.defaults(), center: center, now: { now })
            store.messages = messages
            messages.setContext(MessageContext(storeOpen: true, language: .english))
            messages.setStore(phone.ledger)
            messages.setEnabled(true)
            messages.recordImport(accounts: Set(accounts.map(\.id)), addedPayments: 2, at: now)
            await store.reload()
            await messages.idle()

            let euroReview = try #require(await center.requests().first { $0.url == AresiumURL.review("2025-10").url })
            #expect(euroReview.body.contains("12 € spent"))
            let euroSnapshot = try #require(files.load())
            #expect(euroSnapshot.expense == 12 && euroSnapshot.currency == nil)
            #expect(store.accountsTab(language: .english)?.without == nil)
            let euroName = try #require(store.accountsTab(language: .english)?.rows.first { $0.id == euroAccount.id }?.name)
            #expect(store.foreignCurrencyPayments(month: "2025-10").map(\.id) ==
                    original.payments.filter { $0.currency == "GBP" }.map(\.id))
            publications.removeAll()

            let settings = CurrencyChoiceModel(dashboard: store)
            await settings.load()
            settings.pick("GBP")
            let question = try #require(settings.question)
            #expect(question.old == .euro && question.new == pounds)
            let change = try #require(settings.confirm(question))
            await change.value
            await messages.idle()

            let shown = try #require(store.dashboard)
            #expect(shown.homeCurrency == pounds && shown.total.expense == 37.50)
            let poundSnapshot = try #require(files.load())
            #expect(poundSnapshot.currency == "GBP" && poundSnapshot.expense == 37.50)
            #expect(publications.first.map { $0 == nil } == true)
            #expect(publications.compactMap { $0 }.allSatisfy { $0.currency == "GBP" && $0.expense == 37.50 })
            let poundReview = try #require(await center.requests().first { $0.url == euroReview.url })
            #expect(poundReview.body.contains("£37.50 spent"))
            #expect(store.accountsTab(language: .english)?.without == "Without \(euroName): another currency")
            #expect(shown.otherCurrencyAccounts == [euroAccount.id])
            #expect(store.foreignCurrencyPayments(month: "2025-10").map(\.id) ==
                    original.payments.filter { $0.currency == "EUR" }.map(\.id))
            #expect(try await phone.export().payments == original.payments)

            settings.pick("EUR")
            let backQuestion = try #require(settings.question)
            let back = try #require(settings.confirm(backQuestion))
            await back.value
            await messages.idle()
            #expect(store.home == .euro && store.dashboard?.total.expense == 12)
            #expect(store.accountsTab(language: .english)?.without == nil)
            #expect(files.load() == euroSnapshot)
            #expect(await center.requests().first { $0.url == euroReview.url } == euroReview)
            #expect(try await phone.export() == original)
        }
    }

    @Test func aFailedCurrencyChangeDoesNotAnswerAWaitingFileAndASavedChangeReasks() async throws {
        let pounds = try #require(HomeCurrency("GBP"))
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let store = DashboardStore(phone: phone)
        let imports = HomeCurrencyStatementTest.imports(phone, dashboard: store)
        let first = HomeCurrencyStatementTest.vr("cord.csv", [
            ("05", "Juniper Cord", "Twine", "10,25", "EUR"),
        ])
        imports.debugImport([first])
        await imports.importAndWait()

        let open = HomeCurrencyStatementTest.vr("braid.csv", [
            ("06", "Bunting Braid", "Braid", "12,50", ""),
        ])
        imports.debugImport([open])
        await imports.importAndWait()
        let waiting = try #require(imports.currencyRequest)
        #expect(waiting.question.check.proposed == "EUR")
        let before = try await phone.export()

        let settings = CurrencyChoiceModel(dashboard: store)
        await settings.load()
        settings.pick("GBP")
        await phone.ledger.failNextSaveForTesting()
        let failedQuestion = try #require(settings.question)
        let failedChange = try #require(settings.confirm(failedQuestion))
        await failedChange.value
        #expect(settings.problem != nil)
        #expect(store.home == .euro && store.dashboard?.total.expense == 10.25)
        #expect(try await phone.export() == before)
        #expect(imports.currencyRequest?.question.check.proposed == "EUR")

        settings.pick("GBP")
        let savedQuestion = try #require(settings.question)
        let savedChange = try #require(settings.confirm(savedQuestion))
        await savedChange.value
        // The file compares when its window comes on screen.
        let window = FileCheckModel(asked: .currency(waiting), phone: phone, imports: imports)
        #expect(await window.appeared() == false)
        await imports.importAndWait()
        let refreshed = try #require(imports.currencyRequest)
        #expect(refreshed.attempt.id == waiting.attempt.id)
        #expect(refreshed.question.check.proposed == "GBP")
        #expect(try await phone.export().payments == before.payments)
        #expect(store.home == pounds && store.dashboard?.total.expense == 0)

        try await imports.confirmCurrency("CHF")
        let after = try await phone.export()
        #expect(after.homeCurrency == "GBP")
        #expect(after.payments.count == 2)
        #expect(after.payments.first { $0.currency == "CHF" }?.amountValue == -12.50)
        #expect(store.dashboard?.total.expense == 0)
    }

    @Test func aSecondChangeDuringPublicationWinsWhileAnImportIsWaitingToRead() async throws {
        let pounds = try #require(HomeCurrency("GBP"))
        let yen = try #require(HomeCurrency("JPY"))
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        let store = DashboardStore(phone: phone)
        let imports = HomeCurrencyStatementTest.imports(phone, dashboard: store)
        let initial = HomeCurrencyStatementTest.vr("lace.csv", [
            ("02", "Flax Lace", "Lace", "14,25", "EUR"),
        ])
        _ = try await phone.importFiles([initial])
        await store.reload()

        let read = TestSignal(), releaseRead = TestSignal()
        let work = PhoneWork(phone)
        work.intercept[.importFiles] = { read.send(); await releaseRead.wait() }
        let queued = HomeCurrencyStatementTest.vr("sandpaper.csv", [
            ("03", "Alder Emery", "Sandpaper", "150", "JPY"),
        ])
        imports.debugImport([queued])
        let importing = Task { await imports.importAndWait() }
        await read.wait()

        let publishing = TestSignal(), releasePublish = TestSignal()
        store.beforePublish = { candidate in
            if candidate.homeCurrency.code == "GBP" {
                publishing.send()
                await releasePublish.wait()
            }
        }
        let first = Task { try await store.changeHome(to: pounds) }
        await publishing.wait()
        let secondStarted = TestSignal()
        let second = Task {
            secondStarted.send()
            try await store.changeHome(to: yen)
        }
        await secondStarted.wait()
        releasePublish.send()
        _ = await first.result
        try await second.value
        store.beforePublish = nil
        releaseRead.send()
        await importing.value
        await imports.importAndWait()

        #expect(store.home == yen && store.dashboard?.total.expense == 150)
        let after = try await phone.export()
        #expect(after.homeCurrency == "JPY")
        #expect(after.payments.first { $0.currency == "EUR" }?.amountValue == -14.25)
        #expect(after.payments.first { $0.currency == "JPY" }?.amountValue == -150)
        #expect(after.payments.count == 2)
        #expect(imports.layoutQueue.isEmpty)
    }
}
