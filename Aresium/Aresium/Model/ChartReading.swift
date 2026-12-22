import Foundation
import os

enum ChartReading {
    static let holdDuration: TimeInterval = 0.25
    /// How far the finger may wander during the hold and still read (UIKit's own default for a long press).
    static let holdMovement: CGFloat = 10
    #if DEBUG
    private static let log = Logger(subsystem: "de.ares-empire.aresium", category: "graph")

    /// What the chip shows now (nil: it went), for the real-touch checks, which read it from the log (debug level,
    /// category `graph`).
    static func logReading(_ point: ChartPoint?) {
        let shown = point.map { line($0) } ?? "none"
        log.debug("reading \(shown, privacy: .public)")
    }
    #endif

    /// The point nearest to `x`, a place on the chart's index scale (what the chart reads at the finger): halfway between
    /// two points goes to the later one, and a finger beyond either end stays on the first or the last point. nil only
    /// for a graph without points.
    static func nearest(to x: Double, in points: [ChartPoint]) -> ChartPoint? {
        guard !x.isNaN else { return nil }
        return points.min { first, second in
            let one = abs(Double(first.index) - x), other = abs(Double(second.index) - x)
            return one == other ? first.index > second.index : one < other
        }
    }

    /// The month a tap at `x` (as for `nearest`) chooses, by its place on the index scale. On the plot: the nearest
    /// point's. Under it, on the months' initials: the month standing there, a point or not, so a month without one is
    /// never taken for its neighbour; halfway between two months goes to the later one, and a tap beyond either end of
    /// `axis` stays on its first or last month. nil without a month to choose.
    static func tapped(at x: Double, onInitials: Bool, points: [ChartPoint], axis: [ChartPoint]) -> Int? {
        guard onInitials else { return nearest(to: x, in: points)?.index }
        guard !x.isNaN, let first = axis.first?.index, let last = axis.last?.index else { return nil }
        return Int(min(max((x + 0.5).rounded(.down), Double(first)), Double(last)))
    }

    static func chip(_ point: ChartPoint, signed: Bool = false, currency: HomeCurrency = .current,
                     language: AppLanguage = .current) -> (title: String, amount: String) {
        guard signed, abs(point.value) >= currency.smallestShown else {
            return (point.title, Money.precise(point.value, currency: currency, language: language))
        }
        return (point.title, (point.value < 0 ? "−" : "+")
            + Money.precise(abs(point.value), currency: currency, language: language))
    }

    static func line(_ point: ChartPoint, currency: HomeCurrency = .current, language: AppLanguage = .current) -> String {
        let chip = chip(point, currency: currency, language: language)
        return chip.title + ", " + chip.amount
    }

    /// The days of a month (`key` "YYYY-MM") as the chip names them, the first day first: "Thu 1 Oct", "Fri 2 Oct", …
    /// / "Do. 1. Okt.", …; `count` of them (the dashboard's days of that month). The month's first day is read once, so a
    /// page's graph costs one date and one format, not one per day. The day numbers alone when the key is not a month.
    static func dayTitles(month key: String, count: Int, language: AppLanguage = .current) -> [String] {
        let calendar = WidgetFormatting.calendar
        guard count > 0 else { return [] }
        guard let first = WidgetFormatting.monthDate(key) else { return (1...count).map(String.init) }
        let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale, calendar: calendar,
                                     timeZone: calendar.timeZone).weekday(.abbreviated).day().month(.abbreviated)
        return (0..<count).map { offset in
            calendar.date(byAdding: .day, value: offset, to: first).map { $0.formatted(style) } ?? String(offset + 1)
        }
    }
}

/// Keep unknown balances out of the plot, without joining the known stretches on either side.
nonisolated enum ChartBalances {
    static func points(_ values: [Double?], make: (Int, Double, Int) -> ChartPoint) -> [ChartPoint] {
        var segment = 0
        return values.enumerated().compactMap { index, value in
            guard let value else { segment += 1; return nil }
            return make(index, value, segment)
        }
    }
}
