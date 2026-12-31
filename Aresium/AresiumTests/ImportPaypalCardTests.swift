import Foundation
import Testing
@testable import Aresium

/// The question about PayPal purchases paid by card after an import, with made-up files and the real engine.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportPaypalCardTests {
    /// One place asks at a time: the result first, Month's line after Later. A yes ends both and the bills count less.
    @Test func theResultAsksFirstThenMonth() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries", "cash"])
        _ = try await phone.setHomeCurrency(.euro)
        let dashboard = DashboardStore(phone: phone, showsCurrency: false)
        let imports = ImportStore(dashboard: dashboard, background: PhoneActivity(), bannerScheduler: ImportTestTimer().schedule)
        #expect(!imports.asksPaypalCard)
        let today = try #require(ReceiptDay.date(phone.today()))
        for file in [PaypalCardSample.account(now: today), PaypalCardSample.paypal(now: today)] {
            imports.debugImport([file])
            await imports.importAndWait()
        }
        let banner = try #require(imports.banner), question = try #require(imports.paypalCardQuestion(in: banner))
        let account = try #require(question.single)
        #expect(imports.asksPaypalCard && account.candidate.purchases == 9 && account.candidate.cents == 25_519)
        #expect(account.candidate.bill.cents == 50_000)

        imports.deferPaypalCard(in: banner)
        #expect(!imports.asksPaypalCard && dashboard.paypalCardQuestion == question)

        try await dashboard.answerPaypalCard(.account(account.id), matching: question.revision)
        #expect(!imports.asksPaypalCard && dashboard.paypalCardQuestion == nil)
        #expect(dashboard.paypalCardSetting?.answer?.accountID == account.id)
        let bills = try #require(dashboard.dashboard).transactions.filter { $0.cardPurchases?.isEmpty == false }
        #expect(bills.count == 2 && bills.flatMap { $0.cardPurchases ?? [] }.reduce(0) { $0 + $1.cents } == 25_519)
    }

    /// Answered in Month or in Settings, the result under it goes after its usual pause.
    @Test func theResultGoesWhenTheQuestionIsAnsweredElsewhere() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries", "cash"])
        _ = try await phone.setHomeCurrency(.euro)
        let dashboard = DashboardStore(phone: phone, showsCurrency: false), timer = ImportTestTimer()
        let imports = ImportStore(dashboard: dashboard, background: PhoneActivity(), bannerScheduler: timer.schedule)
        let today = try #require(ReceiptDay.date(phone.today()))
        for file in [PaypalCardSample.account(now: today), PaypalCardSample.paypal(now: today)] {
            imports.debugImport([file])
            await imports.importAndWait()
        }
        timer.advance(by: .seconds(30))
        #expect(imports.asksPaypalCard, "the question holds it")
        let question = try #require(dashboard.paypalCardQuestion)
        try await dashboard.answerPaypalCard(.no, matching: question.revision)
        #expect(imports.banner != nil && !imports.asksPaypalCard)
        timer.advance(by: .seconds(30))
        #expect(imports.banner == nil)
    }
}
