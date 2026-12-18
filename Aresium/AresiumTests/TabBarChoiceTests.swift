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

    @Test func theDisplayRowOffersBothBarsUnderTheirNames() {
        #expect(TabBarStyle.allCases == [.system, .own])
        #expect(TabBarStyle.system.name == "Apple")
        #expect(TabBarStyle.own.name == "Aresium")
        #expect(DisplayChoices().tabBar == .system)
    }
}
