import Foundation
import Testing
@testable import Aresium

@MainActor
struct PaypalCardQuestionTests {
    private let candidate = PaypalCard(account: "current", purchases: 9, cents: 4321,
                                       bill: .init(payment: "bill", day: "2025-11-05", cents: 50000))

    @Test func oneAccountIsAskedAboutWithYesAndNo() throws {
        var dashboard = CardPurchaseTestData.dashboard()
        dashboard.accountNames = ["current": "Juniper"]
        dashboard.countingAccounts = ["current"]
        dashboard.paypalCard = [candidate]
        let question = try #require(PaypalCardQuestion(dashboard: dashboard, answer: nil, language: .english))
        #expect(question.choices == [.account("current"), .no, .later])
        #expect(question.single?.candidate == candidate)
        #expect(question.heading(language: .english) == "9 PayPal purchases may count twice")
        #expect(question.question(language: .english) == "Are all cards you use at PayPal paid from “Juniper”?")
        #expect(question.note(language: .english) == "If another account pays too, choose No.")
        #expect(question.note(language: .german) == "Zahlt noch ein anderes Konto, wähle Nein.")
        #expect(question.title(for: .account("current"), language: .english) == "Yes, count them once")
        #expect(question.title(for: .no, language: .english) == "No")
        #expect(question.title(for: .later, language: .english) == "Later")
        #expect(question.heading(language: .german) == "9 PayPal-Einkäufe zählen vielleicht doppelt")
        #expect(question.title(for: .account("current"), language: .german) == "Ja, nur einmal zählen")
        #expect(question.title(for: .later, language: .german) == "Später")
    }

    @Test func severalAccountsHaveTheirOwnExamplesAndLaterDoesNotAnswer() throws {
        var dashboard = CardPurchaseTestData.dashboard()
        dashboard.accountNames = ["current": "Juniper", "joint": "Alder", "paypal": "PayPal"]
        dashboard.countingAccounts = ["current", "joint"]
        let other = PaypalCard(account: "joint", purchases: 2, cents: 1300,
                               bill: .init(payment: "other", day: "2025-10-25", cents: 12575))
        dashboard.paypalCard = [candidate, other, .init(account: "paypal", purchases: 1, cents: 1, bill: other.bill)]
        let question = try #require(PaypalCardQuestion(dashboard: dashboard, answer: nil, language: .english))
        #expect(question.single == nil)
        #expect(question.choices == [.account("joint"), .account("current"), .no, .later])
        #expect(question.heading(language: .english) == "PayPal purchases may count twice")
        #expect(question.question(language: .english) == "Which account pays for all cards you use at PayPal?")
        #expect(question.title(for: .no, language: .english) == "Another account, or several")
        #expect(question.accounts.map(\.candidate.bill) == [other.bill, candidate.bill])
        #expect(question.note(language: .english) == nil, "the last answer says it")
        let now = try #require(ReceiptDay.date("2025-12-01")), later = try #require(ReceiptDay.date("2026-01-02"))
        func line(_ index: Int, on day: Date, _ language: AppLanguage) -> String {
            question.accounts[index].billLine(currency: question.currency, now: day, language: language)
        }
        #expect(line(0, on: now, .english) == "Card bill: €125.75 on 25\u{a0}Oct")
        #expect(line(1, on: now, .german) == "Kartenabrechnung: 500,00\u{a0}€ am 5.\u{a0}Nov.")
        #expect(line(1, on: later, .english).contains("2025"), "a bill of another year says so")
        #expect(PaypalCardQuestion(dashboard: dashboard, answer: nil, language: .english) == question)
        #expect(PaypalCardQuestion(dashboard: dashboard, answer: .no, language: .english) == nil)
        let oldAnswer = CardPurchaseAnswer.account(id: "current", knownAccounts: ["current"])
        #expect(PaypalCardQuestion(dashboard: dashboard, answer: oldAnswer, language: .english) == question)
        dashboard.countingAccounts = ["current"]              // the other one is left out
        #expect(PaypalCardQuestion(dashboard: dashboard, answer: oldAnswer, language: .english) == nil)
    }

    @Test func settingsCanKeepShowingAnAnswerWithNoCurrentCandidates() {
        var dashboard = CardPurchaseTestData.dashboard()
        dashboard.accountNames = ["current": "Juniper"]
        dashboard.countingAccounts = ["current"]
        let answer = CardPurchaseAnswer.account(id: "current", knownAccounts: ["current"])
        let selected = PaypalCardSetting(dashboard: dashboard, answer: answer, language: .english)
        #expect(selected.isVisible && selected.state(language: .english) == "Paid from “Juniper”")
        #expect(selected.state(language: .german) == "Abgebucht von „Juniper“")
        #expect(selected.options(language: .english).map(\.title) == ["Juniper", "Another account, or several"])
        #expect(selected.options(language: .english).map(\.isChosen) == [true, false])
        #expect(selected.options(language: .english).map(\.choice) == [.account("current"), .no])
        #expect(selected.options(language: .english).last?.detail == "Also if you import the card’s own file")
        #expect(PaypalCardSetting.explanation(language: .english) == "If you choose an account, PayPal purchases by card count once.")
        #expect(PaypalCardSetting.explanation(language: .german) == "Wählst du ein Konto, zählen PayPal-Einkäufe mit Karte nur einmal.")
        let no = PaypalCardSetting(dashboard: dashboard, answer: .no, language: .english)
        #expect(no.isVisible && no.state(language: .english) == "Off: the card bill counts in full")
        #expect(no.options(language: .english).map(\.isChosen) == [true])
        #expect(!PaypalCardSetting(dashboard: dashboard, answer: nil, language: .english).isVisible)
        #expect(PaypalCardQuestion(dashboard: dashboard, answer: nil, language: .english) == nil)
        dashboard.paypalCard = [candidate]
        #expect(PaypalCardQuestion(dashboard: dashboard, answer: answer, language: .english) == nil)
        // The chosen account stands once, now with its bill.
        let again = PaypalCardSetting(dashboard: dashboard, answer: answer, language: .english)
        #expect(again.options(language: .english).map(\.title) == ["Juniper", "Another account, or several"])
        #expect(again.options(language: .english)[0].detail?.contains("€500.00") == true)
        let open = PaypalCardSetting(dashboard: dashboard, answer: nil, language: .english)
        #expect(open.state(language: .english) == "Not answered: the card bill counts in full")
        #expect(open.options(language: .english).allSatisfy { !$0.isChosen })
    }
}
