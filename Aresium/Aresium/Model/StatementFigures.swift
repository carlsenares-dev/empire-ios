import Foundation

/// Whole cents and whole euros, so the number types compare what the screen shows without a binary rest of a sum
/// turning half a euro the wrong way.
nonisolated enum Cents {
    static func of(_ euros: Double) -> Int { Int((euros * 100).rounded()) }

    /// Whole euros as `Money` rounds them: half a euro away from zero.
    static func euros(_ cents: Int) -> Int { cents >= 0 ? (cents + 50) / 100 : -((-cents + 50) / 100) }

    /// "+" above zero, a real minus (−) below, no sign at zero as shown; in whole euros (`Money.total`) or with cents
    /// (`Money.precise`).
    static func signed(_ cents: Int, withCents: Bool, language: AppLanguage = .current) -> String {
        let size = Double(cents.magnitude) / 100
        let amount = withCents ? Money.precise(size, language: language) : Money.total(size, language: language)
        let shownZero = withCents ? cents == 0 : euros(cents) == 0
        return shownZero ? amount : (cents < 0 ? "−" : "+") + amount
    }
}

/// A month's statement as shown: income, expenses and the result, each rounded to whole euros as `Money` rounds them.
/// Where the rounded income less the rounded expenses would not be the rounded result, all three show cents. The result
/// is always the month's own (`MonthResult.value`), never worked out again from the rounded totals.
nonisolated struct StatementFigures: Equatable {
    /// "+" while there is any (`+€2,664`).
    let income: String
    /// With a real minus while there are any (`−€1,767`).
    let expenses: String
    /// "+" above zero, a real minus below.
    let result: String
    /// Whole euros would not add up, so all three show cents.
    let withCents: Bool
    /// The running month: its numbers can still change.
    let soFar: Bool

    init(_ month: MonthResult, language: AppLanguage = .current) {
        let income = Cents.of(month.income), expenses = Cents.of(month.expense), result = Cents.of(month.value)
        let withCents = Cents.euros(income) - Cents.euros(expenses) != Cents.euros(result)
        self.withCents = withCents
        self.income = Cents.signed(income, withCents: withCents, language: language)
        self.expenses = Cents.signed(-expenses, withCents: withCents, language: language)
        self.result = Cents.signed(result, withCents: withCents, language: language)
        soFar = month.soFar
    }
}

extension DashboardStore {
    /// A month's statement (Current or a month's page); nil for Overview, which is no month, and for a month without
    /// totals (`totals(_:)`).
    func statement(_ scope: DashboardScope, language: AppLanguage = .current) -> StatementFigures? {
        guard scope.isMonth else { return nil }
        return result(scope).map { StatementFigures($0, language: language) }
    }
}
