import Foundation
import Testing
@testable import Aresium

@MainActor
struct SearchAndDayScreensTests {
    private static let now = Calendar.current.date(from: DateComponents(year: 2025, month: 10, day: 30, hour: 12))!

    private func store(_ phone: PhoneBackend? = nil) async -> DashboardStore {
        let store = phone.map { DashboardStore(phone: $0) }
            ?? DashboardStore(sample: try! Dashboard.sample())
        await store.reload()
        return store
    }

    /// A made-up shop under two bank lines (the older one first), a grocer, and money in on one day.
    private func phone() async throws -> PhoneBackend {
        let phone = try await PhoneCountingTests.backend(chosen: ["groceries", "clothes", "salary"])
        _ = try await phone.importFiles([PhoneTest.vrBank([
            ("01.02.2025", "Quarzo GmbH & Co KG", "Fictional purchase", -1000),
            ("02.10.2025", "Quarzo, UAB", "Fictional purchase", -2000),
            ("12.10.2025", "Quarzo, UAB", "Fictional sale", 3500),
            ("12.10.2025", "NIMBO Supermarkt GmbH", "NIMBO Supermarkt", -1240),
            ("14.10.2025", "NIMBO Supermarkt GmbH", "NIMBO Supermarkt", -860),
        ])])
        return phone
    }

    // MARK: a day's page

