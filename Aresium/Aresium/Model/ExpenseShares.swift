import Foundation

/// Each category's share of a month's expenses (or income): its exact counted total over the side's exact counted
/// total (`Totals.expense`, `Totals.income`), which counts every payment once. A payment in extra categories counts in
/// each of them, so then the shares add up to more than 100 % and the list gets one note (`addsAboveWhole`). Beside
/// `SplitShares`, which divides by the rows' own sum for today's split bar.
nonisolated struct ExpenseShares: Equatable {
    struct Share: Equatable, Identifiable {
        /// The category's name on the dashboard.
        let id: String
        /// The exact share (0.25 = 25 %); nil for a total of zero or less, or a side without money.
        let fraction: Double?
        /// Rounded on its own ("25 %"), "<1 %" for a share under half a percent; nil where `fraction` is.
        let label: String?
    }

    /// In the rows' order.
    let shares: [Share]
    /// The rows add up to more than the side's total: some payment is in more than one of them.
    let addsAboveWhole: Bool

    init(_ rows: [CategoryTotal], total: Double, language: AppLanguage = .current) {
        // Cents in 128 bits: 200 times any amount's cents fits, so no total, however large, overflows.
        let whole = Int128(Cents.of(total))
        shares = rows.map { row in
            let part = Int128(Cents.of(row.total))
            guard part > 0, whole > 0 else { return Share(id: row.name, fraction: nil, label: nil) }
            return Share(id: row.name, fraction: Double(part) / Double(whole),
                         label: Self.label(part, of: whole, language: language))
        }
        addsAboveWhole = whole > 0 && Cents.sum(rows.map { max($0.total, 0) }) > whole
    }

    /// `part` of `whole` (cents, both above 0) as a share's label: whole percent, half away from zero, worked out in
    /// integers so no binary rest decides it ("25 %"); "<1 %" for a part under half a percent. Above 100 % as it is.
    static func label(_ part: Int128, of whole: Int128, language: AppLanguage = .current) -> String {
        let style = FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0)).locale(language.locale)
        guard part * 200 >= whole else { return "<" + 0.01.formatted(style) }
        return (Double((part * 200 + whole) / (whole * 2)) / 100).formatted(style)
    }

    /// The one line under a list whose shares add up to more than 100 % (either side).
    static func note(language: AppLanguage = .current) -> String {
        let whole = 1.0.formatted(FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0))
            .locale(language.locale))
        return language.string("A payment in more than one category counts in each, so the shares add up to more than \(whole).")
    }
}

extension DashboardStore {
    /// The shares of a page's categories (`rows(side:scope:)`, in their order) in its side's total.
    func shares(side: DashboardSide, scope: DashboardScope, language: AppLanguage = .current) -> ExpenseShares? {
        guard let totals = totals(scope) else { return nil }
        let rows = rows(side: side, scope: scope).map { CategoryTotal(name: $0.category.name, total: $0.total) }
        return ExpenseShares(rows, total: side == .income ? totals.income : totals.expense, language: language)
    }
}
