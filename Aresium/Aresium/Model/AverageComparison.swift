import Foundation

extension MonthlyAverage {
    /// The months this average counts (`months`: finished, not left out, with data from day 7 at the latest), from `bar`
    /// (the dashboard's `barMonths`), oldest first; nil when they are not all there any more (the dashboard changed
    /// meanwhile). A month between them that the average doesn't count is not among them.
    nonisolated func eligible(in bar: [Month]) -> [Month]? {
        let keys = Set(months)
        let counted = bar.filter { keys.contains($0.key) && !$0.partial && !$0.isLeftOut }
        guard !keys.isEmpty, counted.count == keys.count else { return nil }
        return counted
    }

    /// The average a month of `total` over these months, in whole cents (half a cent away from zero): every month
    /// counts, one without money as 0. nil below two months.
    nonisolated static func of(months keys: [String], total: (String) -> Double) -> MonthlyAverage? {
        guard keys.count >= 2, let first = keys.first, let last = keys.last else { return nil }
        return MonthlyAverage(cents: Cents.divided(Cents.sum(keys.map(total)), by: keys.count), count: keys.count,
                              first: first, last: last, months: keys)
    }
}

/// A month's amount against an average a month: "€53 over the average of €369", under it, about it or exactly it. All in
/// whole euros that add up as shown, as overviews show amounts: the difference is the rounded amount less the rounded
/// average (each rounded as `Money.total` rounds it), so €422 against an average of €369 always says €53. "Exactly" only
/// when the two match to the cent; "About" when the shown difference is €0 but the cents differ. `differenceCents`
/// keeps the exact difference.
nonisolated struct AverageComparison: Equatable {
    enum Direction: Equatable { case over, under, about, exactly }

    /// A month is compared once the average counts this many months; months lists show differences from then on too.
    static let leastMonths = 3

    /// The month's amount and the average, in whole euros as shown.
    let amount: String
    let average: String
    /// The shown difference without its sign.
    let difference: String
    /// The shown difference: the rounded amount less the rounded average, in whole euros.
    let differenceEuros: Int
    /// Amount less average, exact, in whole cents.
    let differenceCents: Int
    let direction: Direction
    let words: String

    /// nil while the average is not there (below two months, or still being built), below `leastMonths` months, and for
    /// a month the average does not count (the running month, a left-out month, an earliest month that started after
    /// day 7). `months`: the dashboard's `barMonths`.
    init?(amount: Double, month key: String, average: MonthlyAverage?, months: [Month],
          language: AppLanguage = .current) {
        guard let average, average.count >= Self.leastMonths,
              average.eligible(in: months)?.contains(where: { $0.key == key }) == true else { return nil }
        let cents = Cents.of(amount), shown = Cents.whole(cents), level = Cents.whole(average.cents)
        differenceCents = Cents.clamped(Int128(cents) - Int128(average.cents))
        differenceEuros = shown - level
        self.amount = Money.total(Double(shown), language: language)
        self.average = Money.total(Double(level), language: language)
        difference = Money.total(Double(abs(differenceEuros)), language: language)
        direction = differenceCents == 0 ? .exactly
            : differenceEuros > 0 ? .over : differenceEuros < 0 ? .under : .about
        let gap = difference, mark = self.average
        words = switch direction {
        case .over: language.string("\(gap) over the average of \(mark)")
        case .under: language.string("\(gap) under the average of \(mark)")
        case .about: language.string("About the average of \(mark)")
        case .exactly: language.string("Exactly the average of \(mark)")
        }
    }
}

