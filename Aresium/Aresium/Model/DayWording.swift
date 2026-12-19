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

    /// A date in running text never breaks over two lines: its spaces become no-break spaces. A range of two dates
    /// keeps its thin spaces around the dash, so it breaks there if it must.
    static func unbroken(_ date: String) -> String { date.replacingOccurrences(of: " ", with: "\u{00A0}") }

    /// The same for the date inside a longer text ("Tuesday 3 November", "19 Dec 2026 at 14:19"): only the date's
    /// spaces become no-break spaces, so the text may still break before or after it (a weekday ends a line).
    static func unbroken(_ date: String, in text: String) -> String {
        guard !date.isEmpty, let range = text.range(of: date) else { return text }
        return text.replacingCharacters(in: range, with: unbroken(date))
    }

    /// "26 Oct 2025" / "26. Okt. 2025": a day with its month and year, as the app writes a date on its own; never broken.
    static func short(_ date: Date, language: AppLanguage = .current) -> String {
        let calendar = ReceiptDay.calendar
        let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale, calendar: calendar,
                                     timeZone: calendar.timeZone)
        return unbroken(date.formatted(style.day().month(.abbreviated).year()))
    }

    /// Months `YYYY-MM` from `first` to `last` in the system's range format, as the other range lines: "Apr – Dec 2026" /
    /// "Apr.–Dez. 2026"; one month alone, "Dec 2026". Never broken inside a date.
    static func months(_ first: String, _ last: String, language: AppLanguage = .current) -> String {
        let calendar = ReceiptDay.calendar
        guard let start = ReceiptDay.date(first + "-01"), let end = ReceiptDay.date(last + "-01") else { return first }
        let text = first == last || end < start
            ? end.formatted(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale, calendar: calendar,
                                             timeZone: calendar.timeZone).month(.abbreviated).year())
            : (start..<end).formatted(Date.IntervalFormatStyle(locale: language.locale, calendar: calendar,
                                                               timeZone: calendar.timeZone).month(.abbreviated).year())
        return unbroken(text)
    }
}
