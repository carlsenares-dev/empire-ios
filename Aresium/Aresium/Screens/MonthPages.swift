import SwiftUI

// The pages the Month screen leads to, in the new look: its month's payments by day, one day's page, its month's
// accounts. Payment rows open today's payment sheet and keep their long press and swipe.

/// A month's payments by day, newest day first, both directions (`MonthPayments`): each day's heading opens the day's
/// page, and under it the very rows that page lists.
struct AllPaymentsScreen: View {
    let month: String
    let store: DashboardStore
    /// The payment sheets' own look (today's).
    let palette: Palette
    /// The page's place's open payment; nil while another page lies over this one.
    @Binding var payment: Transaction?
    let open: (DashboardRoute) -> Void
    let back: () -> Void
    @State private var menu = PaymentRowMenu()

    var body: some View {
        let payments = store.monthPayments(month)
        LookPage(title: MonthRootWording.allPayments(), subtitle: MonthRoot.title(month), back: back) {
            if payments.isEmpty {
                LookText(String(localized: "No payments this month."), ink: AresiumColor.ink2)
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(payments.days.enumerated()), id: \.element.date) { index, day in
                    DayHeading(date: day.date) { open(.dayPage(day.date)) }
                        .padding(.top, index == 0 ? 0 : 24)
                    // The day's page's rows in its order (`DayPayments.listed`): expenses, then income.
                    ForEach(DashboardSide.allCases, id: \.self) { side in
                        ForEach(day[side].rows) { row in
                            LookPaymentRow(row: row, store: store, menu: menu, open: open) { payment = $0 }
                        }
                    }
                }
            }
        }
        .refreshable { await store.reload() }
        .paymentListSheets(menu, store: store, palette: palette, selection: $payment, pick: open)
        .accessibilityIdentifier("allPaymentsPage")
    }
}

/// A day's heading on All payments: the day, and "›" in steel; a tap opens its page.
private struct DayHeading: View {
    let date: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Text("\(Text(verbatim: MonthPagesWording.dayHeading(date)).foregroundStyle(AresiumColor.ink))\(Text(verbatim: "\u{00A0}›").foregroundStyle(AresiumColor.steel))")
                    .aresiumType(.bodyStrong)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(LookPressStyle())
        .accessibilityLabel(Text(verbatim: DayPageWording.title(date)))   // the whole date, year included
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
    @Binding var payment: Transaction?
    let open: (DashboardRoute) -> Void
    let back: () -> Void
    @State private var menu = PaymentRowMenu()

    var body: some View {
        let day = store.day(date)
        LookPage(title: MonthPagesWording.weekday(date), subtitle: MonthPagesWording.date(date), back: back) {
            VStack(alignment: .leading, spacing: LookSpace.section) {
                ForEach(DashboardSide.allCases, id: \.self) { side in
                    VStack(alignment: .leading, spacing: 0) {
                        LookSectionHead(title: side == .income ? String(localized: "Income") : String(localized: "Expenses")) {
                            if !day[side].rows.isEmpty {    // an empty side says so in words, not as €0.00
                                LookText(Money.precise(day[side].total), .bodyStrong, ink: AresiumColor.ink2)
                            }
                        }
                        .padding(.bottom, 4)
                        if day[side].rows.isEmpty {
                            LookText(DayPageWording.empty(side), ink: AresiumColor.ink2).padding(.top, 8)
                        }
                        ForEach(day[side].rows) { row in
                            LookPaymentRow(row: row, store: store, menu: menu, open: open) { payment = $0 }
                        }
                    }
                    .accessibilityElement(children: .contain)
                }
            }
        }
        .refreshable { await store.reload() }
        .paymentListSheets(menu, store: store, palette: palette, selection: $payment, pick: open)
        .accessibilityIdentifier("dayPage")
    }
}

/// A payment row in the new look: the category's bare symbol, the name with its line (the category, then what the
/// month's list says), the amount as the row counts it. The tap opens its page; the long press and the swipe ("All")
/// as on every payment row.
private struct LookPaymentRow: View {
    let row: DayPayments.Row
    let store: DashboardStore
    let menu: PaymentRowMenu
    let open: (DashboardRoute) -> Void
    let show: (Transaction) -> Void

