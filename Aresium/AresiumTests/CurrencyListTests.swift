import Foundation
import Testing
@testable import Aresium

/// The list of currencies: what it suggests, its order and its search.
struct CurrencyListTests {
    @Test func theSuggestedOnesComeFirstAndEveryCurrencyFollowsByName() {
        let list = CurrencyChoices(ReadableCurrency.codes, suggested: ["SEK", "EUR", "SEK", "XXX", "USD"], language: .english)
        #expect(list.suggested.map(\.code) == ["SEK", "EUR", "USD"], "each once, and none that can't be chosen")
        #expect(list.all.count == ReadableCurrency.codes.count && list.isSearched)
        #expect(list.all.map(\.name) == list.all.map(\.name).sorted { $0.localizedStandardCompare($1) == .orderedAscending })
        #expect(list.all.first { $0.code == "CHF" }?.name == "Swiss Franc (CHF)")
        #expect(list.all.allSatisfy { $0.name.contains($0.code) })
    }

    @Test func germanNamesHaveTheirOwnOrder() throws {
        let list = CurrencyChoices(ReadableCurrency.codes, suggested: [], language: .german)
        #expect(list.suggested.isEmpty)
        #expect(list.all.first { $0.code == "CHF" }?.name == "Schweizer Franken (CHF)")
        let codes = list.all.map(\.code)
        // "Ägyptisches Pfund" stands under A.
        #expect(try #require(codes.firstIndex(of: "EGP")) < (try #require(codes.firstIndex(of: "EUR"))))
    }

    @Test func aShortListShowsEverythingOnce() {
        let list = CurrencyChoices(["USD", "GBP"], suggested: ["GBP", "USD"], language: .english)
        #expect(list.suggested.isEmpty && !list.isSearched && list.all.map(\.code) == ["GBP", "USD"])
    }

    @Test func theSearchFindsNamesAndCodesAmongTheOffered() {
        let all = CurrencyChoices(ReadableCurrency.codes, suggested: ["EUR"], language: .english)
        #expect(all.found("swiss").map(\.code) == ["CHF"] && all.found("chf").map(\.code) == ["CHF"])
        #expect(all.found("dinar").map(\.code).contains("BHD") && all.found("nothing like it").isEmpty)
        let homes = CurrencyChoices(HomeCurrency.all.map(\.code), suggested: [], language: .english)
        #expect(!homes.found("dinar").map(\.code).contains("BHD"), "a dinar with three decimals can't be home")
    }
}
