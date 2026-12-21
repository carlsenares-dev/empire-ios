import Foundation
import Testing
@testable import Aresium

@MainActor
struct MonthPaymentsTests {
    private func store() async throws -> DashboardStore {
        let foreign = LedgerPayment(id: "usd", account: NumbersTest.account, source: "bank", externalId: "fictional-usd",
                                    bookingDate: "2025-09-07", amount: "-15.00", currency: "USD",
                                    text: "Fictional purchase", counterparty: "Fiktiv Diner", category: "other",
                                    categorySource: .manual, extraCategories: [], sequence: 0)
        let (phone, store) = try await NumbersTest.store([
            NumbersTest.payment("atm", "2025-09-01", "-100.00", category: "cash", name: "Fiktiv Automat"),
            NumbersTest.payment("pay", "2025-09-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("shop", "2025-09-02", "-20.00", category: "groceries", name: "Fiktiv Markt",
                                extra: ["hobbies"]),
            NumbersTest.payment("other", "2025-09-05", "-30.00", category: "other", name: "Fiktiv Laden"),
            foreign,
            NumbersTest.payment("oct", "2025-10-02", "-40.00", category: "groceries", name: "Fiktiv Markt"),
        ], chosen: ["other", "groceries", "hobbies", "salary", "cash"])
        // A cash receipt paid from the withdrawal: covered by it, as the day page shows it.
        _ = try await phone.saveReceipt(ReceiptDraft(date: "2025-09-03", shop: "Fiktiv Kiosk", total: 12, currency: "EUR",
                                                     method: .cash, category: "groceries", categorySource: .manual,
                                                     rows: [], from: "text"))
        await store.reloadAfterTransactionChange(language: .english)
        return store
    }

    @Test func exactlyTheDayPagesRowsAndMarksNewestDayFirst() async throws {
        let store = try await store()
        let month = store.monthPayments("2025-09")
        #expect(month.days.map(\.date) == ["2025-09-05", "2025-09-03", "2025-09-02", "2025-09-01"],
                "newest first; the day with only dollars has nothing a day's page lists")
        for listed in month.days {
            let page = store.day(listed.date)
            for side in DashboardSide.allCases {
                #expect(listed[side].rows.map(\.id) == page[side].rows.map(\.id))
                #expect(listed[side].rows.map(\.row.tagged) == page[side].rows.map(\.row.tagged))
                #expect(listed[side].rows.map(\.category.name) == page[side].rows.map(\.category.name))
                #expect(listed[side].total == page[side].total)
            }
        }
        let second = try #require(month.days.first { $0.date == "2025-09-02" })
        // The payment with an extra category: once on the day, in its own category, untagged.
        #expect(second.expenses.rows.map(\.id) == ["shop"] && second.expenses.rows.first?.row.tagged == false)
        let first = try #require(month.days.first { $0.date == "2025-09-01" })
        #expect(first.income.rows.map(\.id) == ["pay"] && first.expenses.rows.map(\.id).contains("atm"))
        #expect(!month.days.flatMap { $0.expenses.rows + $0.income.rows }.contains { $0.id == "usd" },
                "not in euros: on no side, as on the day's page")
        let receipt = try #require(month.days.first { $0.date == "2025-09-03" })
        #expect(receipt.expenses.rows.first?.transaction.receiptId != nil)
    }

    /// The link to a month counts the payments its page lists, each once: in a month with both sides, and with a
    /// payment listed on both sides of its day.
    @Test func theCountHasEachListedPaymentOnce() async throws {
        let store = try await store()
        let month = store.monthPayments("2025-09")
        let expenses = Set(month.days.flatMap { $0.expenses.rows.map(\.id) })
        let income = Set(month.days.flatMap { $0.income.rows.map(\.id) })
        #expect(income.contains("pay") && expenses.isSuperset(of: ["atm", "shop", "other"]), "a month with both sides")
        #expect(expenses.isDisjoint(with: income))
        #expect(month.count == expenses.count + income.count)

        // The same payment on both sides of its day is one payment.
        var dashboard = try #require(store.dashboard)
        let salary = try #require(dashboard.transactions.first { $0.id == "pay" }?.incomeBuckets.first)
        let index = try #require(dashboard.transactions.firstIndex { $0.id == "other" })
        // The engine never lists one payment on both sides; a copy with an income bucket added stands in for it.
        var both = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(dashboard.transactions[index]))
            as? [String: Any])
        both["incomeBuckets"] = [salary]
        dashboard.transactions[index] = try JSONDecoder().decode(Transaction.self,
                                                                 from: JSONSerialization.data(withJSONObject: both))
        let day = DayPayments(date: "2025-09-05", dashboard: dashboard)
        #expect(day.expenses.rows.map(\.id) == ["other"] && day.income.rows.map(\.id) == ["other"])
        let listed = MonthPayments(month: "2025-09", days: month.days.map { $0.date == day.date ? day : $0 })
        #expect(listed.count == month.count)
    }

    @Test func aMonthWithoutPaymentsIsEmpty() async throws {
        let store = try await store()
        #expect(store.monthPayments("2025-08").isEmpty)
        #expect(store.monthPayments("2025-10").days.map(\.date) == ["2025-10-02"])
    }
}

