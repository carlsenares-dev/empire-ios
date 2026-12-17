import SwiftUI

// MARK: - A month's categories on one side

/// A month's categories on one side, as its card on the Month screen opens them: the side's paid-back note, its rows
/// (a category, Not sorted, Cash) with their shares and amounts, the note when the shares add up to more than 100 %,
/// what was not counted, and All payments. Always of its own month (`DashboardStore.monthCategories`).
struct MonthCategoriesScreen: View {
    let month: String
    let side: DashboardSide
    let store: DashboardStore
    let open: (DashboardRoute) -> Void
    let back: () -> Void

    var body: some View {
        let page = store.monthCategories(month: month, side: side)
        LookPage(title: side == .income ? String(localized: "Income") : String(localized: "Expenses"),
                 subtitle: page.title, store: store, back: back) {
            VStack(alignment: .leading, spacing: 0) {
                if let payback = page.payback {
                    LookText(payback.text, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 16)
                        .accessibilityIdentifier("paybackNote-\(payback.side.rawValue)")
                }
                section(page.section)
                notCounted(page)
                if page.showsAllPayments {
                    LookLink(title: MonthRootWording.allPayments()) { open(.allPayments(month: page.key)) }
                        .accessibilityIdentifier("allPayments")
                        .padding(.top, 24)
                }
            }
        }
        .refreshable { await store.reload() }
    }

    @ViewBuilder private func section(_ section: MonthRoot.Section) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let empty = section.empty {
                // No category with money: the line, then Cash where there is cash, as the list has it.
                LookText(empty, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                if !section.rows.isEmpty {
                    LookTable(rows: section.rows.map(tableRow)) { pick($0, in: section) }.padding(.top, 8)
                }
            } else if section.side == .expenses {
                LookTable(rows: section.rows.map(tableRow), shareHead: MonthRootWording.share(),
                          amountHead: MonthRootWording.amount()) { pick($0, in: section) }
            } else {
                LookTable(rows: section.rows.map(tableRow)) { pick($0, in: section) }
            }
            if let note = section.note {
                LookText(note, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .accessibilityIdentifier("overlapNote")
            }
        }
    }

    @ViewBuilder private func notCounted(_ page: MonthCategories) -> some View {
        if !page.notCounted.isEmpty || page.foreignCurrency != nil {
            LookTable(rows: notCountedRows(page), title: String(localized: "Not counted")) { row in
                switch row.id {
                case .foreignCurrency:
                    open(store.foreignCurrencyRoute(month: page.key, side: .expenses))
                case let .list(name):
                    if let shown = page.notCounted.first(where: { $0.category.name == name }) {
                        open(store.notCountedRoute(shown, month: page.key, side: .expenses))
                    }
                }
            }
            .padding(.top, LookSpace.section)
        }
    }

    /// A row of Not counted: a list of savings or own transfers by its category's name, or foreign currency, which no
    /// category's name can stand for.
    private enum NotCountedID: Hashable {
        case list(String)
        case foreignCurrency
    }

    /// Not counted's rows: savings and own transfers in ink 2 (they count in no total), then foreign currency with
    /// each currency's sum in its own currency.
    private func notCountedRows(_ page: MonthCategories) -> [LookTableRow<NotCountedID>] {
        var rows = page.notCounted.map { row in
            LookTableRow(id: NotCountedID.list(row.category.name), symbol: CategorySymbol.name(for: row.category.icon),
                         color: row.category.color, name: row.category.shownName, detail: row.caption(),
                         amount: Money.total(row.amount), amountInk: AresiumColor.ink2,
                         identifier: "notCounted-\(row.meaning)")
        }
        if let foreign = page.foreignCurrency {
            let tile = ForeignCurrencyRow.tile()
            rows.append(LookTableRow(id: NotCountedID.foreignCurrency, symbol: CategorySymbol.name(for: tile.icon),
                                     name: ForeignCurrencyRow.title(), detail: ForeignCurrencyRow.caption(),
                                     amount: foreign.sums.map { $0.text() }.joined(separator: "\n"),
                                     amountInk: AresiumColor.ink2, identifier: "notCounted-foreignCurrency"))
        }
        return rows
    }

    private func tableRow(_ row: MonthRoot.Row) -> LookTableRow<MonthRoot.Row.ID> {
        LookTableRow(id: row.id, symbol: row.symbol, color: row.color, name: row.name, detail: row.detail,
                     share: row.share, amount: row.amount, identifier: row.identifier)
    }

    private func pick(_ row: LookTableRow<MonthRoot.Row.ID>, in section: MonthRoot.Section) {
        if let shown = section.rows.first(where: { $0.id == row.id }) { open(shown.route) }
    }
}

// MARK: - All months

/// Every month that can be chosen, by year, newest first, in the Month screen's rows; a tap chooses the month for the
/// Month screen and goes back to it.
struct AllMonthsScreen: View {
    let store: DashboardStore
    let back: () -> Void
    @Namespace private var chosenMonth

    var body: some View {
        let years = store.allMonths()
        let chosen = store.currentMonth?.key
        LookPage(title: String(localized: "All months"), store: store, back: back) {
            VStack(alignment: .leading, spacing: 24) {
                ForEach(years) { year in
                    VStack(alignment: .leading, spacing: 6) {
                        LookSectionHead(String(year.year))
                        MonthList(months: year.months, chosen: chosen, namespace: chosenMonth,
                                  identifier: "monthList-\(year.year)") { key in
                            store.showCurrent(month: key)
                            back()
                        }
                        .padding(.horizontal, -4)
                    }
                }
            }
        }
    }
}

/// The month's pages' words that have no other home (pure, so tests pin them).
enum MonthRootWording {
    /// The link to the month's payments by day.
    static func allPayments(language: AppLanguage = .current) -> String {
        language.string(LocalizedStringResource("All payments of the month", defaultValue: "All payments"))
    }

    /// The share column's head.
    static func share(language: AppLanguage = .current) -> String { language.string("Share") }

    /// The amount column's head.
    static func amount(language: AppLanguage = .current) -> String { language.string("Amount") }
}
