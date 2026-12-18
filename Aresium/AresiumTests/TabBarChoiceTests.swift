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
        #expect(TabBarTouch.tap.choice(released: .history, chosen: .month) == .history)
        #expect(TabBarTouch.tap.choice(released: .month, chosen: .month) == .month)
        // A drag let go over another tab chooses it.
        #expect(TabBarTouch.drag.choice(released: .history, chosen: .month) == .history)
        // A drag let go over the tab shown changes nothing: one that went out to History and came back to Month, ending
        // a few points from where it began, is still a drag and keeps Month's pages.
        #expect(TabBarTouch.drag.choice(released: .month, chosen: .month) == nil)
        #expect(TabBarTouch.dragDistance > 0, "a touch that has not moved is a tap, not a drag")
    }

    @Test func theDisplayRowOffersBothBarsUnderTheirNames() {
        #expect(TabBarStyle.allCases == [.system, .own])
        #expect(TabBarStyle.system.name == "Apple")
        #expect(TabBarStyle.own.name == "Aresium")
        #expect(DisplayChoices().tabBar == .system)
    }
}