    var body: some View {
        PaymentRow(transaction: row.transaction, store: store, menu: menu, allFrom: open, open: show) {
            LookPaymentLabel(row: row, store: store)
        }
        .accessibilityIdentifier("payment-\(row.id)")
    }
}

private struct LookPaymentLabel: View {
    let row: DayPayments.Row
    let store: DashboardStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var symbolDrop: CGFloat = 6

    var body: some View {
        let transaction = row.transaction
        let drop = symbolDrop
        Group {
            if typeSize.isAccessibilitySize {
                HStack(alignment: .top, spacing: 12) {
                    LookSymbol(name: CategorySymbol.name(for: row.category.icon))
                    VStack(alignment: .leading, spacing: 4) {
                        words(transaction)
                        LookText(PaybackWording.rowAmount(transaction), .bodyStrong, ink: amountInk(transaction))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    LookSymbol(name: CategorySymbol.name(for: row.category.icon))
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + drop }
                    words(transaction).frame(maxWidth: .infinity, alignment: .leading)
                    LookText(PaybackWording.rowAmount(transaction), .bodyStrong, ink: amountInk(transaction)).fixedSize()
                }
                .padding(.vertical, 8)
            }
        }
        .frame(minHeight: LookSpace.row)
        .background(AresiumColor.ground)            // the swipe slides the row over its actions
        .contentShape(Rectangle())
    }

