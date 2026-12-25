import Foundation
import SwiftData
import Testing
@testable import Aresium

extension PhoneLedger {
    /// What the engine would get of balances and their gaps in this currency.
    func balancesForTest(in home: HomeCurrency) throws -> EnginePhoneLedger {
        let stored = try allStoredPayments(), admission = PaymentAdmission(try importRecords())
        return try enginePhoneLedger(counted: countedPayments(in: stored, admission: admission), stored: stored,
                                     accounts: accounts(), admission: admission, home: home)
    }

    func insertImportForTest(_ record: LedgerImport) throws {
        modelContext.insert(StoredImport(record))
        try saveChanges()
    }

    func insertGapForTest(_ gap: DeletionGap) throws {
        modelContext.insert(StoredDeletionGap(gap))
        try saveChanges()
    }
}

/// What a store counts in its home currency, and what becomes of every other one.
@MainActor
@Suite(.serialized)
struct HomeCurrencyCountingTests {
    private typealias T = HomeTest
    private static let francs = HomeCurrency("CHF")!, yen = HomeCurrency("JPY")!

    private func store(_ rows: [BankTxn], home: HomeCurrency, problems: [StatementProblem]? = nil) async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
        _ = try await phone.ledger.add(T.file(rows, problems: problems), account: T.account, fileName: "fictional.csv", home: home)
        for payment in try await phone.ledger.payments() where payment.amountValue < 0 {
            try await phone.ledger.setCategory(payment.id, category: "groceries", source: .single)
        }
        try await phone.refresh()
        return phone
    }

    private func id(_ externalId: String, in phone: PhoneBackend) async throws -> String {
        try #require(try await phone.ledger.payments().first { $0.externalId == externalId }?.id, "no payment \(externalId)")
    }

    private func type(_ balance: TypedBalance, in phone: PhoneBackend) async throws {
        let token = await phone.ledger.batchObserver().token
        #expect(try await phone.ledger.setTypedBalance(balance, accountID: T.account.id, today: "2025-10-30", matching: token),
                "the balance was not saved")
    }

    /// The codes a dashboard lists as not counted, by the bank's own id.
    private func foreign(_ dashboard: Dashboard, in phone: PhoneBackend) async throws -> [String: String] {
        let ids = Dictionary(uniqueKeysWithValues: try await phone.ledger.payments().map { ($0.id, $0.externalId) })
        return Dictionary(uniqueKeysWithValues: dashboard.transactions.compactMap { row in
            row.uncountedCurrency.map { (ids[row.id] ?? row.id, $0.code) }
        })
    }

    // MARK: totals

    @Test func aBankFileInPoundsCountsInPounds() async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend(chosen: ["groceries"])
            _ = try await phone.importFiles([ImportFile(name: "pounds.csv", data: Data("""
                IBAN Auftragskonto;Buchungstag;Valutadatum;Name Zahlungsbeteiligter;Buchungstext;Verwendungszweck;Betrag;Währung;Soll/Haben;Saldo nach Buchung
                DE68000000000000000006;01.10.2025;01.10.2025;Fictional Works;Transfer;Refund;100,00;GBP;H;
                DE68000000000000000006;03.10.2025;03.10.2025;NIMBO Supermarkt GmbH;Kartenzahlung;NIMBO;20,00;GBP;S;

                """.utf8))])
            #expect(try await phone.ledger.settingsForTest() == ["GBP"], "the first file decides")
            let dashboard = try await phone.dashboard()
            #expect(dashboard.homeCurrency == T.pounds)
            #expect(dashboard.total.expense == 20 && dashboard.total.income == 100,
                    "spent \(dashboard.total.expense), received \(dashboard.total.income)")
            #expect(try await foreign(dashboard, in: phone).isEmpty)
        }
    }

    @Test func otherCurrenciesAreListedAndInNoTotal() async throws {
        try await T.open {
            let phone = try await store([T.row("pounds"), T.row("income", name: "Fictional Works", amount: "100.00"),
                                         T.row("euros", "EUR", amount: "-30.00"), T.row("francs", "CHF", amount: "-40.00"),
                                         T.row("dinars", "BHD", amount: "-12.345")], home: T.pounds)
            try await type(TypedBalance(day: "2025-10-30", cents: 100_000, currency: "GBP"), in: phone)
            let store = DashboardStore(phone: phone, showsCurrency: false)
            await store.reload()
            let dashboard = try #require(store.dashboard, "\(store.error ?? "no error")")
            #expect(dashboard.homeCurrency == T.pounds)
            #expect(dashboard.total.expense == 20 && dashboard.total.income == 100,
                    "spent \(dashboard.total.expense), received \(dashboard.total.income)")
            #expect(dashboard.total.categories.first { $0.name == "Groceries" }?.total == 20, "\(dashboard.total.categories)")
            #expect(try await foreign(dashboard, in: phone) == ["euros": "EUR", "francs": "CHF", "dinars": "BHD"])
            #expect(store.foreignCurrency(month: "2025-10")?.sums.map(\.code) == ["BHD", "CHF", "EUR"])
            #expect(store.foreignCurrency(month: "2025-10")?.sums.first?.amount == Decimal(string: "-12.345"),
                    "a third decimal stays")
            let latest = try #require(dashboard.accounts?.latest)
            #expect(latest.totalCents == 100_000 && latest.rows.first?.source == "typed", "\(latest)")
            #expect(latest.rows.first?.changeCents == 8_000, "only the pounds changed the account: \(latest)")
            #expect(dashboard.typedBalanceAccounts == [T.account.id])
            // The same store in euros.
            #expect(try await phone.setHomeCurrency(.euro))
            let euros = try await phone.dashboard()
            #expect(euros.homeCurrency == .euro && euros.total.expense == 30 && euros.total.income == 0,
                    "spent \(euros.total.expense), received \(euros.total.income)")
            #expect(try await foreign(euros, in: phone)
                    == ["pounds": "GBP", "income": "GBP", "francs": "CHF", "dinars": "BHD"])
            #expect(euros.typedBalanceAccounts.isEmpty && euros.accounts?.latest.totalCents == nil, "a balance typed in pounds")
        }
    }

    @Test func aCurrencyWithoutDecimalsIsAddedUpInHundredths() async throws {
        try await T.open("JP") {
            let phone = try await store([T.row("yen", "JPY", amount: "-1500"), T.row("euros", "EUR", amount: "-30.00")], home: Self.yen)
            try await type(TypedBalance(day: "2025-10-30", cents: 850_000, currency: "JPY"), in: phone)
            let dashboard = try await phone.dashboard()
            #expect(dashboard.homeCurrency == Self.yen && dashboard.total.expense == 1500, "spent \(dashboard.total.expense)")
            let latest = try #require(dashboard.accounts?.latest)
            #expect(latest.totalCents == 850_000 && latest.rows.first?.changeCents == -150_000, "\(latest)")
            #expect(Money.precise(dashboard.total.expense, currency: Self.yen, language: .english) == "¥1,500")
        }
    }

    // MARK: how a stored code is read

    @Test func aBlankCodeIsTheEuroUnderEveryHome() async throws {
        try await T.open {
            let phone = try await store([T.row("pounds")], home: T.pounds)
            _ = try await phone.ledger.add(T.file([T.row("blank", "", name: "Fictional Kiosk", day: "2025-10-12", amount: "-5.00")]),
                                           account: T.account, fileName: "blank.csv")
            let pounds = try await phone.dashboard()
            #expect(try await foreign(pounds, in: phone) == ["blank": "EUR"], "the engine alone would take it for pounds")
            #expect(pounds.total.expense == 20, "spent \(pounds.total.expense)")
            #expect(try await phone.setHomeCurrency(.euro))
            let euros = try await phone.dashboard()
            #expect(try await foreign(euros, in: phone) == ["pounds": "GBP"])
            #expect(euros.total.expense == 5, "spent \(euros.total.expense)")
            #expect(try await phone.payment(id("blank", in: phone))?.currency == "", "what is stored stays")

            // Deleting its import leaves a gap a backup can hold.
            let file = try #require(try await phone.ledger.importRecords().first { $0.fileName == "blank.csv" })
            try await phone.deleteImport(file.id, plan: phone.deletionPlan(file.id))
            let gap = DeletionGap(account: T.account.id, currency: "EUR", firstDay: "2025-10-12", lastDay: "2025-10-12")
            #expect(try await phone.ledger.deletionGaps() == [gap])
            let backup = try LedgerExport.decode(try await phone.export().encoded())
            try backup.validate(catalog: #require(phone.catalog))
            #expect(backup.deletionGaps == [gap])
        }
    }

    @Test func spacesAndSmallLettersDoNotMakeAnotherCurrency() async throws {
        try await T.open {
            let phone = try await store([T.row("pounds")], home: T.pounds)
            let supplier = try #require(try await phone.ledger.importRecords().first?.id)
            let key = LedgerPayment.key(account: T.account.id, source: "bank", externalId: "odd")
            let odd = LedgerPayment(id: "odd", account: T.account.id, source: "bank", externalId: "odd", bookingDate: "2025-10-12",
                                    amount: "-7.00", currency: " gbp ", text: "Fictional purchase", category: "groceries",
                                    categorySource: .single, extraCategories: [], sequence: 9, importIDs: [supplier],
                                    keyImports: [key: [supplier]],
                                    balanceEvidence: [ImportBalanceEvidence(cents: 4_200, suppliers: [supplier])])
            try await phone.ledger.insertPaymentForTest(odd)
            try await phone.ledger.insertGapForTest(DeletionGap(account: T.account.id, currency: " gbp ", firstDay: "2025-09-01",
                                                                lastDay: "2025-09-02"))
            let sent = try await phone.ledger.balancesForTest(in: T.pounds)
            #expect(sent.balanceObservations.map(\.paymentId) == ["odd"] && sent.balanceObservations.map(\.cents) == [4_200],
                    "\(sent.balanceObservations)")
            #expect(sent.balanceBreaks.map(\.firstDay) == ["2025-09-01"], "\(sent.balanceBreaks)")
            let none = try await phone.ledger.balancesForTest(in: .euro)
            #expect(none.balanceObservations.isEmpty && none.balanceBreaks.isEmpty, "\(none)")
            let dashboard = try await phone.dashboard()
            #expect(dashboard.total.expense == 27, "spent \(dashboard.total.expense)")
            #expect(dashboard.accounts?.latest.totalCents == 4_200, "\(String(describing: dashboard.accounts?.latest))")
            #expect(try await phone.payment("odd")?.currency == " gbp ", "what is stored stays")
            #expect(try await phone.ledger.deletionGaps().map(\.currency) == [" gbp "], "what is stored stays")
        }
    }

    // MARK: balances

    @Test func onlyTheHomeCurrencysBalancesReachTheEngine() async throws {
        try await T.open {
            let phone = try await store([T.row("pounds")], home: T.pounds, problems: [
                StatementProblem(reason: "balance", firstDay: "2025-10-03", lastDay: "2025-10-04", currencies: ["GBP"]),
                StatementProblem(reason: "balance", firstDay: "2025-10-07", lastDay: "2025-10-08", currencies: ["CHF"])
            ])
            // A record from before other currencies were read has only its two days.
            try await phone.ledger.insertImportForTest(LedgerImport(id: UUID(), account: T.account.id, fileName: "older.xml",
                importedAt: .distantPast, earlier: false, newCount: 0, alreadyCount: 0, markedCount: 0,
                balanceBreakFirstDay: "2025-10-05", balanceBreakLastDay: "2025-10-06"))
            for (code, day) in [("GBP", "2025-09-01"), ("EUR", "2025-09-02"), ("CHF", "2025-09-03")] {
                try await phone.ledger.insertGapForTest(DeletionGap(account: T.account.id, currency: code, firstDay: day, lastDay: day))
            }
            try await type(TypedBalance(day: "2025-10-30", cents: 5_000, currency: "GBP"), in: phone)
            func days(_ home: HomeCurrency) async throws -> [EnginePhoneLedger.Break.Reason: [String]] {
                Dictionary(grouping: try await phone.ledger.balancesForTest(in: home).balanceBreaks, by: \.reason)
                    .mapValues { $0.map(\.firstDay).sorted() }
            }
            #expect(try await days(T.pounds) == [.deletedBooking: ["2025-09-01"], .unreliableStatement: ["2025-10-03"]])
            #expect(try await days(Self.francs) == [.deletedBooking: ["2025-09-03"], .unreliableStatement: ["2025-10-07"]])
            #expect(try await days(.euro) == [.deletedBooking: ["2025-09-02"], .unreliableStatement: ["2025-10-03", "2025-10-05"]],
                    "in euros a record's two days, whatever currencies its problems name, as before; the older record's nowhere else")
            #expect(try await phone.ledger.balancesForTest(in: T.pounds).accounts.map(\.typedBalance?.cents) == [5_000])
            for home in [HomeCurrency.euro, Self.francs] {
                #expect(try await phone.ledger.balancesForTest(in: home).accounts.allSatisfy { $0.typedBalance == nil }, "\(home.code)")
            }
        }
    }

    // MARK: receipts

    @Test(arguments: [(nil, "EUR"), ("EUR", "EUR"), ("GBP", "GBP")] as [(String?, String)])
    func anAmountTypedForCashAbroadCountsInItsOwnCurrencyOnly(typedIn: String?, counts: String) async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend()
            let receipt = LedgerReceipt(id: "francs", date: T.day, time: nil, shop: "Fictional kiosk", total: "12.50", currency: "CHF",
                                        euroAmount: "11.20", method: .cash, category: nil, categorySource: .none, rows: [],
                                        from: "text", paymentID: nil, created: .distantPast, homeAmountCurrency: typedIn)
            try await phone.ledger.addReceipt(receipt)
            for home in [HomeCurrency.euro, T.pounds] {
                _ = try await phone.setHomeCurrency(home)
                let expected = home.code == counts ? 11.2 : nil
                #expect(receipt.homeAmount(in: home) == expected, "in \(home.code)")
                let source = PhoneDashboard.source(receipt, named: [:], home: home)
                #expect(source.total == expected ?? 12.5 && source.currency == (expected == nil ? "CHF" : home.code), "\(source)")
                let dashboard = try await phone.dashboard()
                #expect(dashboard.total.expense == expected ?? 0, "in \(home.code): \(dashboard.total.expense)")
            }
            _ = try await phone.setHomeCurrency(Self.francs)
            #expect(receipt.homeAmount(in: Self.francs) == 12.5 && receipt.isIn(Self.francs))
            #expect(try await phone.dashboard().total.expense == 12.5, "its own total once francs are the home currency")
        }
    }

    @Test func cashReceivedAbroadShowsWhatIsLeftOfIt() async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend()
            let received = LedgerReceipt(id: "francs", date: T.day, time: nil, shop: "Fictional Friend", total: "100.00",
                                         currency: "CHF", euroAmount: "90.00", method: .cash, category: nil, categorySource: .none,
                                         rows: [], from: "text", paymentID: nil, created: .distantPast, direction: .in, kind: .manual)
            try await phone.ledger.addReceipt(received)
            _ = try await phone.setHomeCurrency(.euro)
            func left() async throws -> String {
                let dashboard = try await phone.dashboard()
                return ReceiptPageWording.left(received, movement: dashboard.cash?.movements.first { $0.id == received.id },
                                               home: dashboard.homeCurrency, language: .english)
            }
            #expect(try await left() == "€90.00", "the euros typed for it")
            try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 30, date: "2025-10-12", what: "Fictional kiosk",
                                                        paidFrom: received.id))
            #expect(try await left() == "€60.00")
            // Not counted in pounds: it has no movement there.
            _ = try await phone.setHomeCurrency(T.pounds)
            #expect(try await left() == "CHF\u{a0}100.00")
        }
    }

    /// Once the home currency is another one, the app no longer knows what spending in the old one took from the cash.
    @Test func cashReceivedAbroadSaysNothingIsLeftOnceSomeWasSpent() async throws {
        try await T.open {
            let phone = try await PhoneCountingTests.backend()
            _ = try await phone.setHomeCurrency(.euro)
            let received = try await phone.addCashEntry(CashEntryDraft(direction: .in, amount: 50, date: T.day, what: "Fictional Friend",
                                                                       currency: "EUR"))
            @MainActor func page() async -> ReceiptPageModel {
                let page = ReceiptPageModel(id: received.id, phone: phone) {}
                await page.load()
                return page
            }
            _ = try await phone.setHomeCurrency(T.pounds)
            #expect(await page().knowsWhatIsLeft, "nothing was spent")
            _ = try await phone.setHomeCurrency(.euro)
            _ = try await phone.addCashEntry(CashEntryDraft(direction: .out, amount: 30, date: "2025-10-12", what: "Fictional kiosk",
                                                            currency: "EUR"))
            let atHome = await page()
            #expect(atHome.knowsWhatIsLeft && atHome.movement?.left == 20)
            _ = try await phone.setHomeCurrency(T.pounds)
            #expect(await !page().knowsWhatIsLeft)
        }
    }

    // MARK: old categories

    @concurrent private nonisolated static func openHere(_ storage: PhoneStorage) async throws -> PhoneLedger { try storage.open() }

    @Test func anOldStoresCategoriesGetTheirSidesInEuros() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        try await Task.detached {
            try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
            let schema = Schema(versionedSchema: LedgerSchemaV5.self)
            let config = ModelConfiguration("Aresium", schema: schema, url: storage.storeURL, cloudKitDatabase: .none)
            let context = ModelContext(try ModelContainer(for: schema, configurations: config))
            context.insert(LedgerSchemaV5.Account(id: "bank:fictional", name: "Fictional bank", iban: nil, bank: nil, currency: "EUR"))
            context.insert(LedgerSchemaV5.Chosen(id: "custom-example", customName: "Fictional club", order: 0))
            context.insert(LedgerSchemaV5.Payment(LedgerPayment(id: "in", account: "bank:fictional", source: "bank",
                externalId: "in", bookingDate: "2025-10-05", amount: "20", currency: "EUR", text: "Fictional payment",
                category: "custom-example", categorySource: .manual, extraCategories: [], sequence: 0)))
            try context.save()
        }.value
        try await T.open {
            // Opened in this task, where pounds are proposed.
            let ledger = try await Self.openHere(storage)
            #expect(try await ledger.chosen().map(\.side) == ["income"], "counted in pounds it would have been spending")
            #expect(try await ledger.settingsForTest() == ["EUR"])
        }
    }

    @Test func anOldBackupsCategoriesGetTheirSidesInEuros() async throws {
        let source = try await PhoneCountingTests.backend()
        let club = try await source.addCustom(named: "Fictional club", side: .income)
        _ = try await source.ledger.add(T.file([T.row("in", "EUR", amount: "20.00")]), account: T.account, fileName: "a.csv")
        try await source.ledger.setCategory(id("in", in: source), category: club, source: .manual)
        var old = try await source.export().beforeImportHistory(schema: 4)
        old.categories = old.categories.map { ChosenCategory(id: $0.id, name: $0.name, order: $0.order, look: $0.look) }
        #expect(old.categories.first { $0.id == club }?.side == nil)
        try await T.open {
            let phone = try await PhoneCountingTests.backend(engine: source.engine)
            try await phone.restore(old.encoded())
            #expect(try await phone.ledger.chosen().first { $0.id == club }?.side == "income",
                    "counted in pounds it would have been spending")
            #expect(try await phone.ledger.settingsForTest() == ["EUR"])
        }
    }

    // MARK: money paid back

    /// PayPal turns every purchase into euros: one in dollars and one in pounds wholly, one in pounds whose euros are
    /// booked only after today.
    private static let paypal = ImportFile(name: "fictional-paypal.csv", data: Data("""
        Datum,Name,Typ,Status,Währung,Brutto,Netto,Transaktionscode,Zugehöriger Transaktionscode,Auswirkung auf Guthaben
        03.10.2025,Fictional US Shop,Website-Zahlung,Abgeschlossen,USD,"-10,00","-10,00",FICT-USD,,Soll
        03.10.2025,,Allgemeine Währungsumrechnung,Abgeschlossen,USD,"10,00","10,00",FICT-USD-1,FICT-USD,Haben
        03.10.2025,,Allgemeine Währungsumrechnung,Abgeschlossen,EUR,"-9,20","-9,20",FICT-USD-2,FICT-USD,Soll
        04.10.2025,Fictional Isle Shop,Website-Zahlung,Abgeschlossen,GBP,"-8,00","-8,00",FICT-GBP,,Soll
        04.10.2025,,Allgemeine Währungsumrechnung,Abgeschlossen,GBP,"8,00","8,00",FICT-GBP-1,FICT-GBP,Haben
        04.10.2025,,Allgemeine Währungsumrechnung,Abgeschlossen,EUR,"-9,30","-9,30",FICT-GBP-2,FICT-GBP,Soll
        29.10.2025,Fictional Late Shop,Website-Zahlung,Abgeschlossen,GBP,"-7,00","-7,00",FICT-SPLIT,,Soll
        29.10.2025,,Allgemeine Währungsumrechnung,Abgeschlossen,GBP,"7,00","7,00",FICT-SPLIT-1,FICT-SPLIT,Haben
        02.11.2025,,Allgemeine Währungsumrechnung,Abgeschlossen,EUR,"-8,10","-8,10",FICT-SPLIT-2,FICT-SPLIT,Soll

        """.utf8))

    @Test func aPaybackNeedsTwoPaymentsStoredAndCountedInTheHomeCurrency() async throws {
        try await T.open {
            let phone = try await store([T.row("out"), T.row("in", name: "Fictional Friend", day: "2025-10-12", amount: "10.00"),
                                         T.row("euros", "EUR", amount: "-30.00"),
                                         T.row("euros in", "EUR", name: "Fictional Friend", day: "2025-10-13", amount: "15.00")],
                                        home: T.pounds)
            _ = try await phone.importConfirmed([Self.paypal], in: "GBP")
            let names = Dictionary(uniqueKeysWithValues: try await phone.ledger.payments().map { ($0.id, $0.externalId) })
            func offered() async throws -> [String] {
                try await phone.paybackCandidates().compactMap { names[$0.transaction.id] }.sorted()
            }
            let pounds = try await phone.dashboard()
            #expect(pounds.splitPaypalPurchaseIds.compactMap { names[$0] } == ["FICT-SPLIT"], "\(pounds.splitPaypalPurchaseIds)")
            let listed = try await foreign(pounds, in: phone)
            #expect(listed["FICT-USD"] == "EUR" && listed["FICT-GBP"] == "EUR" && listed["FICT-SPLIT"] == nil, "\(listed)")
            #expect(try await offered() == ["in", "out"], "no purchase converted to euros, whole or in part")

            // The same in a group, with what it leaves out.
            let outs = Set(names.filter { ["out", "euros", "FICT-USD", "FICT-GBP", "FICT-SPLIT"].contains($0.value) }.keys)
            let group = try #require(try await phone.paybackGroup(ids: outs))
            #expect(group.payments.compactMap { names[$0.transaction.id] } == ["out"] && group.totalRest == 20, "\(group)")
            #expect(group.skipped.otherCurrencies == 4, "\(group.skipped)")

            let out = try await id("out", in: phone), back = try await id("in", in: phone)
            let split = try await id("FICT-SPLIT", in: phone)
            await #expect(throws: PaybackError.self) { try await phone.setPayback(from: back, to: split, amount: 5) }
            _ = try await phone.setPayback(from: back, to: out, amount: 5)
            let linked = try await phone.dashboard()
            #expect(linked.total.expense == pounds.total.expense - 5 && linked.total.income == pounds.total.income - 5,
                    "spent \(linked.total.expense), received \(linked.total.income)")

            #expect(try await phone.setHomeCurrency(.euro))
            #expect(try await phone.dashboard().splitPaypalPurchaseIds.isEmpty, "said only under another home than the euro")
            #expect(try await offered() == ["euros", "euros in"], "in euros what is stored in euros, as before")
        }
    }

    @Test func aLinkInAnotherCurrencyStaysAndCountsForNothing() async throws {
        try await T.open {
            let phone = try await store([T.row("out"), T.row("in", name: "Fictional Friend", day: "2025-10-12", amount: "10.00"),
                                         T.row("euros", "EUR", amount: "-30.00")], home: T.pounds)
            let out = try await id("out", in: phone), back = try await id("in", in: phone)
            _ = try await phone.setPayback(from: back, to: out, amount: 5)
            let active = try await phone.transactionDetail(id: out)
            #expect(active.paidBackBy?.map(\.currency) == ["GBP"] && active.paidBackBy?.first?.dormant != true, "\(active.paidBackBy ?? [])")

            #expect(try await phone.setHomeCurrency(.euro))
            let dashboard = try await phone.dashboard()
            #expect(dashboard.total.expense == 30 && dashboard.total.income == 0,
                    "spent \(dashboard.total.expense), received \(dashboard.total.income)")
            for (payment, other) in [(out, back), (back, out)] {
                let detail = try await phone.transactionDetail(id: payment)
                let link = try #require((detail.amount < 0 ? detail.paidBackBy : detail.paysBack)?.first)
                #expect(link.payment == other && link.currency == "GBP" && link.dormant == true, "\(link)")
                #expect(PaybackWording.linkedAmount(link, home: .euro, language: .english) == "GBP\u{a0}5.00")
                let content = PaybackSectionContent(detail: detail, state: try await phone.paybackState(for: payment),
                                                    home: .euro, language: .english)
                #expect(content.links == [link] && content.summary == nil && content.action == nil, "\(content)")
            }
            #expect(try await phone.paybackCandidates().map(\.transaction.amount) == [-30], "neither end is offered")
            let backup = try LedgerExport.decode(try await phone.export().encoded())
            try backup.validate(catalog: #require(phone.catalog))
            #expect(backup.payments.first { $0.id == back }?.paysBack == [LedgerPayback(payment: out, amount: "5.00")])
        }
    }

    /// Two bookings in pounds whose euros come with a later file: from then on the engine has both in euros.
    @Test func aLinkInPoundsCountsForNothingWhenPayPalTurnsBothIntoEuros() async throws {
        func file(_ name: String, _ rows: String) -> ImportFile {
            ImportFile(name: name, data: Data(("""
                Datum,Name,Typ,Status,Währung,Brutto,Netto,Transaktionscode,Zugehöriger Transaktionscode,Auswirkung auf Guthaben
                \(rows)

                """).utf8))
        }
        try await T.open {
            let phone = try await PhoneCountingTests.backend()
            _ = try await phone.importConfirmed([file("one.csv", """
                03.10.2025,Fictional Isle Shop,Website-Zahlung,Abgeschlossen,GBP,"-20,00","-20,00",FICT-OUT,,Soll
                03.10.2025,,Allgemeine Währungsumrechnung,Abgeschlossen,GBP,"20,00","20,00",FICT-OUT-1,FICT-OUT,Haben
                04.10.2025,Fictional Friend,Zahlung,Abgeschlossen,GBP,"20,00","20,00",FICT-IN,,Haben
                04.10.2025,,Allgemeine Währungsumrechnung,Abgeschlossen,GBP,"-20,00","-20,00",FICT-IN-1,FICT-IN,Soll
                """)], in: "GBP")
            _ = try await phone.setHomeCurrency(T.pounds)
            let out = try await id("FICT-OUT", in: phone), back = try await id("FICT-IN", in: phone)
            _ = try await phone.setPayback(from: back, to: out, amount: 10)
            _ = try await phone.importFiles([file("two.csv", """
                05.10.2025,,Allgemeine Währungsumrechnung,Abgeschlossen,EUR,"-23,00","-23,00",FICT-OUT-2,FICT-OUT,Soll
                05.10.2025,,Allgemeine Währungsumrechnung,Abgeschlossen,EUR,"23,00","23,00",FICT-IN-2,FICT-IN,Haben
                """)])
            _ = try await phone.setHomeCurrency(.euro)
            let dashboard = try await phone.dashboard()
            #expect(dashboard.total.expense == 23 && dashboard.total.income == 23,
                    "spent \(dashboard.total.expense), received \(dashboard.total.income)")
            for (payment, other) in [(out, back), (back, out)] {
                let detail = try await phone.transactionDetail(id: payment)
                let link = try #require((detail.amount < 0 ? detail.paidBackBy : detail.paysBack)?.first)
                #expect(link.payment == other && link.currency == "GBP" && link.dormant == true && link.linkedAmount == 10, "\(link)")
            }
            #expect(try await phone.export().payments.first { $0.id == back }?.paysBack?.count == 1, "the link stays")
        }
    }

    @Test(arguments: [("EUR", " eur "), ("EUR", ""), ("", "EUR"), (" eur ", "")])
    func anOfferedPaybackCanBeSavedHoweverItsCurrencyIsWritten(payer: String, expense: String) async throws {
        func rows() async throws -> (phone: PhoneBackend, out: String, back: String) {
            let phone = try await store([T.row("out", expense),
                                         T.row("in", payer, name: "Fictional Friend", day: "2025-10-12", amount: "10.00")], home: .euro)
            return (phone, try await id("out", in: phone), try await id("in", in: phone))
        }
        let one = try await rows()
        #expect(Set(try await one.phone.paybackCandidates().map(\.transaction.id)) == [one.out, one.back])
        _ = try await one.phone.setPayback(from: one.back, to: one.out, amount: 5)
        let dashboard = try await one.phone.dashboard()
        #expect(dashboard.total.expense == 15 && dashboard.total.income == 5,
                "spent \(dashboard.total.expense), received \(dashboard.total.income)")
        let backup = try await one.phone.export()
        let other = try await PhoneCountingTests.backend(engine: one.phone.engine)
        try await other.restore(backup.encoded())
        #expect(try await other.export() == backup)

        let several = try await rows()
        let group = try #require(try await several.phone.paybackGroup(ids: [several.out]))
        _ = try await several.phone.setPaybacks(group: group, others: [several.back])
        #expect(try await several.phone.ledger.payment(several.back)?.paysBack?.map(\.payment) == [several.out])
    }

    // MARK: the kept dashboard

    @Test func theKeptDashboardIsOnlyForItsOwnCurrency() async throws {
        let phone = try await PhoneCountingTests.backend()
        let revision = await phone.ledger.batchObserver().token
        // Nothing has decided the store's currency, so only the proposal changes, and no save comes between.
        for (region, code) in [("GB", "GBP"), ("US", "USD"), ("GB", "GBP"), ("DE", "EUR")] {
            let dashboard = try await T.open(region) { try await phone.dashboard() }
            #expect(dashboard.homeCurrency.code == code, "in \(region)")
        }
        #expect(await phone.ledger.batchObserver().token == revision)
    }

    // MARK: there and back

    private nonisolated static func json(_ dashboard: Dashboard) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(dashboard)
    }

    @Test(.enabled(if: HomeTest.isRecorded("ledger-v10.store")))
    func poundsAndBackLeaveEverythingAsItWas() async throws {
        let storage = PhoneTest.storage()
        defer { try? FileManager.default.removeItem(at: storage.root) }
        try FileManager.default.createDirectory(at: storage.directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: EuroPathStore.storeFile, to: storage.storeURL)
        try await T.open {
            let phone = try await PhoneTest.backend(storage: storage)
            phone.today = { EuroPathStore.today }
            let rows = try await phone.export()
            #expect(rows.homeCurrency == "EUR" && rows.payments.contains { $0.paysBack != nil }
                    && rows.receipts.contains { !$0.declined.isEmpty }, "the store has what this is about")
            let before = try await phone.dashboard()
            phone.beforeSort = { Issue.record("a sort ran") }

            #expect(try await phone.setHomeCurrency(T.pounds))
            let pounds = try await phone.dashboard()
            #expect(pounds.homeCurrency == T.pounds && pounds.total.expense == 0 && pounds.total.income == 0,
                    "it has no payment in pounds: spent \(pounds.total.expense), received \(pounds.total.income)")
            var there = try await phone.export()
            #expect(there.homeCurrency == "GBP")
            let inPounds = there
            there.homeCurrency = rows.homeCurrency
            #expect(there.payments == rows.payments, "payments")
            #expect(there.receipts == rows.receipts, "receipts")
            #expect(there.imports == rows.imports && there.deletionGaps == rows.deletionGaps, "imports")
            #expect(there == rows, "a row other than the settings")

            #expect(try await phone.setHomeCurrency(.euro))
            #expect(try await phone.export() == rows, "a row changed on the way back")
            let after = try await phone.dashboard()
            #expect(after.homeCurrency == .euro)
            #expect(try Self.json(after) == Self.json(before), "the dashboard in euros is another one")

            for backup in [inPounds, rows] {
                let restored = try await PhoneCountingTests.backend(engine: phone.engine)
                try await restored.restore(backup.encoded())
                let again = try await restored.export()
                #expect(again.homeCurrency == backup.homeCurrency && again.payments.count == backup.payments.count
                        && again.payments.map(\.paysBack) == backup.payments.map(\.paysBack),
                        "the backup in \(backup.homeCurrency ?? "nothing")")
            }
        }
    }
}
