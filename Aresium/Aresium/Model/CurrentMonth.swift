import Foundation

nonisolated enum CurrentMonth {
    /// Up to this day of a month, Current opens on the month before.
    static let earlyDays = 7

    /// The month Current opens on (`YYYY-MM`), from the data's months (oldest first, `YYYY-MM`) and the day the app was
    /// opened (`YYYY-MM-DD`); nil without months.
    static func opening(months: [String], openedOn day: String) -> String? {
        guard let newest = months.last else { return nil }
        guard LedgerExport.isDay(day), let dayOfMonth = Int(day.suffix(2)), dayOfMonth <= earlyDays,
              newest == String(day.prefix(7)), let before = monthBefore(newest), months.contains(before)
        else { return newest }
        return before
    }

    /// The range line's other month on Current, one tap away: the newest while Current shows an older one; in a month's
    /// first days, while Current shows the running month (chosen by the person), the month it opens on. nil: none.
    static func other(months: [String], shown: String, openedOn day: String?) -> String? {
        guard let newest = months.last else { return nil }
        if shown != newest { return newest }
        guard let day, let opening = opening(months: months, openedOn: day), opening != newest else { return nil }
        return opening
    }

    /// The calendar month before `YYYY-MM`.
    static func monthBefore(_ key: String) -> String? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2, (1...12).contains(parts[1]) else { return nil }
        let (year, month) = parts[1] == 1 ? (parts[0] - 1, 12) : (parts[0], parts[1] - 1)
        return String(format: "%04d-%02d", year, month)
    }
}

nonisolated enum CurrentMonthWording {
    static func other(_ month: Month, language: AppLanguage = .current) -> String {
        if month.isLeftOut { return language.string("\(month.title(language)) · Left out") }
        let name = monthName(month.key, language: language)
        return month.partial ? language.string("\(name) so far") : name
    }

    /// The month's full name ("November"), in the app's language.
    static func monthName(_ key: String, language: AppLanguage = .current) -> String {
        guard let date = WidgetFormatting.monthDate(key) else { return key }
        let calendar = WidgetFormatting.calendar
        return date.formatted(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale,
                                               calendar: calendar, timeZone: calendar.timeZone).month(.wide))
    }
}
