import Foundation

/// What one name (a shop or a person) came to over a period: money spent and received there, from the name's months
/// (`PaymentNameGroup.months`, which add up each payment's counted amount, so money paid back comes off when it is taken
/// off the totals), and its average month on each side over the period's months the monthly average counts (the
/// engine's rule), months without a payment of the name as €0.
nonisolated struct NamePeriod: Equatable {
    /// The period's months (`YYYY-MM`), oldest first.
    let months: [String]
    let spent: Double
    let received: Double
    /// nil below two counted months in the period, and while the average is built.
    let spentAverage: MonthlyAverage?
    let receivedAverage: MonthlyAverage?

    /// `months`: the period's months; `counted`: the months the side's average counts (nil while it is built).
    init(group: PaymentNameGroup, months: [String], counted: [DashboardSide: [String]]) {
        let period = months.sorted(), inPeriod = Set(period)
        func sum(_ side: DashboardSide) -> Double {
            Double(Cents.sum(period.map { group.months[$0]?.amount(side) ?? 0 })) / 100
        }
        func average(_ side: DashboardSide) -> MonthlyAverage? {
            guard let counted = counted[side] else { return nil }
            return MonthlyAverage.of(months: counted.filter(inPeriod.contains)) { group.months[$0]?.amount(side) ?? 0 }
        }
        self.months = period
        spent = sum(.expenses)
        received = sum(.income)
        spentAverage = average(.expenses)
        receivedAverage = average(.income)
    }
}

/// Shops and people by money over the 12 calendar months that end with the newest month with data (the running month
/// included): ranked by money out; names with only money in follow, ranked by money in; ties by name. Each row says
/// which side it was ranked by. Counted amounts, as the name's page adds them up.
nonisolated struct NameRanking: Equatable {
    struct Row: Equatable, Identifiable {
        let key: String
        /// As its newest payment shows it.
        let name: String
        /// The newest payment's category, as named by the dashboard.
        let categoryName: String
        /// Ranked by money out (`.expenses`) or, with only money in, by money in (`.income`).
        let side: DashboardSide
        /// On that side, in the window.
        let amount: Double
        let moneyOut: Double
        let moneyIn: Double
        var id: String { key }

        /// "€1,234 spent", "€300 received".
        func words(language: AppLanguage = .current) -> String {
            let money = Money.total(amount, language: language)
            return side == .expenses ? language.string("\(money) spent") : language.string("\(money) received")
        }
    }

    static let months = 12
    /// How many History shows.
    static let topCount = 5

    /// The window's months, oldest first; empty without data.
    let window: [String]
    let rows: [Row]
    var top: [Row] { Array(rows.prefix(Self.topCount)) }

    /// `newest`: the newest month with data (`YYYY-MM`).
    init(groups: [String: PaymentNameGroup], newest: String?) {
        var window: [String] = []
        var month = newest
        while let key = month, window.count < Self.months {
            window.insert(key, at: 0)
            month = CurrentMonth.monthBefore(key)
        }
        self.window = window
        rows = groups.compactMap { key, group -> Row? in
            guard let newest = group.rows.first else { return nil }
            let out = Cents.sum(window.map { group.months[$0]?.moneyOut ?? 0 })
            let incoming = Cents.sum(window.map { group.months[$0]?.moneyIn ?? 0 })
            guard out > 0 || incoming > 0 else { return nil }
            let side: DashboardSide = out > 0 ? .expenses : .income
            return Row(key: key, name: newest.place, categoryName: newest.categoryName, side: side,
                       amount: Double(out > 0 ? out : incoming) / 100, moneyOut: Double(out) / 100,
                       moneyIn: Double(incoming) / 100)
        }
        .sorted { first, second in
            if first.side != second.side { return first.side == .expenses }
            if first.amount != second.amount { return first.amount > second.amount }
            let names = first.name.compare(second.name, options: [.caseInsensitive, .diacriticInsensitive])
            return names == .orderedSame ? first.key < second.key : names == .orderedAscending
        }
    }
}

extension DashboardStore {
    /// A name's spending and income over a period (its first and last month, `YYYY-MM`; nil: every month), with its
    /// average month on each side; nil for a name the dashboard doesn't have.
    func namePeriod(_ key: String, months period: ClosedRange<String>? = nil) -> NamePeriod? {
        guard let dashboard, let group = nameGroup(key) else { return nil }
        let months = dashboard.months.map(\.key).filter { period?.contains($0) ?? true }
        var counted: [DashboardSide: [String]] = [:]
        for side in DashboardSide.allCases {
            counted[side] = monthlyAverage(side: side)?.eligible(in: dashboard.barMonths)?.map(\.key)
        }
        return NamePeriod(group: group, months: months, counted: counted)
    }

    /// Shops and people by money over the 12 months that end with the newest month with data: the newest month the
    /// dashboard offers (`selectableMonths`), so also a left-out month that has a result of its own (cash entries,
    /// receipts). nil before the dashboard is there and for a dashboard without name groups (one not built on the
    /// phone). Built once per dashboard.
    var nameRanking: NameRanking? {
        guard let dashboard, let groups = dashboard.nameGroups else { return nil }
        if let builtNameRanking, builtNameRanking.revision == revision { return builtNameRanking.ranking }
        let ranking = NameRanking(groups: groups, newest: dashboard.selectableMonths.last?.key)
        builtNameRanking = (revision, ranking)
        return ranking
    }
}
