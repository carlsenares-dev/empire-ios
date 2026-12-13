import Foundation

nonisolated enum DayWording {
    /// "4." / "4" for the 4th.
    static func alone(_ day: Int, language: AppLanguage = .current) -> String {
        language == .german ? "\(day)." : String(day)
    }

    /// The same for a `YYYY-MM-DD` day (a receipt's, a cash movement's); "–" when it is not one.
    static func alone(date: String, language: AppLanguage = .current) -> String {
        guard let date = ReceiptDay.date(date) else { return "–" }
        return alone(ReceiptDay.calendar.component(.day, from: date), language: language)
    }
}
