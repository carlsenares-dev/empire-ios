import Foundation

nonisolated struct PaypalCardBill: Equatable, Sendable {
    struct Purchase: Equatable, Identifiable, Sendable {
        let payment: String
        let place: String
        let date: String
        let amount: Double
        let cents: Int
        var id: String { payment }
    }

    let booked: Double
    let counted: Double
    let cents: Int
    let purchases: [Purchase]
    let currency: HomeCurrency

    func countedAmount(language: AppLanguage = .current) -> String {
        (counted < 0 ? "−" : "") + Money.precise(abs(counted), currency: currency, language: language)
    }

    func bookedLine(language: AppLanguage = .current) -> String {
        Self.bookedLine(booked, cents: cents, currency: currency, language: language)
    }

    static func bookedLine(_ booked: Double, cents: Int, currency: HomeCurrency = .current,
                           language: AppLanguage = .current) -> String {
        let bookedAmount = Money.precise(abs(booked), currency: currency, language: language)
        let off = Money.precise(Double(cents) / 100, currency: currency, language: language)
        return language.string("\(bookedAmount) booked, \(off) already counted at PayPal")
    }

    static func deduction(_ cents: Int, currency: HomeCurrency = .current, language: AppLanguage = .current) -> String {
        let off = Money.precise(Double(cents) / 100, currency: currency, language: language)
        return language.string("\(off) already counted at PayPal")
    }

    /// Over the purchases, whose amounts are what each took off the bill.
    static func heading(language: AppLanguage = .current) -> String {
        language.string("Taken off for these PayPal purchases")
    }

    /// Under them. No file says which bill a purchase is on, so neither does this.
    static func note(language: AppLanguage = .current) -> String {
        language.string("Each purchase counts on its own. Your files don’t say which card bill it is on.")
    }

    /// The purchase's day, and what it cost where only a part of it was taken off here.
    func purchaseLine(_ purchase: Purchase, now: Date = .now, language: AppLanguage = .current) -> String {
        let day = PaybackWording.day(purchase.date, now: now, language: language)
        guard Paybacks.cents(abs(purchase.amount)) != purchase.cents else { return day }
        let amount = Money.precise(abs(purchase.amount), currency: currency, language: language)
        return day + ", " + language.string("purchase of \(amount)")
    }

    func deductionAmount(_ purchase: Purchase, language: AppLanguage = .current) -> String {
        Money.precise(Double(purchase.cents) / 100, currency: currency, language: language)
    }
}
