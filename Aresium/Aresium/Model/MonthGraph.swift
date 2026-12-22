import Foundation

/// A chrome line over months (a category's page, History, an account's balances): the months' points as the
/// dashboard's month graphs have them (`ChartPoint`, a gap where a month is not counted, the running month last), every
/// month under the line, the chosen month's point, and two grid lines with round values (a balance below 0: a line at
/// every step either side).
struct MonthGraph: Equatable {
    let points: [ChartPoint]
    /// The chosen month's point (its `index`); nil when it has none (a month left out, a balance unknown).
    let chosen: Int?
    /// Every month under the line, oldest first, a point or not: the graph's range and its months' labels, so a month
    /// without a point keeps its place and its name, at either end too (`ChartPoint.value` unused).
    let axis: [ChartPoint]
    /// The chosen month's place among `axis`, with a point or not: its label in ink.
    let marked: Int?
    /// The plot's bottom: 0, or below the lowest point where one is below 0 (an account's balance).
    let bottom: Double
    /// The plot's top: above the highest point, with room for the dot.
    let top: Double
    /// The grid lines' values, lowest first; none for a graph without money.
    let grid: [Double]
    /// The axis's labels where they are set, by the axis point's `index` (History over every year: each year at its
    /// first month), in place of the month names the width leaves room for; nil: those.
    var labels: [Int: String]? = nil

    /// `axis`: every month under the line (nil: the points' months).
    init(points: [ChartPoint], chosen: Int?, axis: [ChartPoint]? = nil) {
        self.points = points
        self.chosen = points.contains { $0.index == chosen } ? chosen : nil
        let axis = axis ?? points
        self.axis = axis
        marked = axis.contains { $0.index == chosen } ? chosen : nil
        let values = points.map(\.value)
        if values.contains(where: { $0.isFinite && $0 < 0 }) {
            (bottom, top, grid) = Self.signedScale(values)
        } else {
            bottom = 0
            (top, grid) = Self.scale(values)
        }
    }

    /// More months than this under the line and the axis names years: month names alone would repeat without saying
    /// which year.
    static let monthsBeforeYears = 25

    /// The points from the first with money in it: the months before it say only that the category or name was not there
    /// yet, and would flatten the line and the average (all of them where none has money).
    static func fromFirstMoney(_ points: [ChartPoint]) -> [ChartPoint] {
        guard let first = points.firstIndex(where: { $0.value.isFinite && $0.value != 0 }) else { return points }
        return Array(points[first...])
    }

    /// The axis's labels: nil (each month's short name, as many as fit) up to about two years; over a longer span each
    /// year at its first month (`DashboardStore.yearLabels`); `month`: the `YYYY-MM` key at an axis point's index.
    static func labels(_ axis: [ChartPoint], month: (Int) -> String?) -> [Int: String]? {
        guard let first = axis.first?.index, let last = axis.last?.index, last - first + 1 >= monthsBeforeYears
        else { return nil }
        return DashboardStore.yearLabels(axis.map { (index: $0.index, month: month($0.index)) })
    }

    /// Two round grid lines for values up to the highest, and the plot's top: the step is the roundest number (1, 2,
    /// 2.5 or 5 times a power of ten) at or above the highest over 2.2, so the upper line lies near the top. The top
    /// leaves at least a tenth above the highest and a twentieth above the upper line, rounded up to half a step (422:
    /// lines at 200 and 400, top 500).
    static func scale(_ values: [Double], currency: HomeCurrency = .current) -> (top: Double, grid: [Double]) {
        let highest = values.filter(\.isFinite).max() ?? 0
        guard highest > 0 else { return (1, []) }
        let step = step(over: highest, currency)
        let half = step / 2
        return ((max(highest * 1.1, 2 * step * 1.05) / half).rounded(.up) * half, [step, 2 * step])
    }

    /// The scale where a value lies below 0: the step from the whole span (the roundest number at or above it over
    /// 2.2), the bottom and the top a tenth of the span past the lowest and the highest (the top at least 0), each rounded
    /// out to half a step, and a grid line at every step between them but 0, which the base line marks.
    static func signedScale(_ values: [Double], currency: HomeCurrency = .current)
        -> (bottom: Double, top: Double, grid: [Double]) {
        let finite = values.filter(\.isFinite)
        let lowest = min(finite.min() ?? 0, 0), highest = max(finite.max() ?? 0, 0)
        let span = highest - lowest
        guard span > 0 else { return (0, 1, []) }
        let step = step(over: span, currency)
        let half = step / 2
        let bottom = ((lowest - span * 0.1) / half).rounded(.down) * half
        let top = highest > 0 ? ((highest + span * 0.1) / half).rounded(.up) * half : 0
        let lines = Int((bottom / step).rounded(.up))...Int((top / step).rounded(.down))
        return (bottom, top, lines.filter { $0 != 0 }.map { Double($0) * step })
    }

    /// The grid's step for a graph `span` high: the roundest number at or above it over 2.2, at least the smallest step.
    /// Without decimals it is a whole number too (3 instead of 2.5), since a line can't say it lies between two units.
    private static func step(over span: Double, _ currency: HomeCurrency) -> Double {
        let step = max(ChartAxis.niceStep(span / 2.2), leastStep(currency))
        return currency.decimals == 0 ? step.rounded(.up) : step
    }

    /// The smallest grid step: a cent, or a whole unit without decimals, so two lines never read the same amount.
    static func leastStep(_ currency: HomeCurrency = .current) -> Double { currency.decimals == 0 ? 1 : 0.01 }

    /// The grid lines' labels show cents: a line lies off a whole unit (a step of 2.5 or below 1). Never without decimals.
    var gridShowsCents: Bool { HomeCurrency.current.decimals > 0 && grid.contains { Cents.of($0) % 100 != 0 } }

    /// A grid line's label: in whole units, or with cents where a line lies off a whole one (`gridShowsCents`), so no
    /// two lines read the same; below 0 with the minus before the amount, as a balance shows it ("−€1,000").
    func gridLabel(_ value: Double, language: AppLanguage = .current) -> String {
        gridShowsCents ? AccountsPage.preciseBalance(Cents.of(value), language: language)
            : AccountsPage.balance(Cents.of(value), language: language)
    }

    /// A point's amount as VoiceOver reads it: whole units, cents under one, below 0 with the minus before the amount,
    /// as a balance shows it.
    nonisolated static func amount(_ value: Double, language: AppLanguage = .current) -> String {
        AccountsPage.balance(Cents.of(value), language: language)
    }

    /// A point's amount on the chip a held finger reads: with cents, the minus before the amount.
    nonisolated static func preciseAmount(_ value: Double, language: AppLanguage = .current) -> String {
        AccountsPage.preciseBalance(Cents.of(value), language: language)
    }

    static func == (one: MonthGraph, other: MonthGraph) -> Bool {
        one.chosen == other.chosen && one.bottom == other.bottom && one.top == other.top && one.grid == other.grid
            && one.points.map(\.index) == other.points.map(\.index) && one.points.map(\.value) == other.points.map(\.value)
            && one.points.map(\.segment) == other.points.map(\.segment) && one.points.map(\.running) == other.points.map(\.running)
            && one.marked == other.marked && one.axis.map(\.index) == other.axis.map(\.index)
            && one.axis.map(\.label) == other.axis.map(\.label) && one.labels == other.labels
    }

    /// The finished stretch of each segment (a line), and the running month's dashes from the point before it.
    var stretches: [ChartStretches.Segment] { ChartStretches.segments(points) }
}
