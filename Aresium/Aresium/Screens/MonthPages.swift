import SwiftUI

// The pages the Month screen leads to, in the new look: its month's payments by day, one day's page, its month's
// accounts. Payment rows open today's payment sheet and keep their long press and swipe.

/// A month's payments by day, newest day first, both directions (`MonthPayments`): each day's heading opens the day's
/// page, and under it the very rows that page lists, expenses and then income.
struct AllPaymentsScreen: View {
    let month: String
    let store: DashboardStore
    /// The payment sheets' own look (today's).
    let palette: Palette
    /// The rows' long press and swipe (off while the tour holds the screen).
    let shortcuts: Bool
    /// The page's place's open payment; nil while another page lies over this one.
    @Binding var payment: Transaction?
    let open: (DashboardRoute) -> Void
    let back: () -> Void
    @State private var menu = PaymentRowMenu()

    var body: some View {
        let payments = store.monthPayments(month)
        ChromePage(title: MonthRootWording.allPayments(), subtitle: MonthRoot.title(month), store: store, back: back) {
            VStack(alignment: .leading, spacing: 0) {
                if payments.isEmpty && store.dashboard != nil {
                    LookText(String(localized: "No payments this month."), ink: AresiumColor.ink2)
                }
                if let total = payments.total { PaymentListTotal(total: total).padding(.bottom, 20) }
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(payments.days.enumerated()), id: \.element.date) { index, day in
                        let total = PaymentDays.shownTotal(day.income.total - day.expenses.total,
                                                           payments: day.income.rows.count + day.expenses.rows.count)
                        DayHeading(date: day.date, total: total.map { PaymentDays.totalText($0) }) {
                            open(.dayPage(day.date))
                        }
                            .padding(.top, index == 0 ? 0 : 24)
                        ForEach(DashboardSide.allCases, id: \.self) { side in
                            ForEach(day[side].rows) { row in
                                LookPaymentRow(row: row, side: side, store: store, menu: menu, shortcuts: shortcuts,
                                               open: open) { payment = $0 }
                            }
                        }
                    }
                }
                // The list's name, not the page's: on the page it would replace the back button's.
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("allPaymentsPage")
            }
            .padding(.horizontal, LookSpace.margin)
            .padding(.top, 4)
        }
        .closesRowSwipe($menu.openRow)                  // as the month's list: a scroll closes an open row
        .paymentListSheets(menu, store: store, palette: palette, selection: $payment, pick: open)
    }
}

/// A day's heading on All payments (`PaymentDayLine`): the day, the day's total on a day of two or more payments, and
/// a row's chevron at the right end; a tap anywhere on it opens the day's page.
private struct DayHeading: View {
    let date: String
    let total: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PaymentDayLine(date: date, total: total, opens: true)
        }
        .buttonStyle(LookPressStyle())
        .accessibilityLabel(Text(verbatim: PaymentDayLine.spoken(date, total: total)))   // the whole date, year included
        .accessibilityAddTraits([.isHeader, .isLink])
        .accessibilityIdentifier("day-\(date)")
    }
}

/// A day's page: Expenses and then Income, each with the side's total for the day and its rows, exactly as the day's
/// sheet lists them (`DashboardStore.day(_:)`).
struct DayPageScreen: View {
    let date: String
    let store: DashboardStore
    let palette: Palette
    let shortcuts: Bool
    @Binding var payment: Transaction?
    let open: (DashboardRoute) -> Void
    let back: () -> Void
    @State private var menu = PaymentRowMenu()

    var body: some View {
        let day = store.day(date)
        ChromePage(title: MonthPagesWording.weekday(date), subtitle: MonthPagesWording.date(date), store: store, back: back) {
            if store.dashboard != nil {                 // before the numbers, only the loading line
                VStack(alignment: .leading, spacing: LookSpace.section) {
                    ForEach(DashboardSide.allCases, id: \.self) { side in
                        section(side, of: day)
                    }
                }
                .padding(.horizontal, LookSpace.margin)
                .padding(.top, 4)
                // The day's name, not the page's: on the page it would replace the back button's.
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("dayPage")
            }
        }
        .closesRowSwipe($menu.openRow)
        .paymentListSheets(menu, store: store, palette: palette, selection: $payment, pick: open)
    }

    private func section(_ side: DashboardSide, of day: DayPayments) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            LookSectionHead(title: side == .income ? String(localized: "Income") : String(localized: "Expenses")) {
                if !day[side].rows.isEmpty {    // an empty side says so in words, not as €0.00
                    // One word: at the largest sizes it gets smaller rather than break.
                    WholeWords(Money.precise(day[side].total)).aresiumType(.bodyStrong).foregroundStyle(AresiumColor.ink2)
                }
            }
            .padding(.bottom, 4)
            if day[side].rows.isEmpty {
                LookText(DayPageWording.empty(side), ink: AresiumColor.ink2).padding(.top, 8)
            }
            ForEach(day[side].rows) { row in
                LookPaymentRow(row: row, side: side, store: store, menu: menu, shortcuts: shortcuts, open: open) {
                    payment = $0
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// The day's words on the Month screen's pages (pure, so tests pin them).
enum MonthPagesWording {
    /// A day's heading on All payments, whose month the page names: "Monday 14 December".
    static func dayHeading(_ date: String, language: AppLanguage = .current) -> String {
        guard let heading = format(date, language: language, { $0.weekday(.wide).day().month(.wide) }) else { return date }
        return DayWording.unbroken(format(date, language: language, { $0.day().month(.wide) }) ?? "", in: heading)
    }

    /// A day's page title: its weekday ("Monday").
    static func weekday(_ date: String, language: AppLanguage = .current) -> String {
        format(date, language: language) { $0.weekday(.wide) } ?? date
    }

    /// Under the day page's title: the date ("14 December 2026").
    static func date(_ date: String, language: AppLanguage = .current) -> String {
        format(date, language: language, { $0.day().month(.wide).year() }).map { DayWording.unbroken($0) } ?? date
    }

    /// A payment's day in its row's line where the list has no day headings: "14 Dec".
    static func shortDay(_ date: String, language: AppLanguage = .current) -> String {
        format(date, language: language, { $0.day().month(.abbreviated) }).map { DayWording.unbroken($0) } ?? date
    }

    /// That row's line: the day, then what the line says.
    static func datedLine(_ date: String, listLine: String, language: AppLanguage = .current) -> String {
        let day = shortDay(date, language: language)
        return listLine.isEmpty ? day : day + ", " + listLine
    }

    /// A payment row's test and screenshot name: its side and id (a payment can be listed on both sides).
    static func paymentIdentifier(_ id: String, side: DashboardSide) -> String { "payment-\(side.rawValue)-\(id)" }

    private static func format(_ date: String, language: AppLanguage,
                               _ fields: (Date.FormatStyle) -> Date.FormatStyle) -> String? {
        guard date.count == 10, let day = WidgetFormatting.date(date) else { return nil }
        let calendar = WidgetFormatting.calendar
        return day.formatted(fields(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale,
                                                     calendar: calendar, timeZone: calendar.timeZone)))
    }
}
