import Foundation

nonisolated struct MonthResult: Equatable {
    let income: Double
    let expense: Double
    /// The running month: its result can still change.
    let soFar: Bool

    init?(_ totals: Totals, soFar: Bool) {
        guard totals.income != 0 || totals.expense != 0 else { return nil }
        self.init(orZero: totals, soFar: soFar)
    }

    init(orZero totals: Totals, soFar: Bool) {
        income = totals.income
        expense = totals.expense
        self.soFar = soFar
    }

    /// In whole cents, so no binary rest of the two sums turns half a euro the wrong way.
    var value: Double { Totals.result(income: income, expense: expense) }

    func otherSide(from side: DashboardSide, language: AppLanguage = .current) -> String {
        side == .expenses ? language.string("\(Money.total(income, language: language)) received")
                          : language.string("\(Money.total(expense, language: language)) spent")
    }

    func result(language: AppLanguage = .current) -> String {
        let amount = Money.signedTotal(value, language: language)
        return soFar ? language.string("Result so far \(amount)") : language.string("Result \(amount)")
    }

    /// "€2,664 received, result +€897": the other side, then the result, as one line.
    func oneLine(from side: DashboardSide, language: AppLanguage = .current) -> String {
        let other = otherSide(from: side, language: language)
        let amount = Money.signedTotal(value, language: language)
        return soFar ? language.string("\(other), result so far \(amount)") : language.string("\(other), result \(amount)")
    }
}

extension DashboardStore {
    func result(_ scope: DashboardScope) -> MonthResult? {
        totals(scope).map { MonthResult(orZero: $0, soFar: scope.isMonth && month(scope)?.partial == true) }
    }

    /// The month a scope counts; nil for Overview.
    func month(_ scope: DashboardScope) -> Month? {
        guard let key = monthKey(scope) else { return nil }
        return dashboard?.months.first { $0.key == key }
    }

    /// The result under a page's total; nil on Overview, which is no month.
    func monthResult(_ scope: DashboardScope) -> MonthResult? {
        guard scope.isMonth, let key = monthKey(scope) else { return nil }
        return monthResult(month: key)
    }

    func monthResult(month key: String) -> MonthResult? {
        guard let dashboard, let month = dashboard.months.first(where: { $0.key == key }),
              !month.isLeftOut || dashboard.hasLeftOutResult(month),
              let totals = dashboard.byMonth[key]?.totals else { return nil }
        return MonthResult(totals, soFar: month.partial)
    }
}
