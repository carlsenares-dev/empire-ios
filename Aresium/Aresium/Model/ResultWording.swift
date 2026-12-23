import Foundation

nonisolated enum ResultWording {
    static func month(_ month: Month, language: AppLanguage = .current) -> String {
        guard !month.isLeftOut, !month.partial, let date = WidgetFormatting.monthDate(month.key) else {
            return CurrentMonthWording.other(month, language: language)
        }
        return written(date, language) { $0.month(.wide).year() }
    }

    /// Below half a euro a result reads as nothing: no plus or minus before it.
    private static func isShown(_ result: Double) -> Bool { abs(result) >= 0.5 }

    static func spoken(_ value: Double, language: AppLanguage = .current) -> String {
        let amount = Money.total(abs(value), language: language)
        guard isShown(value) else { return amount }
        return value > 0 ? language.string("plus \(amount)") : language.string("minus \(amount)")
    }

    static func spoken(_ month: Month, result: MonthResult, language: AppLanguage = .current) -> String {
        let name = CurrentMonthWording.other(month, language: language)
        let amount = spoken(result.value, language: language)
        return language.string("\(name), result \(amount)")
    }

    private static func written(_ date: Date, _ language: AppLanguage,
                                _ style: (Date.FormatStyle) -> Date.FormatStyle) -> String {
        let calendar = WidgetFormatting.calendar
        return date.formatted(style(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale,
                                                     calendar: calendar, timeZone: calendar.timeZone)))
    }
}
