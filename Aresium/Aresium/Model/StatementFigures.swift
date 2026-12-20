import Foundation

/// Whole cents and whole euros, so the number types compare what the screen shows without a binary rest of a sum
/// turning half a euro the wrong way. Nothing here traps on an amount, however large: the ledger takes any number of
/// digits, and the engine counts them.
nonisolated enum Cents {
    /// An amount beyond `Int`'s range (above about €92 quadrillion) stops at its edge, ±`Int.max`, never `Int.min`, so
    /// negating or taking the size of any result is safe; not a number counts as 0.
    static func of(_ euros: Double) -> Int {
        let cents = (euros * 100).rounded()
        guard let exact = Int(exactly: cents) else { return cents.isNaN ? 0 : cents > 0 ? .max : -.max }
        return max(exact, -.max)
    }

    /// The cents of `amounts` added up, in a type no number of `Int` amounts can overflow.
    static func sum<Amounts: Sequence>(_ amounts: Amounts) -> Int128 where Amounts.Element == Double {
        amounts.reduce(Int128(0)) { $0 + Int128(of($1)) }
    }

    /// Back from a wide sum or difference, stopping at ±`Int.max` as `of` does.
    static func clamped(_ cents: Int128) -> Int { Int(clamping: max(cents, -Int128(Int.max))) }

    /// `cents` over `count` (above 0), half a cent away from zero, in integers (no binary rest decides it).
    static func divided(_ cents: Int128, by count: Int) -> Int {
        let size = Int128(clamping: (cents.magnitude * 2 + UInt128(count)) / (UInt128(count) * 2))
        return clamped(cents < 0 ? -size : size)
    }

    /// Whole euros as `Money` rounds them: half a euro away from zero.
    static func euros(_ cents: Int) -> Int {
        let (whole, rest) = cents.quotientAndRemainder(dividingBy: 100)
        return whole + (rest >= 50 ? 1 : rest <= -50 ? -1 : 0)
    }

    /// Whole euros with their sign as `signed` shows them without cents ("+€50", "−€40", "€0").
    static func signed(euros: Int, language: AppLanguage = .current) -> String {
        let amount = Money.total(Double(euros.magnitude), language: language)
        return euros == 0 ? amount : (euros < 0 ? "−" : "+") + amount
    }

    /// The amount's size without a sign, in whole euros (`Money.total`) or with cents (`Money.precise`).
    static func unsigned(_ cents: Int, withCents: Bool, language: AppLanguage = .current) -> String {
        let size = Double(cents.magnitude) / 100
        return withCents ? Money.precise(size, language: language) : Money.total(size, language: language)
    }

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
/// Where rounded income and expenses would not reconcile, they show cents. The month's own result shows cents
/// only for a nonzero amount under one euro.
nonisolated struct StatementFigures: Equatable {
    /// "+" while there is any (`+€2,664`).
    let income: String
    /// With a real minus while there are any (`−€1,767`).
    let expenses: String
    /// "+" above zero, a real minus below.
    let result: String
    /// Income and expenses without a sign (the Month screen's cards), with cents where all three show them.
    let incomeAmount: String
    let expensesAmount: String
    /// The same two totals as numbers, euros with cents, without a sign.
    let incomeValue: Double
    let expensesValue: Double
    /// Whole euros would not add up, so the sides show cents.
    let withCents: Bool
    /// The running month: its numbers can still change.
    let soFar: Bool

    init(_ month: MonthResult, language: AppLanguage = .current) {
        let income = Cents.of(month.income), expenses = Cents.of(month.expense), result = Cents.of(month.value)
        let withCents = Cents.euros(income) - Cents.euros(expenses) != Cents.euros(result)
        self.withCents = withCents
        self.income = Cents.signed(income, withCents: withCents, language: language)
        self.expenses = Cents.signed(-expenses, withCents: withCents, language: language)
        let resultAmount = Money.totalOrCents(Double(result.magnitude) / 100, language: language)
        self.result = result == 0 ? resultAmount : (result < 0 ? "−" : "+") + resultAmount
        incomeAmount = Cents.unsigned(income, withCents: withCents, language: language)
        expensesAmount = Cents.unsigned(expenses, withCents: withCents, language: language)
        incomeValue = Double(income) / 100
        expensesValue = Double(expenses) / 100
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

extension Money {
    /// Whole euros as `total` shows them, except an amount under €1 that is not nothing: with its cents ("€0.12"), so a
    /// small category never reads "€0".
    nonisolated static func totalOrCents(_ value: Double, language: AppLanguage = .current) -> String {
        let cents = Cents.of(value)
        return cents != 0 && cents.magnitude < 100 ? precise(value, language: language) : total(value, language: language)
    }
}