@MainActor
struct FixedCostPreviewTests {
    private func entry(_ name: String, next: String, id: String? = nil) -> FixedCostEntry {
        let id = id ?? name
        let row = Transaction(id: id, date: "2025-10-01", day: 1, month: "2025-10", amount: -10, categoryName: "Other",
                              tags: [], place: name, city: "", categoriesIn: ["Other"], incomeBuckets: [])
        return FixedCostEntry(mark: FixedCostMark(key: name, side: .expenses, cadence: .monthly, anchor: id), newest: row,
                              category: Category(name: "Other", icon: "Tag", color: "#888888", kind: .spend),
                              cents: 1_000, monthlyCents: 1_000, count: 3, first: "2025-08-01", last: "2025-10-01",
                              nextDue: next, running: true, notFixed: false, exclusionIDs: [], ids: [id], id: id,
                              name: name, side: .expenses, cadence: .monthly, amount: 10, monthlyEquivalent: 10)
    }

    @Test func runningEntriesDueTodayOrLaterSoonestFirstTiesByName() {
        let running = [entry("Insurance", next: "2026-10-15"), entry("Gym", next: "2025-11-20"),
                       entry("Stream", next: "2025-11-05"), entry("bank fee", next: "2025-11-20")]
        let preview = FixedCostPreview(running: running, today: "2025-11-05")
        #expect(preview.entries.map(\.name) == ["Stream", "bank fee", "Gym"], "today counts; Gym and the fee tie")
    }

    @Test func overdueEntriesAreLeftOut() {
        let running = [entry("Rent", next: "2025-11-03"), entry("Stream", next: "2025-11-14")]
        #expect(FixedCostPreview(running: running, today: "2025-11-05").entries.map(\.name) == ["Stream"])
        #expect(FixedCostPreview(running: running, today: "2025-11-03").entries.map(\.name) == ["Rent", "Stream"])
    }

    @Test func theNextThreeAtMost() {
        let running = (1...5).map { entry("Entry \($0)", next: "2025-12-0\($0)") }
        let preview = FixedCostPreview(running: running, today: "2025-11-01")
        #expect(FixedCostPreview.count == 3 && preview.entries.map(\.name) == ["Entry 1", "Entry 2", "Entry 3"])
        #expect(FixedCostPreview(running: [], today: "2025-11-01").entries.isEmpty)
    }

