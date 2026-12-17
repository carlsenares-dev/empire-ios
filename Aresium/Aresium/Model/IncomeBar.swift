import Foundation

/// The month page's bar: a side's money measured against the month's income. On Expenses the bar is the income, filled
/// by what was spent (the largest categories, then the rest) and empty for what is left; spent beyond the income it is
/// full. In a month without income it is the expenses alone. On Income it is the income, split by its sources.
///
/// Every figure is in cents from the side's counted totals (`Totals.income`, `Totals.expense`, which count a payment
/// once), never from a sum of the rows: a payment can sit in more than one category or income source. The rows split
/// the bar only when they add up to the side's total exactly; otherwise the side is one plain piece.
nonisolated struct IncomeBar: Equatable {
    /// A category (or income source) of the side, as the bar reads it.
    struct Row: Equatable {
        /// The category's name on the dashboard.
        let name: String
        let cents: Int
        /// The category's stored colour (`CategoryHue`).
        let color: String?
    }

    /// What a piece of the bar stands for.
    enum Part: Hashable {
        /// One of the four largest categories (or income sources), by its name on the dashboard.
        case category(String)
        /// The categories after the four largest, together.
        case rest
        /// The whole side in one plain piece: its rows do not add up to its total.
        case whole
    }

    struct Segment: Equatable, Identifiable {
        let part: Part
        let cents: Int
        /// Its width as a part of the whole bar.
        let fraction: Double
        /// The largest category 0, the next 1, …; nil for the rest and the whole.
        let rank: Int?
        /// The category's stored colour; nil for the rest and the whole.
        let color: String?
        var id: Part { part }
    }

    /// The words under the bar.
    enum Caption: Equatable {
        /// Spent no more than came in: the share of the income spent ("65 %") and what is left ("€897").
        case left(spent: String, left: String)
        /// Spent more than came in: the share of the income spent ("112 %") and how much more ("€123").
        case over(spent: String, over: String)
        /// Spending in a month without income: the bar is the expenses alone.
        case noIncome
        /// The income side: its sources; no words.
        case none
    }

    /// How many categories get a piece of their own; the rest share one.
    static let largest = 4

    let segments: [Segment]
    /// The part left empty: the income not spent (0 when all of it or more was spent, and on the income side).
    let empty: Double
    let caption: Caption

    /// The bar of `side` for a month whose counted income and expenses are `income` and `expenses` cents; `rows` the
    /// side's categories (or income sources) with their cents. Amounts in whole euros, or with cents where the month's
    /// statement shows cents (`withCents`). nil where there is nothing to measure: no income on the income side; no
    /// spending and no income on the expenses side.
    init?(side: DashboardSide, income: Int, expenses: Int, rows: [Row], withCents: Bool,
          language: AppLanguage = .current) {
        let whole: Int, scale: Int
        switch side {
        case .income:
            guard income > 0 else { return nil }
            whole = income
            scale = income
            empty = 0
            caption = .none
        case .expenses:
            let spent = max(expenses, 0)
            if income > 0 {
                whole = spent
                scale = max(income, spent)
                empty = Double(income - min(spent, income)) / Double(income)
                let share = spent == 0 ? 0.0.formatted(Self.percent(language))
                    : ExpenseShares.label(Int128(spent), of: Int128(income), language: language)
                // The words follow the amount as shown: a difference that rounds to nothing is nothing left, never
                // "€0 more than came in".
                let rest = Int128(income) - Int128(spent)
                let shownRest = withCents ? rest : Int128(Cents.euros(Cents.clamped(rest)))
                caption = shownRest >= 0
                    ? .left(spent: share, left: Self.amount(max(rest, 0), withCents: withCents, language: language))
                    : .over(spent: share, over: Self.amount(-rest, withCents: withCents, language: language))
            } else {
                guard spent > 0 else { return nil }
                whole = spent
                scale = spent
                empty = 0
                caption = .noIncome
            }
        }
        segments = whole > 0 ? Self.segments(rows, whole: whole, scale: scale) : []
    }

    /// The pieces of `whole` over a bar of `scale` cents: the four largest rows and the rest, when the rows add up to
    /// `whole` exactly with none below zero; else `whole` as one piece.
    static func segments(_ rows: [Row], whole: Int, scale: Int) -> [Segment] {
        func fraction(_ cents: Int) -> Double { Double(cents) / Double(scale) }
        let adds = rows.allSatisfy { $0.cents >= 0 } && rows.reduce(Int128(0)) { $0 + Int128($1.cents) } == Int128(whole)
        guard adds else { return [Segment(part: .whole, cents: whole, fraction: fraction(whole), rank: nil, color: nil)] }
        // Largest first; equal ones keep the dashboard's order.
        let ordered = rows.enumerated().filter { $0.element.cents > 0 }
            .sorted { $0.element.cents != $1.element.cents ? $0.element.cents > $1.element.cents : $0.offset < $1.offset }
            .map(\.element)
        var segments = ordered.prefix(largest).enumerated().map { rank, row in
            Segment(part: .category(row.name), cents: row.cents, fraction: fraction(row.cents), rank: rank, color: row.color)
        }
        let rest = whole - segments.reduce(0) { $0 + $1.cents }
        if rest > 0 { segments.append(Segment(part: .rest, cents: rest, fraction: fraction(rest), rank: nil, color: nil)) }
        return segments
    }

    /// The pieces' widths and the empty part's in a bar `width` wide with `gap` between pieces: each piece at least
    /// `least` wide (so a small category still shows), the others sharing the rest in proportion; the empty part as wide
    /// as its share of the bar.
    func widths(in width: Double, gap: Double, least: Double) -> (segments: [Double], empty: Double) {
        let pieces = segments.count + (empty > 0 ? 1 : 0)
        let room = max(0, width - gap * Double(max(pieces - 1, 0)))
        let emptyWidth = segments.isEmpty ? room : room * empty
        return (Self.fit(segments.map(\.fraction), into: room - emptyWidth, least: least), emptyWidth)
    }

    /// `weights` in proportion over `room`, none below `least` while all fit at that.
    static func fit(_ weights: [Double], into room: Double, least: Double) -> [Double] {
        let total = weights.reduce(0, +)
        guard total > 0, room > 0 else { return weights.map { _ in 0 } }
        guard room > least * Double(weights.count) else { return weights.map { room * $0 / total } }
        var floored = Set<Int>()
        while true {
            let free = room - least * Double(floored.count)
            let share = weights.indices.filter { !floored.contains($0) }.reduce(0) { $0 + weights[$1] }
            let widths = weights.indices.map { floored.contains($0) ? least : free * weights[$0] / share }
            guard let small = weights.indices.first(where: { !floored.contains($0) && widths[$0] < least }) else {
                return widths
            }
            floored.insert(small)
        }
    }

    private static func percent(_ language: AppLanguage) -> FloatingPointFormatStyle<Double>.Percent {
        FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0)).locale(language.locale)
    }

    private static func amount(_ cents: Int128, withCents: Bool, language: AppLanguage) -> String {
        Cents.unsigned(Cents.clamped(cents), withCents: withCents, language: language)
    }
}

/// The bar's words in full, as VoiceOver reads them and the tests pin them; the page sets the figure in them apart.
nonisolated enum IncomeBarWording {
    /// "65 % of your income spent".
    static func spent(_ share: String, language: AppLanguage = .current) -> String {
        language.string("\(share) of your income spent")
    }

    /// "€897 left".
    static func left(_ amount: String, language: AppLanguage = .current) -> String {
        language.string("\(amount) left")
    }

    /// "€123 more than came in".
    static func over(_ amount: String, language: AppLanguage = .current) -> String {
        language.string("\(amount) more than came in")
    }

    /// Under a bar of the expenses alone.
    static func noIncome(language: AppLanguage = .current) -> String {
        language.string(LocalizedStringResource("No income in the month, under the bar", defaultValue: "No income this month"))
    }

    /// The caption as one line.
    static func spoken(_ caption: IncomeBar.Caption, language: AppLanguage = .current) -> String? {
        switch caption {
        case let .left(spent, left): "\(Self.spent(spent, language: language)), \(Self.left(left, language: language))"
        case let .over(spent, over): "\(Self.spent(spent, language: language)), \(Self.over(over, language: language))"
        case .noIncome: noIncome(language: language)
        case .none: nil
        }
    }
}
