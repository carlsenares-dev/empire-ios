import Foundation

/// The month page's bar: a side's money measured against the month's income. On Expenses the bar is split into the
/// largest categories and the rest at every ratio to the income: up to the income the bar is the income, with what was
/// not spent left empty; spent beyond the income the bar is the expenses, every piece shown, with a mark where the
/// income ends. In a month without income it is the expenses alone. On Income it is the income, split by its sources.
///
/// Every figure is in cents from the side's counted totals (`Totals.income`, `Totals.expense`, which count a payment
/// once), never from a sum of the rows: a payment can sit in more than one category or income source. The rows split
/// the bar when, in cents, they add up to the side's total, to less (the remainder joins the rest), or to more by no
/// more than their rounding to the cent; otherwise the side is one plain piece.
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
        /// The categories after the four largest, together, with any money of the side in no row.
        case rest
        /// The whole side in one plain piece: its rows add up to more than its total (a payment in two of them).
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

    /// How the bar draws at a given width (`layout(in:gap:hairline:)`).
    struct Layout: Equatable {
        /// Each segment's width; 0 for one too narrow to see, which is not drawn and takes no gap.
        let segments: [Double]
        /// The empty part's width; 0 when there is none or it is too narrow to see.
        let empty: Double
        /// Where the income ends, from the bar's start, when more than it was spent; nil otherwise.
        let incomeEnd: Double?
    }

    /// How many categories get a piece of their own; the rest share one.
    static let largest = 4
    /// The narrowest part drawn, in points: a narrower share is too small to see.
    static let hairline = 1.0

    let segments: [Segment]
    /// The part left empty: the income not spent (0 when all of it or more was spent, and on the income side).
    let empty: Double
    /// The income in cents when more than it was spent: the bar marks where it ends. nil otherwise.
    let incomeMark: Int?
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
            incomeMark = nil
            caption = .none
        case .expenses:
            let spent = max(expenses, 0)
            if income > 0 {
                whole = spent
                scale = max(income, spent)
                empty = Double(income - min(spent, income)) / Double(income)
                incomeMark = spent > income ? income : nil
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
                incomeMark = nil
                caption = .noIncome
            }
        }
        segments = whole > 0 ? Self.segments(rows, whole: whole, scale: scale) : []
    }

    /// The pieces of `whole` over a bar of `scale` cents: the four largest rows and the rest. The rows split `whole`
    /// when none is below zero, one has money, and in cents they add up to `whole`, to less (the remainder joins the
    /// rest), or to more by no more than their rounding: each row and the total are rounded to the cent on their own,
    /// half a cent each at most. That excess comes off the rest, then off the smallest pieces. Anything else is a
    /// payment counted in more than one row: `whole` stays one piece.
    static func segments(_ rows: [Row], whole: Int, scale: Int) -> [Segment] {
        func fraction(_ cents: Int) -> Double { Double(cents) / Double(scale) }
        let plain = [Segment(part: .whole, cents: whole, fraction: fraction(whole), rank: nil, color: nil)]
        let sum = rows.reduce(Int128(0)) { $0 + Int128($1.cents) }
        let rounding = Int128(rows.count + 1) / 2
        guard rows.allSatisfy({ $0.cents >= 0 }), sum - Int128(whole) <= rounding else { return plain }
        // Largest first; equal ones keep the dashboard's order.
        let ordered = rows.enumerated().filter { $0.element.cents > 0 }
            .sorted { $0.element.cents != $1.element.cents ? $0.element.cents > $1.element.cents : $0.offset < $1.offset }
            .map(\.element)
        guard !ordered.isEmpty else { return plain }
        var pieces = Array(ordered.prefix(largest))
        var rest = Int128(whole) - pieces.reduce(Int128(0)) { $0 + Int128($1.cents) }
        var index = pieces.count - 1
        while rest < 0, index >= 0 {
            let taken = Int(min(Int128(pieces[index].cents), -rest))
            pieces[index] = Row(name: pieces[index].name, cents: pieces[index].cents - taken, color: pieces[index].color)
            rest += Int128(taken)
            index -= 1
        }
        var segments = pieces.filter { $0.cents > 0 }.enumerated().map { rank, row in
            Segment(part: .category(row.name), cents: row.cents, fraction: fraction(row.cents), rank: rank, color: row.color)
        }
        if rest > 0 {
            let cents = Int(rest)
            segments.append(Segment(part: .rest, cents: cents, fraction: fraction(cents), rank: nil, color: nil))
        }
        return segments
    }

    /// The bar `width` wide with `gap` between the parts drawn: each piece and the empty part as wide as their share of
    /// the bar, no piece wider or narrower than that. A part narrower than `hairline` is too small to see: it is not
    /// drawn and takes no gap. With nothing spent the bar is all empty part.
    func layout(in width: Double, gap: Double, hairline: Double = IncomeBar.hairline) -> Layout {
        let emptyShare = segments.isEmpty ? 1 : empty
        var drawn = Set(segments.indices)
        var drawsEmpty = emptyShare > 0
        while true {
            let parts = drawn.count + (drawsEmpty ? 1 : 0)
            let room = max(0, width - gap * Double(max(parts - 1, 0)))
            let pieces = segments.indices.map { drawn.contains($0) ? room * segments[$0].fraction : 0 }
            let emptyWidth = drawsEmpty ? room * emptyShare : 0
            let narrow = drawn.filter { pieces[$0] < hairline }
            let narrowEmpty = drawsEmpty && !segments.isEmpty && emptyWidth < hairline
            guard !narrow.isEmpty || narrowEmpty else {
                return Layout(segments: pieces, empty: emptyWidth, incomeEnd: incomeEnd(pieces, gap: gap))
            }
            drawn.subtract(narrow)
            if narrowEmpty { drawsEmpty = false }
        }
    }

    /// Where the income ends along the drawn `pieces`: inside the piece that holds its last cent, in proportion; in the
    /// gap where that piece is too narrow to draw.
    private func incomeEnd(_ pieces: [Double], gap: Double) -> Double? {
        guard let income = incomeMark else { return nil }
        var left = income
        var start = 0.0
        for (index, segment) in segments.enumerated() {
            let width = pieces[index]
            if left <= segment.cents {
                return width > 0 ? start + width * Double(left) / Double(segment.cents) : max(start - gap / 2, 0)
            }
            left -= segment.cents
            if width > 0 { start += width + gap }
        }
        return nil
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