    /// Rent on the 3rd, a stream on the 14th and a gym on the 20th, July to October.
    private var monthly: [LedgerPayment] {
        (7...10).flatMap { month in
            let key = String(format: "2025-%02d", month)
            return [NumbersTest.payment("rent\(month)", key + "-03", "-800.00", category: "other", name: "Fiktiv Hausverwaltung"),
                    NumbersTest.payment("stream\(month)", key + "-14", "-9.99", category: "other", name: "Fiktiv Stream"),
                    NumbersTest.payment("gym\(month)", key + "-20", "-29.90", category: "hobbies", name: "Fiktiv Fitness")]
        }
    }

    @Test func todayComesFromTheStoresClock() async throws {
        let payments = monthly
        let early = try NumbersTest.day("2025-11-02"), later = try NumbersTest.day("2025-11-05")
        let (phone, before) = try await NumbersTest.store(payments, clock: { early })
        let running = try #require(before.fixedCosts(side: .expenses)?.running)
        #expect(Set(running.map(\.name)) == ["Fiktiv Hausverwaltung", "Fiktiv Stream", "Fiktiv Fitness"])
        #expect(before.today == "2025-11-02")
        #expect(before.fixedCostPreview(side: .expenses)?.entries.map(\.name)
                == ["Fiktiv Hausverwaltung", "Fiktiv Stream", "Fiktiv Fitness"])
        // On 5 November the rent, due on the 3rd, is overdue: the preview leaves it to the full page.
        let after = DashboardStore(phone: phone, clock: { later })
        await after.reload()
        #expect(after.fixedCostPreview(side: .expenses)?.entries.map(\.name) == ["Fiktiv Stream", "Fiktiv Fitness"])
        #expect(after.fixedCosts(side: .expenses)?.running.contains { $0.name == "Fiktiv Hausverwaltung" } == true)
    }

    @Test func withoutAClockTodayIsTheNewestPaymentsDay() async throws {
        // The tour and previews show the newest month as now: the newest payment (4 November) is today there, so the
        // rent, due on the 3rd, is overdue.
        let late = NumbersTest.payment("late", "2025-11-04", "-5.00", category: "other", name: "Fiktiv Laden")
        let (_, store) = try await NumbersTest.store(monthly + [late], today: "2025-11-05")
        #expect(store.today == nil)
        #expect(store.fixedCosts(side: .expenses)?.running.contains { $0.name == "Fiktiv Hausverwaltung" } == true)
        #expect(store.fixedCostPreview(side: .expenses)?.entries.map(\.name) == ["Fiktiv Stream", "Fiktiv Fitness"])
    }
}

@MainActor
struct DashboardCategorySearchTests {
    private func store(_ language: AppLanguage) async throws -> DashboardStore {
        try await NumbersTest.store([
            NumbersTest.payment("shop", "2025-09-02", "-20.00", category: "groceries", name: "Fiktiv Markt"),
            NumbersTest.payment("pay", "2025-09-01", "1000.00", category: "salary", name: "Fiktiv Werke"),
            NumbersTest.payment("open", "2025-09-03", "-5.00", category: nil, name: "Fiktiv Unbekannt"),
        ], language: language).1
    }

    @Test func itFindsShownOriginalAndOtherLanguageNamesAsThePickersDo() async throws {
        let german = try await store(.german)
        func found(_ query: String) -> [String] {
            german.searchCategories(query, language: .german).map { "\($0.side.rawValue):\($0.category.name)" }
        }
        #expect(found("lebens") == ["expenses:Lebensmittel"], "the shown name")
        #expect(found("groceries") == ["expenses:Lebensmittel"], "the name in the other language")
        #expect(found(" gehalt ") == ["income:Gehalt & Nebenjob"])
        #expect(found("nicht sort") == ["expenses:Uncategorised"], "Not sorted is found by the word it shows")
        #expect(found("").isEmpty && found("   ").isEmpty && found("Aquarium").isEmpty)
        let english = try await store(.english)
        #expect(english.searchCategories("Lebensmittel", language: .english).map(\.category.name) == ["Groceries"])
        #expect(english.searchCategories("salary", language: .english).map(\.side) == [.income])
        #expect(english.searchCategories("gro", language: .english).first?.total == 20)
    }
}
