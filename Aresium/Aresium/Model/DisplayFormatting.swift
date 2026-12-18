import Foundation

enum ChartAxis {
    /// The places (`ChartPoint.index`) whose labels show under a chart `width` wide: every one while none touches its
    /// neighbour, else every second, fifth, … one, and the last. `kept` (the chosen month) is always among them; the
    /// labels it would touch give way, the last too. A label's room is measured where it lies on screen, by its index: a
    /// gap between two places takes its room too.
    static func ticks(_ points: [ChartPoint], width: CGFloat = .infinity, gap: CGFloat = 5,
                      label: (String) -> CGFloat = { _ in 0 }, keeping kept: Int? = nil) -> [Int] {
        let last = points.count - 1
        guard last > 0 else { return points.map(\.index) }
        let span = CGFloat(points[last].index - points[0].index)
        func position(_ a: Int) -> CGFloat {
            span > 0 ? CGFloat(points[a].index - points[0].index) / span : CGFloat(a) / CGFloat(last)
        }
        func touch(_ a: Int, _ b: Int) -> Bool {
            let room = width * abs(position(b) - position(a))
            return room < (label(points[a].label) + label(points[b].label)) / 2 + gap
        }
        var shown = [last]
        let step = points.count <= 12 ? 1 : 5
        for every in stride(from: step, through: last, by: step) {
            var offsets = Array(stride(from: 0, to: last, by: every))
            // The last point's label stays; the one before it goes if it is too near, as 26 beside 30.
            if offsets.count > 1, let before = offsets.last, touch(before, last) { offsets.removeLast() }
            offsets.append(last)
            if !zip(offsets, offsets.dropFirst()).contains(where: touch) {
                shown = offsets
                break
            }
        }
        if let kept, let keptAt = points.firstIndex(where: { $0.index == kept }), !shown.contains(keptAt) {
            shown = (shown.filter { !touch($0, keptAt) } + [keptAt]).sorted()
        }
        return shown.map { points[$0].index }
    }

    /// Labels at given places (each year at its first month) on an axis from `first` to `last` drawn `width` wide: from
    /// the newest back, a label shows only where it keeps clear of the one shown after it, so a year that starts a month
    /// before the next gives way to it.
    static func spaced(_ labels: [Int: String], from first: Int, to last: Int, width: CGFloat, gap: CGFloat = 8,
                       label: (String) -> CGFloat) -> Set<Int> {
        guard last > first else { return Set(labels.keys) }
        func x(_ index: Int) -> CGFloat { width * CGFloat(index - first) / CGFloat(last - first) }
        var shown: [Int] = []
        for index in labels.keys.sorted(by: >) {
            if let after = shown.last, let word = labels[index], let next = labels[after],
               x(after) - x(index) < (label(word) + label(next)) / 2 + gap { continue }
            shown.append(index)
        }
        return Set(shown)
    }

    static func values(_ values: [Double]) -> (domain: ClosedRange<Double>, ticks: [Double]) {
        let highest = max(values.filter(\.isFinite).max() ?? 0, 0)
        let lowest = min(values.filter(\.isFinite).min() ?? 0, 0)
        let span = highest - lowest
        guard span > 0 else { return (0...100, [0]) }
        let step = niceStep(span / 3)
        let top = max((highest / step).rounded(.up) * step, step)
        let bottom = -lowest > span * 0.005 ? lowest - span * 0.04 : 0
        let first = (bottom / step).rounded(.up) * step
        let ticks = stride(from: first, through: top + step / 2, by: step).map { $0 == 0 ? 0 : $0 }
        return (bottom...top, ticks)
    }

    static func niceStep(_ raw: Double) -> Double {
        guard raw > 0, raw.isFinite else { return 1 }
        let magnitude = pow(10, (log10(raw)).rounded(.down))
        return [1, 2, 2.5, 5, 10].map { $0 * magnitude }.first { $0 >= raw * 0.999_999 } ?? 10 * magnitude
    }

    /// The x range for a chart of one point (one month of data, or the first day): a line needs two points, so that one
    /// is drawn as a stem with a dot in the middle of the plot (`SeriesChart`). nil with more points or none: the
    /// chart's own range.
    static func singlePointDomain(_ points: [ChartPoint]) -> ClosedRange<Int>? {
        guard points.count == 1, let index = points.first?.index else { return nil }
        return (index - 1)...(index + 1)
    }
}