    private func words(_ transaction: Transaction) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                LookText(ReceiptRowWording.title(transaction, movement: store.cashMovement(transaction.receiptId)))
                    .fixedSize(horizontal: false, vertical: true)
                if transaction.isWaitingReceipt {
                    // A card receipt counted until its bank payment comes: a quiet mark.
                    Image(systemName: "clock").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AresiumColor.ink2)
                        .accessibilityLabel(Text("Waiting for the bank statement"))
                }
            }
            let line = PaymentRowLabel.line(transaction, category: row.category, store: store)
            if !line.isEmpty {
                LookText(line, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Ink, as every amount; ink 2 for a row that counts nothing (money paid back covers it).
    private func amountInk(_ transaction: Transaction) -> LookColor {
        PaybackWording.countsNothing(transaction) ? AresiumColor.ink2 : AresiumColor.ink
    }
}

// MARK: - Accounts

/// A month's accounts: how each one changed in the month and its balance at the month's end where it is known (with
/// the way to type one), then how the month's result reached the accounts. Today's Accounts data (`AccountsPage`).
struct MonthAccountsScreen: View {
    let month: String
    let store: DashboardStore
    let typeBalance: (String) -> Void
    let back: () -> Void

    var body: some View {
        let page = store.accountsPage()
        LookPage(title: String(localized: "Accounts"), subtitle: subtitle, back: back) {
            if let page {
                content(page)
            } else if store.dashboard != nil {
                LookText(String(localized: "Accounts unavailable"), ink: AresiumColor.ink2)
                    .accessibilityIdentifier("accountsUnavailable")
            }
        }
        .refreshable { await store.reload() }
        .accessibilityIdentifier("monthAccounts")
    }

    private var subtitle: String {
        guard let shown = store.dashboard?.months.first(where: { $0.key == month }), shown.partial || shown.isLeftOut else {
            return MonthRoot.title(month)
        }
        return CurrentMonthWording.other(shown)
    }

    @ViewBuilder private func content(_ page: AccountsPage) -> some View {
        let shown = page.opening(month)
        VStack(alignment: .leading, spacing: LookSpace.section) {
            if let accounts = page.accountsAt(shown) {
                VStack(alignment: .leading, spacing: 0) {
                    // "Accounts on 15 December, 1 of 3 known": what the list covers, under the page's title.
                    LookText(accounts.heading, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 4)
                    ForEach(accounts.rows) { row in
                        AccountLine(row: row) { typeBalance(row.id) }
                    }
                }
            }
            if let card = page.card(shown) {
                VStack(alignment: .leading, spacing: 0) {
                    LookSectionHead(String(localized: "From result to accounts")).padding(.bottom, 4)
                    ForEach(Array(card.lines.enumerated()), id: \.offset) { _, line in SumLine(line: line, strong: false) }
                    Rectangle().fill(AresiumColor.ink).frame(height: 1.5).padding(.vertical, 6).accessibilityHidden(true)
                    SumLine(line: card.onAccounts, strong: true)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("accountsCard")
            }
            if page.showsInvestments {
                VStack(alignment: .leading, spacing: 8) {
                    LookSectionHead(String(localized: "Not included"))
                    LookText(String(localized: "Investments"))
                    LookText(page.investmentsNote, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// An account: its name and its change in the month; under them its balance at the month's end and where it comes
/// from, or the way to type one.
private struct AccountLine: View {
    let row: AccountsPage.Row
    let typeBalance: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .horizontal) {
                if !typeSize.isAccessibilitySize {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        LookText(row.name).fixedSize()
                        Spacer(minLength: 12)
                        change
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    LookText(row.name).fixedSize(horizontal: false, vertical: true)
                    change
                }
            }
            if let balance = row.balance {
                LookText(AccountsWording.balance(balance), .note, ink: AresiumColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let source = row.sourceLine {
                LookText(source, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
            }
            if row.balance == nil || row.editsTypedBalance {
                Button(action: typeBalance) {
                    LookText((row.balance == nil ? String(localized: "Add balance") : String(localized: "Edit your typed balance"))
                             + "\u{00A0}›", ink: AresiumColor.steel)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: [row.name, row.balance == nil ? String(localized: "Add balance")
                                                    : String(localized: "Edit your typed balance")].joined(separator: ", ")))
                .accessibilityIdentifier("typeBalance-\(row.id)")
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: LookSpace.row, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("account-\(row.id)")
    }

    private var change: some View {
        LookText(row.change, .bodyStrong, ink: row.moved || row.balance != nil ? AresiumColor.ink : AresiumColor.ink2)
            .fixedSize()
            .accessibilityLabel(Text(verbatim: row.spokenChange))
    }
}

/// A line of the way from the month's result to the accounts: its words (and what it is made of under them) and its
/// signed amount; the last one, after the rule, in the strong weight.
private struct SumLine: View {
    let line: AccountsPage.Line
    let strong: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .horizontal) {
                if !typeSize.isAccessibilitySize {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        LookText(line.title, strong ? .bodyStrong : .body).fixedSize()
                        Spacer(minLength: 12)
                        LookText(line.amount, .bodyStrong).fixedSize()
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    LookText(line.title, strong ? .bodyStrong : .body).fixedSize(horizontal: false, vertical: true)
                    LookText(line.amount, .bodyStrong)
                }
            }
            if let detail = line.detail {
                LookText(detail, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: line.spoken))
    }
}

/// The day's words on the Month screen's pages (pure, so tests pin them).
enum MonthPagesWording {
    /// A day's heading on All payments, whose month the page names: "Monday 14 December".
    static func dayHeading(_ date: String, language: AppLanguage = .current) -> String {
        format(date, language: language) { $0.weekday(.wide).day().month(.wide) } ?? date
    }

    /// A day's page title: its weekday ("Monday").
    static func weekday(_ date: String, language: AppLanguage = .current) -> String {
        format(date, language: language) { $0.weekday(.wide) } ?? date
    }

    /// Under the day page's title: the date ("14 December 2026").
    static func date(_ date: String, language: AppLanguage = .current) -> String {
        format(date, language: language) { $0.day().month(.wide).year() } ?? date
    }

    private static func format(_ date: String, language: AppLanguage,
                               _ fields: (Date.FormatStyle) -> Date.FormatStyle) -> String? {
        guard date.count == 10, let day = WidgetFormatting.date(date) else { return nil }
        let calendar = WidgetFormatting.calendar
        return day.formatted(fields(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale,
                                                     calendar: calendar, timeZone: calendar.timeZone)))
    }
}

/// The accounts page's words in the new look (pure, so tests pin them).
enum AccountsWording {
    /// Under an account: "Balance €1,234.56".
    static func balance(_ amount: String, language: AppLanguage = .current) -> String {
        language.string("Balance \(amount)")
    }
}
