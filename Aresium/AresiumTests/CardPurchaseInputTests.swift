import Foundation
import Testing
@testable import Aresium

@MainActor
struct CardPurchaseInputTests {
    @Test func onlyAValidAccountReachesTheEngine() throws {
        let catalog = CategoryCatalog(defaults: [], builtIns: [], looks: [:], custom: CategoryLook(icon: "tag", color: "gray"))
        let list = PhoneCategoryList(catalog: catalog, chosen: [], language: .english)
        let answer = CardPurchaseAnswer.account(id: "current", knownAccounts: ["current"])
        let preferences = DashboardPreferences(subtractPaybacks: false, cardPurchaseAnswer: answer)
        let no = DashboardPreferences(subtractPaybacks: false, cardPurchaseAnswer: .no)
        let unanswered = DashboardPreferences(subtractPaybacks: false)
        let paypal = DashboardPreferences(subtractPaybacks: false,
                                          cardPurchaseAnswer: .account(id: "paypal", knownAccounts: ["paypal"]))
        // The dashboard cache compares these preferences along with the ledger revision.
        #expect(preferences != no && no != unanswered && preferences != unanswered)

        for (setting, accounts, expected) in [(preferences, ["current", "paypal"], "current" as String?),
                                               (preferences, ["current", "card"], nil),
                                               (preferences, ["paypal"], nil),
                                               (no, ["current"], nil),
                                               (paypal, ["paypal"], nil),
                                               (unanswered, ["current"], nil)] {
            let input = PhoneDashboard.input(payments: [], list: list, today: "2025-11-06", home: .euro,
                                             subtractPaybacks: setting.subtractPaybacks,
                                             cardPurchasesPaidFrom: setting.cardPurchasesPaidFrom(among: .init(stored: accounts, counting: accounts)))
            let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(input)) as? [String: Any])
            #expect(json["cardPurchasesPaidFrom"] as? String == expected)
            #expect((json["cardPurchasesPaidFrom"] == nil) == (expected == nil))
            #expect(json["subtractPaybacks"] as? Bool == false)
        }
    }
}
