import Foundation

/// Only the display data needed by the widgets. Never contains credentials or transaction records.
nonisolated struct WidgetSnapshot: Codable, Equatable {
    struct SpendCategory: Codable, Equatable, Identifiable {
        let name: String
        let icon: String
        let color: String
        let total: Double
        var id: String { name }
    }

    let monthKey: String
    let monthLabel: String
    let daysInMonth: Int
    let dayExpenseRunning: [Double]
    let expense: Double
    let newestTransactionDate: String?
    let categories: [SpendCategory]
    let phone: Bool
    /// The month's income and result (`Totals.result`); nil in a snapshot saved before the widgets had them.
    let income: Double?
    let result: Double?
    /// Saved through the lock's open gate (`WidgetGate`, build 44 on): the app saves amounts only while it knows there
    /// is no lock. False in an earlier build's snapshot, which may be left from before a lock was turned on: the
    /// widgets show none of its amounts (`WidgetSnapshotStore.shown`).
    let gated: Bool
    /// The code of the currency the amounts are in; nil for euros, also in every file saved before there were others.
    let currency: String?

    /// The widgets write the amounts in this one, never in `HomeCurrency.current`: they run beside the app. A code that
    /// is none can't be read (`init(from:)`), so nothing else is ever taken for euros.
    var homeCurrency: HomeCurrency { currency.flatMap { HomeCurrency($0) } ?? .euro }

    init?(dashboard: Dashboard) {
        guard let month = dashboard.barMonths.last, let data = dashboard.byMonth[month.key],
              let date = WidgetFormatting.monthDate(month.key),
              let days = WidgetFormatting.calendar.range(of: .day, in: .month, for: date)?.count else { return nil }
        monthKey = month.key
        monthLabel = month.title()
        daysInMonth = days
        dayExpenseRunning = data.dayExpenseRunning
        expense = data.expense
        income = data.income
        result = Totals.result(income: data.income, expense: data.expense)
        phone = true
        gated = true
        currency = dashboard.homeCurrency == .euro ? nil : dashboard.homeCurrency.code
        newestTransactionDate = dashboard.transactions.map(\.date).max()
        categories = dashboard.categories.filter { $0.kind == .spend }.map { category in
            SpendCategory(name: category.name, icon: category.icon, color: category.color,
                          total: data.categories.first { $0.name == category.name }?.total ?? 0)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case monthKey, monthLabel, daysInMonth, dayExpenseRunning, expense, newestTransactionDate, categories,
             phone, income, result, gated, currency
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        monthKey = try container.decode(String.self, forKey: .monthKey)
        monthLabel = try container.decode(String.self, forKey: .monthLabel)
        daysInMonth = try container.decode(Int.self, forKey: .daysInMonth)
        dayExpenseRunning = try container.decode([Double].self, forKey: .dayExpenseRunning)
        expense = try container.decode(Double.self, forKey: .expense)
        newestTransactionDate = try container.decodeIfPresent(String.self, forKey: .newestTransactionDate)
        categories = try container.decode([SpendCategory].self, forKey: .categories)
        phone = try container.decodeIfPresent(Bool.self, forKey: .phone) ?? false
        income = try container.decodeIfPresent(Double.self, forKey: .income)
        result = try container.decodeIfPresent(Double.self, forKey: .result)
        gated = try container.decodeIfPresent(Bool.self, forKey: .gated) ?? false
        currency = try container.decodeIfPresent(String.self, forKey: .currency)
        guard currency.map({ HomeCurrency($0) != nil }) ?? true else {
            throw DecodingError.dataCorruptedError(forKey: .currency, in: container,
                                                   debugDescription: "amounts in a currency this version doesn't know")
        }
    }

    /// Reserve an available named default before filling missing slots. Never default to Rent.
    var defaultCategoryNames: [String] {
        let preferred = ["Groceries", "Drogerie"]
        let available = Set(categories.map(\.name))
        let reserved = Set(preferred.filter { available.contains($0) })
        let fallback = categories.filter { $0.name != "Rent" && !reserved.contains($0.name) }
            .sorted { $0.total == $1.total ? $0.name < $1.name : $0.total > $1.total }
        var remaining = fallback.map(\.name)
        return preferred.compactMap { name in
            if available.contains(name) { return name }
            return remaining.isEmpty ? nil : remaining.removeFirst()
        }
    }

    func category(named name: String?) -> SpendCategory? {
        categories.first { $0.name == name }
    }

    static var sample: WidgetSnapshot? { try? WidgetSnapshot(dashboard: Dashboard.sample()) }
}

/// The statement's numbers a widget may show: none while Aresium's lock is on, none from a month the calendar has left
/// (the widget says so instead, `WidgetMonthNote`), none from a snapshot saved before it had income and the result.
nonisolated struct WidgetStatement: Equatable {
    let expense: Double
    let income: Double
    let result: Double

    init?(snapshot: WidgetSnapshot?, locked: Bool, now: Date, calendar: Calendar) {
        guard !locked, let snapshot, let income = snapshot.income, let result = snapshot.result,
              WidgetMonthNote(snapshot: snapshot, now: now, calendar: calendar) == nil else { return nil }
        expense = snapshot.expense
        self.income = income
        self.result = result
    }
}

/// A note replaces saved amounts only when the device's calendar month is newer.
nonisolated struct WidgetMonthNote: Equatable {
    let monthLabel: String
    let message: String
    let lastData: String?

    init?(snapshot: WidgetSnapshot, now: Date, calendar: Calendar) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM"
        guard snapshot.monthKey < formatter.string(from: now) else { return nil }
        formatter.locale = AppLanguage.current.locale
        formatter.setLocalizedDateFormatFromTemplate("MMMMyyyy")
        monthLabel = formatter.string(from: now)
        formatter.setLocalizedDateFormatFromTemplate("MMMM")
        message = String(localized: LocalizedStringResource("Nothing imported for \(formatter.string(from: now)) yet",
                                                            table: "AresiumShared",
                                                            locale: .appLanguage))
        lastData = WidgetFormatting.lastData(snapshot.newestTransactionDate)
    }
}

nonisolated enum WidgetFormatting {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    static func monthDate(_ key: String) -> Date? { date(key + "-01") }

    static func date(_ value: String) -> Date? { days.date(from: value) }

    /// One for all: making it costs far more than reading a day with it, and a start screen reads dozens.
    private static let days: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        return formatter
    }()

    static func freshness(_ value: String?) -> String? {
        transactionDateLabel(value).map { String(localized: LocalizedStringResource("up to \($0)",
                                                                                    table: "AresiumShared",
                                                                                    locale: .appLanguage)) }
    }

    static func lastData(_ value: String?) -> String? {
        transactionDateLabel(value).map { String(localized: LocalizedStringResource("last data \($0)",
                                                                                    table: "AresiumShared",
                                                                                    locale: .appLanguage)) }
    }

    private static func transactionDateLabel(_ value: String?) -> String? {
        guard let value, let date = date(value) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.current.locale
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("dMMM")
        return formatter.string(from: date)
    }
}
