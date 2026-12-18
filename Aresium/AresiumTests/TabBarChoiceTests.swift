import Foundation
import Testing
@testable import Aresium

struct TabBarChoiceTests {
    @Test func theStoredChoicePicksTheBar() {
        #expect(ChromeChoice.tabBar(nil) == .system)
        #expect(ChromeChoice.tabBar(TabBarStyle.system.rawValue) == .system)
        #expect(ChromeChoice.tabBar(TabBarStyle.own.rawValue) == .own)
        #expect(ChromeChoice.tabBar("unknown") == .system)
    }

    @MainActor @Test func aDragChoosesOnlyAnotherTabATapAlsoTheOneShown() {
        // A tap chooses the tab tapped; on the tab shown that takes its pages back to the first (`DashboardCover.choose`).
        #expect(TabBarRelease.choice(released: .history, chosen: .month, moved: 0) == .history)
        #expect(TabBarRelease.choice(released: .month, chosen: .month, moved: 4) == .month)
        // A drag let go over another tab chooses it; back over the tab shown it changes nothing.
        #expect(TabBarRelease.choice(released: .history, chosen: .month, moved: 80) == .history)
        #expect(TabBarRelease.choice(released: .month, chosen: .month, moved: 80) == nil)
    }

    @Test func theDisplayRowOffersBothBarsUnderTheirNames() {
        #expect(TabBarStyle.allCases == [.system, .own])
        #expect(TabBarStyle.system.name == "Apple")
        #expect(TabBarStyle.own.name == "Aresium")
        #expect(DisplayChoices().tabBar == .system)
    }
}