/// A list of months with each month's amount, its signed difference from the average and a stroke from one shared
/// average line. Amounts and differences are whole euros that add up as shown (the rounded amount less the rounded
/// average, as `AverageComparison` says them); a stroke's length is the exact difference over the largest one in the
/// list. Every month the average counts is a row, also one with €0. A month the average does not count (the running
/// month, a left-out month, an earliest month that started after day 7) shows its amount without a difference or a
/// stroke; a shown difference of €0 has no stroke. Until the average counts `AverageComparison.leastMonths` months
/// (nothing chart-like under three finished months), and while it is built, no row has either; amounts always show.
nonisolated struct DifferenceRows: Equatable {
    struct Row: Equatable, Identifiable {
        /// `YYYY-MM`
        let month: String
        let running: Bool
        let leftOut: Bool
        let amount: Double
        /// Whole euros, as lists show amounts.
        let amountText: String
        /// Amount less average, exact, in whole cents; nil for a month the average does not count, or while the list
        /// shows no differences.
        let differenceCents: Int?
        /// The shown difference: the rounded amount less the rounded average, in whole euros.
        let differenceEuros: Int?
        /// Signed whole euros: "+€50", "−€40", "€0".
        let difference: String?
        /// From the average line, as a part of the list's scale: −1…1, gains positive, from the exact cents; nil for no
        /// stroke (no difference, or one shown as €0).
        let stroke: Double?
        var counts: Bool { differenceCents != nil }
        var id: String { month }
    }

    /// Newest first.
    let rows: [Row]
    /// The average as shown, in whole euros; nil while no row has a difference.
    let average: String?
    /// The largest exact difference in the list (without sign), in cents: the length of a whole stroke. 0: no strokes.
    let scale: Int

    /// `months`: the list's months (any order; shown newest first). `eligibleFrom`: the dashboard's `barMonths`.
    init(months: [Month], amount: (String) -> Double, average: MonthlyAverage?, eligibleFrom bar: [Month],
         language: AppLanguage = .current) {
        let enough = average.flatMap { $0.count >= AverageComparison.leastMonths ? $0 : nil }
        let counted = Set(enough.flatMap { $0.eligible(in: bar) }?.map(\.key) ?? [])
        let mean = enough?.cents ?? 0, level = Cents.whole(mean)
        self.average = counted.isEmpty ? nil : Money.total(Double(level), language: language)
        let figures = months.sorted { $0.key > $1.key }.map { month in
            let value = amount(month.key), cents = Cents.of(value)
            return (month: month, value: value, shown: Cents.whole(cents),
                    exact: counted.contains(month.key) ? Cents.clamped(Int128(cents) - Int128(mean)) : nil)
        }
        let scale = figures.compactMap { $0.exact.map { abs($0) } }.max() ?? 0
        self.scale = scale
        rows = figures.map { figure in
            let printed = figure.exact.map { _ in figure.shown - level }
            return Row(month: figure.month.key, running: figure.month.partial, leftOut: figure.month.isLeftOut,
                       amount: figure.value, amountText: Money.total(Double(figure.shown), language: language),
                       differenceCents: figure.exact, differenceEuros: printed,
                       difference: printed.map { Cents.signed(euros: $0, language: language) },
                       stroke: figure.exact.flatMap { exact in
                           printed == 0 || scale == 0 ? nil : Double(exact) / Double(scale)
                       })
        }
    }
}

extension DashboardStore {
    /// The months a months list shows, as History's does (`ResultMonths`): every counted month and every left-out one.
    var listMonths: [Month] {
        guard let dashboard else { return [] }
        let eligible = Set(dashboard.barMonthKeys)
        return dashboard.months.filter { $0.isLeftOut || eligible.contains($0.key) }
    }

    /// A name's average month on a side (money out for expenses, in for income), over the months the side's average
    /// counts, months without a payment of the name as €0; nil while the average is built and below two months.
    func nameAverage(_ key: String, side: DashboardSide) -> MonthlyAverage? {
        guard let dashboard, let group = nameGroup(key),
              let months = monthlyAverage(side: side)?.eligible(in: dashboard.barMonths) else { return nil }
        return MonthlyAverage.of(months: months.map(\.key)) { group.months[$0]?.amount(side) ?? 0 }
    }

    /// History's months on a side: each month's total against the side's average.
    func differenceRows(side: DashboardSide, language: AppLanguage = .current) -> DifferenceRows {
        DifferenceRows(months: listMonths, amount: { key in
            dashboard?.byMonth[key].map { side == .income ? $0.income : $0.expense } ?? 0
        }, average: monthlyAverage(side: side), eligibleFrom: dashboard?.barMonths ?? [], language: language)
    }

    /// A category's months on a side against its average month (`categoryAverage`).
    func differenceRows(category name: String, side: DashboardSide, language: AppLanguage = .current) -> DifferenceRows {
        DifferenceRows(months: listMonths, amount: { categoryAmount(name, side: side, month: $0) },
                       average: categoryAverage(name, side: side), eligibleFrom: dashboard?.barMonths ?? [],
                       language: language)
    }

    /// A name's months on a side (money out for expenses, in for income) against its average month (`nameAverage`).
    func differenceRows(name key: String, side: DashboardSide, language: AppLanguage = .current) -> DifferenceRows {
        let group = nameGroup(key)
        return DifferenceRows(months: listMonths, amount: { group?.months[$0]?.amount(side) ?? 0 },
                              average: nameAverage(key, side: side), eligibleFrom: dashboard?.barMonths ?? [],
                              language: language)
    }

    /// A category's total in a month on a side, from the month's totals (a left-out month's too, when it has any).
    func categoryAmount(_ name: String, side: DashboardSide, month key: String) -> Double {
        guard let totals = totals(.month(key)) else { return 0 }
        return (side == .income ? totals.incomeBuckets : totals.categories).first { $0.name == name }?.total ?? 0
    }
}

extension PaymentNameAmounts {
    /// Money out for expenses, money in for income.
    nonisolated func amount(_ side: DashboardSide) -> Double { side == .income ? moneyIn : moneyOut }
}
