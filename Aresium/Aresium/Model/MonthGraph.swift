import Foundation

/// A chrome line over months (a category's page, History, an account's balances): the months' points as the
/// dashboard's month graphs have them (`ChartPoint`, a gap where a month is not counted, the running month last), the
/// chosen month's point, and two grid lines with round values (a balance below 0: a line at every step either side).
struct MonthGraph: Equatable {
    let points: [ChartPoint]
    /// The chosen month's point (its `index`); nil when it has none (a month left out).
    let chosen: Int?
    /// The plot's bottom: 0, or below the lowest point where one is below 0 (an account's balance).
    let bottom: Double
    /// The plot's top: above the highest point, with room for the dot.
    let top: Double
    /// The grid lines' values, lowest first; none for a graph without money.
    let grid: [Double]

    init(points: [ChartPoint], chosen: Int?) {
        self.points = points
        self.chosen = points.contains { $0.index == chosen } ? chosen : nil
        let values = points.map(\.value)
        if values.contains(where: { $0.isFinite && $0 < 0 }) {
            (bottom, top, grid) = Self.signedScale(values)
        } else {
            bottom = 0
            (top, grid) = Self.scale(values)
        }
    }

    /// Two round grid lines for values up to the highest, and the plot's top: the step is the roundest number (1, 2,
    /// 2.5 or 5 times a power of ten) at or above the highest over 2.2, so the upper line lies near the top. The top
    /// leaves at least a tenth above the highest and a twentieth above the upper line, rounded up to half a step (422:
    /// lines at 200 and 400, top 500).
    static func scale(_ values: [Double]) -> (top: Double, grid: [Double]) {
        let highest = values.filter(\.isFinite).max() ?? 0
        guard highest > 0 else { return (1, []) }
        let step = ChartAxis.niceStep(highest / 2.2)
        let half = step / 2
        return ((max(highest * 1.1, 2 * step * 1.05) / half).rounded(.up) * half, [step, 2 * step])
    }

    /// The scale where a value lies below 0: the step from the whole span (the roundest number at or above it over
    /// 2.2), the bottom and the top a tenth of the span past the lowest and the highest (the top at least 0), each rounded
    /// out to half a step, and a grid line at every step between them but 0, which the base line marks.
    static func signedScale(_ values: [Double]) -> (bottom: Double, top: Double, grid: [Double]) {
        let finite = values.filter(\.isFinite)
        let lowest = min(finite.min() ?? 0, 0), highest = max(finite.max() ?? 0, 0)
        let span = highest - lowest
        guard span > 0 else { return (0, 1, []) }
        let step = ChartAxis.niceStep(span / 2.2)
        let half = step / 2
        let bottom = ((lowest - span * 0.1) / half).rounded(.down) * half
        let top = highest > 0 ? ((highest + span * 0.1) / half).rounded(.up) * half : 0
        let lines = Int((bottom / step).rounded(.up))...Int((top / step).rounded(.down))
        return (bottom, top, lines.filter { $0 != 0 }.map { Double($0) * step })
    }

    static func == (one: MonthGraph, other: MonthGraph) -> Bool {
        one.chosen == other.chosen && one.bottom == other.bottom && one.top == other.top && one.grid == other.grid
            && one.points.map(\.index) == other.points.map(\.index) && one.points.map(\.value) == other.points.map(\.value)
            && one.points.map(\.segment) == other.points.map(\.segment) && one.points.map(\.running) == other.points.map(\.running)
    }

    /// The finished stretch of each segment (a line), and the running month's dashes from the point before it.
    var stretches: [ChartStretches.Segment] { ChartStretches.segments(points) }
}
