import Foundation

/// The split bar's parts, from a page's category rows (pure, so tests pin it): each category's share of the total in the
/// rows' order, the ones under `smallest` together in one last grey part, so the bar shows no slivers.
struct SplitShares {
    struct Segment: Equatable {
        let id: String
        /// The category's stored colour; nil for the small ones together.
        let color: String?
        let fraction: Double
        /// Its place among the coloured parts (red mode's steps).
        let order: Int
    }

    static let smallest = 0.02

    let segments: [Segment]
    /// One label per row, including those grouped into Others in the bar.
    let labels: [String]
    private let language: AppLanguage
    private let percent: FloatingPointFormatStyle<Double>.Percent

    init(_ rows: [DisplayRow], language: AppLanguage = .current) {
        self.language = language
        let style = FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0)).locale(language.locale)
        percent = style
        let total = rows.reduce(0) { $0 + max($1.total, 0) }
        var parts: [Segment] = []
        var labels: [String] = []
        var rest = 0.0
        for row in rows {
            let fraction = total > 0 ? max(row.total, 0) / total : 0
            labels.append(fraction > 0 && fraction < 0.01 ? "<" + 0.01.formatted(style) : fraction.formatted(style))
            if fraction < Self.smallest {
                rest += fraction
            } else {
                parts.append(Segment(id: row.category.name, color: row.category.color, fraction: fraction, order: parts.count))
            }
        }
        if rest > 0 { parts.append(Segment(id: "", color: nil, fraction: rest, order: parts.count)) }
        self.segments = parts
        self.labels = labels
    }

    /// VoiceOver reads the bar in order, with the smaller categories together.
    func spoken() -> String {
        segments.map { segment in
            let share = segment.fraction.formatted(percent)
            if segment.color == nil { return language.string("Others \(share)") }
            return "\(CategoryName.shown(segment.id, language: language)) \(share)"
        }.joined(separator: ", ")
    }
}