    @Test func aShortTapOnADayOpensThatDayOnThePagesSide() async throws {
        let store = await store(try await phone())
        #expect(store.dayRoute(atChartIndex: 11, side: .income, scope: .month("2025-10"))
                == DayRoute(date: "2025-10-12", side: .income))
        #expect(store.dayRoute(atChartIndex: 0, side: .expenses, scope: .month("2025-10"))
                == DayRoute(date: "2025-10-01", side: .expenses))
        let current = try #require(store.currentMonth?.key)
        #expect(store.dayRoute(atChartIndex: 13, side: .expenses, scope: .current)?.date == current + "-14",
                "Current's graph is its month's days")
        #expect(store.dayRoute(atChartIndex: 2, side: .expenses, scope: .overview) == nil, "Overview's points are months")
        #expect(store.dayRoute(atChartIndex: 31, side: .expenses, scope: .month("2025-10")) == nil, "past the month's end")
        #expect(store.dayRoute(atChartIndex: -1, side: .expenses, scope: .month("2025-10")) == nil)
        #expect(store.dayRoute(atChartIndex: 3, side: .expenses, scope: .month("2019-01")) == nil, "a month not there")
    }

    @Test func aDaysPageSaysItsDayAndAnEmptySideInOneLine() async throws {
        #expect(DayPageWording.title("2025-10-14", language: .english) == "Tuesday, 14\u{a0}October 2025")
        #expect(DayPageWording.title("2025-10-14", language: .german) == "Dienstag, 14.\u{a0}Oktober 2025")
        #expect(DayPageWording.empty(.income, language: .english) == "No income on this day.")
        #expect(DayPageWording.empty(.income, language: .german) == "Keine Einnahmen an diesem Tag.")
        #expect(DayPageWording.empty(.expenses, language: .german) == "Keine Ausgaben an diesem Tag.")

        let store = await store(try await phone())
        let both = store.day("2025-10-12")
        #expect(both.expenses.rows.map(\.transaction.place) == ["NIMBO Supermarkt GmbH"])
        #expect(both.income.rows.map(\.transaction.amount) == [35])
        let empty = store.day("2025-10-14")
        #expect(!empty.expenses.rows.isEmpty && empty.income.rows.isEmpty && empty.income.total == 0,
                "the income side is the one quiet line")
    }

    /// Each row says its category (on a day's page nothing implies it), before what the month's list says there.
    @Test func aDaysRowsSayTheirCategory() async throws {
        #expect(DayPageWording.line(category: "Groceries", listLine: "", language: .english) == "Groceries")
        #expect(DayPageWording.line(category: "Groceries", listLine: "Bremen", language: .english) == "Groceries, Bremen")
        #expect(DayPageWording.line(category: CategoryName.uncategorised, listLine: " ", language: .german)
                == "Nicht sortiert")
        #expect(DayPageWording.line(category: "Cash withdrawals", listLine: "Counted where it was spent",
                                    language: .english) == "Cash withdrawals, Counted where it was spent")

        let store = await store(try await phone())
        let row = try #require(store.day("2025-10-12").expenses.rows.first)
        let groceries = try #require(try await store.phone?.categories().name(of: "groceries"))
        #expect(row.category.name == groceries)
    }

    /// The day's page reads the store each time it draws: after a row's page changed something, it shows the new state.
    @Test func theDaysPageShowsTheStoreAsItIsNow() async throws {
        let phone = try await phone()
        let store = await store(phone)
        let before = try #require(store.day("2025-10-14").expenses.rows.first)
        let detail = store.transactionDetailStore(for: before.transaction)
        await detail.prepareRename()
        await detail.rename(to: "Fiktiv Supermarkt", scope: .payment)
        let after = try #require(store.day("2025-10-14").expenses.rows.first)
        #expect(after.id == before.id && after.transaction.place == "Fiktiv Supermarkt")
    }

    // MARK: the search

    @Test func theSearchIsOfferedOnlyInPhoneMode() async throws {
        #expect(await store().offersSearch == false, "read-only rows have no names")
        #expect(await store(try await phone()).offersSearch)
        #expect(DashboardRoute.search.search && DashboardRoute.search.name == nil && DashboardRoute.search.month == nil)
        var place = DashboardPlace()
        place.open(.search)
        #expect(place.path == [.search], "a page on the dashboard's stack")
    }

    @Test func aResultFoundByTheBanksOlderLineSaysSo() async throws {
        let store = await store(try await phone())
        let hit = try #require(store.searchNames("Co KG").first)
        #expect(hit.shownName == "Quarzo, UAB" && hit.matchedName == "Quarzo GmbH & Co KG")
        let group = store.nameGroup(hit.key)
        #expect(SearchPage.kind(of: "Quarzo GmbH & Co KG", in: group) == .bank)
        let english = SearchPage.Row(hit, group: group, now: Self.now, language: .english)
        #expect(english.title == "Quarzo, UAB")
        #expect(english.match == "Bank’s name: Quarzo GmbH & Co KG")
        #expect(english.line.hasPrefix("3 payments, 12\u{a0}Oct, "))
        #expect(english.moneyOut == "−30.00" && english.moneyIn == "+35.00", "the money both ways")
        let german = SearchPage.Row(hit, group: group, now: Self.now, language: .german)
        #expect(german.match == "Bei der Bank: Quarzo GmbH & Co KG", "one line: the shorter word")
        #expect(german.line.hasPrefix("3 Buchungen, 12.\u{a0}Okt., "))
        #expect(german.moneyOut == "−30,00" && german.moneyIn == "+35,00")
        #expect(english.spoken.contains("Bank’s name: Quarzo GmbH & Co KG"))

        let shown = try #require(store.searchNames("quarzo").first)
        #expect(SearchPage.Row(shown, group: store.nameGroup(shown.key), language: .english).match == nil,
                "found by the shown name: no second line")
        #expect(store.searchNames("Luma Fiktiv").isEmpty)
        #expect(SearchPage.noMatch(" Luma ", language: .english) == "No name found for “Luma”.")
        #expect(SearchPage.noMatch("Luma", language: .german) == "Kein Name für „Luma“ gefunden.")
    }

    @Test func aResultFoundByAnOwnNameSaysSoAndAnOwnNameFindsTheBanksLine() async throws {
        let phone = try await phone()
        let store = await store(phone)
        let quarzo = try #require(store.dashboard?.transactions.first { $0.place == "Quarzo, UAB" && $0.amount < 0 })
        _ = try await phone.rename(id: quarzo.id, name: "Second-hand clothes", scope: .shop)
        await store.reloadAfterTransactionChange()
        let byBank = try #require(store.searchNames("UAB").first)
        #expect(byBank.shownName == "Second-hand clothes")
        #expect(SearchPage.Row(byBank, group: store.nameGroup(byBank.key), language: .english).match
                == "Bank’s name: Quarzo, UAB")

        // Own names off: the bank's name shows, and the hidden own name still finds it.
        await store.setOwnNames(false)
        let byOwn = try #require(store.searchNames("second-hand").first)
        #expect(byOwn.shownName == "Quarzo, UAB" && byOwn.matchedName == "Second-hand clothes")
        let group = store.nameGroup(byOwn.key)
        #expect(SearchPage.kind(of: "Second-hand clothes", in: group) == .own)
        #expect(SearchPage.Row(byOwn, group: group, language: .english).match == "Your name: Second-hand clothes")
        #expect(SearchPage.Row(byOwn, group: group, language: .german).match == "Dein Name: Second-hand clothes")
        await store.setOwnNames(true)
    }

    @Test func aResultsLineWritesTheYearOnlyForAnotherYear() {
        let now = Self.now
        #expect(SearchPage.line(count: 1, newestDate: "2025-10-03", category: "Groceries", now: now, language: .english)
                == "1 payment, 3\u{a0}Oct, Groceries")
        #expect(SearchPage.line(count: 4, newestDate: "2024-12-03", category: "Groceries", now: now, language: .english)
                == "4 payments, 3\u{a0}Dec\u{a0}2024, Groceries")
        #expect(SearchPage.line(count: 4, newestDate: "2024-12-03", category: CategoryName.uncategorised, now: now,
                                language: .german) == "4 Buchungen, 3.\u{a0}Dez.\u{a0}2024, Nicht sortiert")
        let result = NameSearchResult(key: "k", shownName: "Fiktiv Werke", matchedName: nil, count: 2, moneyOut: 0,
                                      moneyIn: 2450, newestDate: "2025-10-01", categoryName: "Salary")
        let row = SearchPage.Row(result, group: nil, now: now, language: .english)
        #expect(row.moneyOut == nil && row.moneyIn == "+2,450.00", "money in only: no zero out")
        let nothing = NameSearchResult(key: "z", shownName: "Zero", matchedName: "Old", count: 1, moneyOut: 0,
                                       moneyIn: 0, newestDate: "2025-10-01", categoryName: "Other")
        let zero = SearchPage.Row(nothing, group: nil, now: now, language: .english)
        #expect(zero.moneyOut == nil && zero.moneyIn == nil, "no money either way: no amount")
        #expect(zero.match == "Old", "a name of no known kind: the name alone")
    }

    /// Before anything is typed: the line on what it finds and the names of the newest payments, newest first.
    @Test func beforeTypingTheNewestNamesShow() async throws {
        let store = await store(try await phone())
        let latest = store.latestNames()
        #expect(latest.map(\.shownName) == ["NIMBO Supermarkt GmbH", "Quarzo, UAB"])
        #expect(latest.allSatisfy { $0.matchedName == nil })
        #expect(store.latestNames(limit: 1).count == 1)
        #expect(SearchPage.hint(language: .german) == "Findet deine eigenen Namen und die der Bank.")
        #expect(SearchPage.prompt(language: .german) == "Namen suchen")
        #expect(SearchPage.latestHeading(language: .german) == "Zuletzt")
        #expect(await self.store().latestNames().isEmpty, "bundled sample: none")

        let groups = ["b": group("Beta", date: "2025-10-03"), "a": group("Alpha", date: "2025-10-03", count: 2),
                      "c": group("Gamma", date: "2025-10-05")]
        #expect(NameSearch.latest(in: groups, limit: 8).map(\.key) == ["c", "a", "b"], "newest, then more payments")
        #expect(NameSearch.latest(in: groups, limit: 0).isEmpty)
    }

    private func group(_ name: String, date: String, count: Int = 1) -> PaymentNameGroup {
        let rows = (0..<count).map { index in
            Transaction(id: "\(name)-\(index)", date: date, day: 3, month: "2025-10", amount: -5,
                        categoryName: "Fictional", tags: [], place: name, city: "", categoriesIn: ["Fictional"],
                        incomeBuckets: [])
        }
        return PaymentNameGroup(rows: rows, amounts: PaymentNameAmounts(moneyOut: 5, moneyIn: 0), months: [:])
    }
}
