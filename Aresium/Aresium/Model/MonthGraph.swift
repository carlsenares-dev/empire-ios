import Foundation

/// A chrome line over months (a category's page): the months' points as the dashboard's month graphs have them
/// (`ChartPoint`, a gap where a month is not counted, the running month last), the chosen month's point, and two grid
/// lines with round values.
struct MonthGraph: Equatable {
    let points: [ChartPoint]
    /// The chosen month's point (its `index`); nil when it has none (a month left out).
    let chosen: Int?
    /// The plot's top: above the highest point, with room for the dot.
    let top: Double
    /// The two grid lines' values, lowest first; none for a graph without money.
    let grid: [Double]

    init(points: [ChartPoint], chosen: Int?) {
        self.points = points
        self.chosen = points.contains { $0.index == chosen } ? chosen : nil
        (top, grid) = Self.scale(points.map(\.value))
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

    static func == (one: MonthGraph, other: MonthGraph) -> Bool {
        one.chosen == other.chosen && one.top == other.top && one.grid == other.grid
            && one.points.map(\.index) == other.points.map(\.index) && one.points.map(\.value) == other.points.map(\.value)
            && one.points.map(\.segment) == other.points.map(\.segment) && one.points.map(\.running) == other.points.map(\.running)
    }

    /// The finished stretch of each segment (a line), and the running month's dashes from the point before it.
    var stretches: [ChartStretches.Segment] { ChartStretches.segments(points) }
}
