import Foundation
import Testing
@testable import Aresium

/// What a new store takes as its home currency from its first file.
struct FirstHomeTests {
    private static func home(_ votes: [String: Int], own: String? = nil, open: Int = 0, proposed: String = "EUR",
                             codes: [String: Int]? = nil, region: String = "GB") throws -> FirstHome {
        let check = CurrencyCheck(votes: votes, fileCurrency: own, proposed: proposed, proposedFrom: .default, proposedRows: open)
        return FirstHome.of(check, codes: codes ?? votes, region: try #require(HomeCurrency(region == "GB" ? "GBP" : region)))
    }

    private static func code(_ code: String) -> HomeCurrency { HomeCurrency(code)! }

    @Test func theFilesOwnCurrencyDecides() throws {
        #expect(try Self.home(["CHF": 3, "EUR": 1], own: "CHF") == .decided(Self.code("CHF")))
        // Also when some of its payments are open and get another one.
        #expect(try Self.home(["CHF": 3], own: "CHF", open: 9, proposed: "USD") == .decided(Self.code("CHF")))
    }

    @Test func anOwnCurrencyThatCannotBeHomeIsAskedAbout() throws {
        #expect(try Self.home(["BHD": 3], own: "BHD") == .ask(among: HomeCurrency.all, preset: Self.code("GBP")))
        #expect(try Self.home(["BHD": 3], own: "BHD", open: 2, proposed: "USD") == .ask(among: HomeCurrency.all, preset: Self.code("GBP")))
    }

    @Test func withoutAnOwnOneTheOpenPaymentsDecide() throws {
        #expect(try Self.home([:], open: 4, proposed: "USD", codes: ["USD": 4]) == .decided(Self.code("USD")))
        // A tie with open payments beside it.
        #expect(try Self.home(["EUR": 2, "SEK": 2], open: 1, proposed: "USD", codes: ["EUR": 2, "SEK": 2, "USD": 1])
                == .decided(Self.code("USD")))
        for code in ["BGN", "BHD"] {
            #expect(try Self.home([:], open: 4, proposed: code, codes: [code: 4])
                    == .ask(among: HomeCurrency.all, preset: Self.code("GBP")), "\(code)")
        }
    }

    @Test(arguments: [("GBP", "GBP"), ("USD", "USD"), ("EUR", "GBP")])
    func threePoundsAndThreeDollarsTie(region: String, preset: String) throws {
        #expect(try Self.home(["GBP": 3, "USD": 3], region: region)
                == .ask(among: [Self.code("GBP"), Self.code("USD")], preset: Self.code(preset)))
    }

    @Test func aTieIsSettledByAllPaymentsThenByLetter() throws {
        // Dollars have more payments than votes.
        #expect(try Self.home(["CHF": 3, "USD": 3], codes: ["CHF": 3, "USD": 5])
                == .ask(among: [Self.code("CHF"), Self.code("USD")], preset: Self.code("USD")))
        #expect(try Self.home(["USD": 3, "CHF": 3, "SEK": 1])
                == .ask(among: [Self.code("CHF"), Self.code("USD")], preset: Self.code("CHF")))
    }

    @Test func aTieWithOneThatCannotBeHomeIsDecided() throws {
        #expect(try Self.home(["BHD": 3, "EUR": 3]) == .decided(.euro))
        #expect(try Self.home(["BHD": 3, "BGN": 3]) == .ask(among: HomeCurrency.all, preset: Self.code("GBP")))
    }

    /// PayPal's converted purchases have no vote.
    @Test func withoutAnyVoteThePaymentsAreCounted() throws {
        #expect(try Self.home([:], codes: ["USD": 4, "EUR": 1]) == .decided(Self.code("USD")))
        #expect(try Self.home([:], codes: ["USD": 2, "EUR": 2], region: "EUR")
                == .ask(among: [.euro, Self.code("USD")], preset: .euro))
        #expect(try Self.home([:], codes: ["BHD": 2]) == .ask(among: HomeCurrency.all, preset: Self.code("GBP")))
        #expect(try Self.home([:], codes: [:]) == .ask(among: HomeCurrency.all, preset: Self.code("GBP")))
    }

    // MARK: the region

    /// Every test that starts with an empty store counts on it, in whatever region the tests run.
    @Test func aTestThatNamesNoRegionProposesTheEuro() async {
        #expect(DebugLaunch.isTesting && HomeProposal.current == .euro)
        #expect(await Task.detached { HomeProposal.current }.value == .euro, "on any thread")
    }

    @Test(arguments: [("GB", "GBP"), ("US", "USD"), ("JP", "JPY"), ("CH", "CHF"), ("DE", "EUR"), ("BH", "EUR")])
    func aNamedRegionProposesItsCurrency(region: String, code: String) {
        #expect(HomeProposal.$region.withValue(Locale.Region(region)) { HomeProposal.current.code } == code)
    }
}
