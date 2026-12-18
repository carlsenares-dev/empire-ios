import SwiftUI

/// A payment row on the month's pages (All payments, a day's page): the payment's row as every list draws it, named for
/// its side, since a payment can be listed on both. The tap opens its page; the long press and the swipe ("All") as on
/// every payment row.
struct LookPaymentRow: View {
    let row: DayPayments.Row
    /// The side it is listed on (a payment can be on both).
    let side: DashboardSide
    let store: DashboardStore
    let menu: PaymentRowMenu
    let shortcuts: Bool
    let open: (DashboardRoute) -> Void
    let show: (Transaction) -> Void

    var body: some View {
        PaymentRow(transaction: row.transaction, store: store, menu: menu, shortcuts: shortcuts, allFrom: open,
                   open: show) {
            LookPaymentLabel(row: row, store: store)
        }
        .accessibilityIdentifier(MonthPagesWording.paymentIdentifier(row.id, side: side))
    }
}

/// A payment's row in every payment list, on one line: its category's bare symbol (steel, or its colour where Display
/// says so), the shop's name as `MerchantNameRule` makes it from the bank's text, with its marks, and the amount in ink
/// as the row counts it, with its sign. The list's day headings give the date; where a list has none (a summed row's
/// payments) the day stands before the amount. What a second line would say (the category, the place, the receipt's
/// state, money paid back) VoiceOver reads with the row (`PaymentRowSpeech`), and the payment's sheet shows it with the
/// bank's text as it came. The marks keep what explains the amount: the clock (waiting for the bank statement), the tag
/// (listed here by a tag), two arrows (a transfer between one's own accounts, counted on no side) and the turning arrow
/// (money paid back, or paying back, changes what it counts). A globe: an amount in another currency.
/// An amount that counts nothing is in the second ink.
struct LookPaymentLabel: View {
    let transaction: Transaction
    /// The category's symbol and stored colour (`Category.icon`, `.color`).
    let icon: String
    let color: String?
    /// Where categories mix in the list (a month's, a day's): VoiceOver reads the category's name after the day.
    var lineCategory: String? = nil
    /// Listed here by a tag; its own category is another.
    var tagged = false
    /// Where the list has no day headings (a summed row's payments): the day before the amount.
    var dated = false
    let store: DashboardStore
    @Environment(\.dynamicTypeSize) private var typeSize

    init(transaction: Transaction, icon: String, color: String?, lineCategory: String? = nil, tagged: Bool = false,
         dated: Bool = false, store: DashboardStore) {
        (self.transaction, self.icon, self.color) = (transaction, icon, color)
        (self.lineCategory, self.tagged, self.dated, self.store) = (lineCategory, tagged, dated, store)
    }

    /// A row of a month's or a day's list, where categories mix.
    init(row: DayPayments.Row, store: DashboardStore) {
        self.init(transaction: row.transaction, icon: row.category.icon, color: row.category.color,
                  lineCategory: row.category.name, store: store)
    }

    /// A row of a list by category or by name: its own category's symbol (the one it is filed under, also when a tag
    /// lists it here), or the plain tag where its category is not known.
    init(listed row: TransactionRow, store: DashboardStore, dated: Bool = false) {
        let category = store.categoryLook(named: row.transaction.categoryName)
        self.init(transaction: row.transaction, icon: category?.icon ?? "Tag", color: category?.color, tagged: row.tagged,
                  dated: dated, store: store)
    }

    var body: some View {
        let symbol = LookSymbol(name: CategorySymbol.name(for: icon), color: color)
        Group {
            if typeSize.isAccessibilitySize {
                HStack(alignment: .top, spacing: 12) {
                    symbol
                    VStack(alignment: .leading, spacing: 4) {
                        nameLine
                        if dated { LookText(day, .note, ink: AresiumColor.ink2) }
                        LookText(amount, .bodyStrong, ink: amountInk)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
            } else {
                HStack(alignment: .center, spacing: 12) {
                    symbol
                    nameLine.frame(maxWidth: .infinity, alignment: .leading)
                    if dated { LookText(day, .note, ink: AresiumColor.ink2).fixedSize() }
                    LookText(amount, .bodyStrong, ink: amountInk).fixedSize()
                }
                .padding(.vertical, 6)
            }
        }
        .frame(minHeight: 48)
        .background(AresiumColor.ground)            // the swipe slides the row over its actions
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: PaymentRowSpeech.label(title: name, day: DayPageWording.title(String(transaction.date.prefix(10))),
                                                                  line: listLine, marks: marks, amount: amount)))
    }

    private var title: String { ReceiptRowWording.title(transaction, movement: store.cashMovement(transaction.receiptId)) }
    /// The shop's name made from the bank's text; a name of one's own, a receipt's or a covered payment's as it is.
    private var name: String { MerchantNameRule.shown(title, of: transaction) }
    /// What VoiceOver reads after the day: the place or the receipt's state, after the category's name where the list
    /// mixes categories.
    private var listLine: String { Self.line(transaction, category: lineCategory, store: store) }
    private var day: String { MonthPagesWording.shortDay(String(transaction.date.prefix(10))) }
    private var amount: String { PaybackWording.rowAmount(transaction) }

    private var nameLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            LookText(name).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            ForEach(Self.markSymbols(transaction, tagged: tagged, transfers: store.dashboard?.transferNames), id: \.self) { mark in
                Image(systemName: mark).font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AresiumColor.ink2)
            }
        }
    }

    /// The marks after the name, in words.
    private var marks: [String] {
        var marks: [String] = []
        if transaction.isWaitingReceipt { marks.append(String(localized: "Waiting for the bank statement")) }
        if tagged {
            marks.append(String(localized: "Added here by tag; primary category \(CategoryName.shown(transaction.categoryName))"))
        }
        return marks
    }

    /// The marks after the name, as symbols: waiting for the bank statement, listed by a tag, a transfer between one's
    /// own accounts, money paid back (or paying back).
    static func markSymbols(_ transaction: Transaction, tagged: Bool, transfers: Set<String>? = nil) -> [String] {
        var symbols: [String] = []
        if transaction.isWaitingReceipt { symbols.append("clock") }
        if tagged { symbols.append("tag") }
        // An amount in another currency has its own mark; the two arrows only for a transfer (`isNotCounted`, by the
        // dashboard's transfer categories where the list gives them).
        if transaction.isForeignCurrency {
            symbols.append("globe")
        } else if transfers.map(transaction.isNotCounted) ?? transaction.countsOnNoSide {
            symbols.append("arrow.left.arrow.right")
        }
        if PaybackWording.rowLine(transaction, name: { _ in nil }) != nil { symbols.append("arrow.uturn.backward") }
        return symbols
    }

    /// Ink, as every amount; ink 2 for a row that counts nothing (money paid back covers it, or a transfer between
    /// one's own accounts, counted on no side).
    private var amountInk: LookColor {
        PaybackWording.countsNothing(transaction) || transaction.countsOnNoSide ? AresiumColor.ink2 : AresiumColor.ink
    }

    /// The words a second line would give: the place or the receipt's state (a linked payment: why it counts what it
    /// does), after the category's name where the list mixes categories.
    static func line(_ transaction: Transaction, category: String?, store: DashboardStore) -> String {
        if transaction.isForeignCurrency { return transaction.foreignLine() }
        // Which account a transfer is seen from (its name often says only the other one).
        if transaction.countsOnNoSide, let account = transaction.accountName { return account }
        let line = PaybackWording.rowLine(transaction) { store.paybackName($0) }
            ?? ReceiptRowWording.line(transaction, movement: store.cashMovement(transaction.receiptId))
        guard let category else { return line }
        return DayPageWording.line(category: category, listLine: line)
    }
}

/// What VoiceOver reads for a payment row: its name, its day, its line, its marks and its amount with the sign, as
/// one label, so the day the list's heading shows is never lost on the row.
nonisolated enum PaymentRowSpeech {
    static func label(title: String, day: String, line: String, marks: [String], amount: String) -> String {
        ([title, day, line] + marks + [amount]).filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// A payment list's day headings: a heading before each row whose day differs from the row's above it, so a list
/// newest first names each day once.
nonisolated enum PaymentDays {
    static func heading(at index: Int, days: [String]) -> String? {
        guard days.indices.contains(index) else { return nil }
        return index == 0 || days[index - 1] != days[index] ? days[index] : nil
    }

    /// Each listed day's total, money in less money out: the amounts under its heading added up as the rows show them.
    static func totals(_ amounts: [(day: String, amount: Double)]) -> [String: Double] {
        amounts.reduce(into: [:]) { $0[$1.day, default: 0] += $1.amount }
    }

    /// A day's total as its heading writes it: with its sign, a zero without one.
    static func totalText(_ total: Double, language: AppLanguage = .current) -> String {
        abs(total) < 0.005 ? String(Money.transaction(0, language: language).dropFirst())
            : Money.transaction(total, language: language)
    }
}

extension PaymentListEntry {
    /// The day the entry is listed at: its payment's, or a summed row's newest payment's.
    var listDay: String {
        switch self {
        case let .payment(row, _): String(row.transaction.date.prefix(10))
        case let .summed(sum): String(sum.newest.date.prefix(10))
        }
    }

    /// What the entry adds to its days' totals: its payment's amount as the row counts it (`Transaction.listedAmount`),
    /// or a summed row's payments each on its own day, never the sum the row shows (which adds up transfers too).
    var dayAmounts: [(day: String, amount: Double)] {
        switch self {
        case let .payment(row, _): [(day: String(row.transaction.date.prefix(10)), amount: row.transaction.listedAmount)]
        case let .summed(sum):
            sum.rows.map { (day: String($0.transaction.date.prefix(10)), amount: $0.transaction.listedAmount) }
        }
    }
}

extension PaymentList {
    /// The totals its day headings show, or nil while a row adds up a name's payments: such a row spans several days
    /// and stands at its newest one, so no heading's total could match the rows under it; the headings show the day alone.
    var dayTotals: [String: Double]? {
        let summed = entries.contains { if case .summed = $0 { true } else { false } }
        return summed ? nil : PaymentDays.totals(entries.flatMap(\.dayAmounts))
    }
}

extension Transaction {
    /// What a payment's row adds to its day's total: the amount as it counts; nothing for a transfer between one's own
    /// accounts or an amount in a currency left uncounted.
    var listedAmount: Double { countsOnNoSide || uncountedCurrency != nil ? 0 : countedAmount }
}

/// A day's heading in a payment list, as All payments writes it (`PaymentDayLine`): the day in small capitals and, where
/// the list gives one, the day's total; a heading for VoiceOver with the whole date.
struct PaymentDayHeading: View {
    let date: String
    var total: String? = nil

    var body: some View {
        PaymentDayLine(date: date, total: total)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: PaymentDayLine.spoken(date, total: total)))
            .accessibilityAddTraits(.isHeader)
    }
}

/// A payment list's day heading: the day in capitals, small and spaced, in the second ink ("›" in steel after it where
/// the heading opens the day's page), and at the end the day's total, money in less money out, where the list gives one.
/// At accessibility sizes the total stands under the day, so neither breaks inside a word.
struct PaymentDayLine: View {
    let date: String
    var total: String? = nil
    var opens = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                day
                if let total { amount(total) }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                day
                Spacer(minLength: 0)
                if let total { amount(total) }
            }
            .frame(minHeight: 44)
        }
    }

    private var day: some View {
        Text("\(Text(verbatim: MonthPagesWording.dayHeading(date).uppercased(with: AppLanguage.current.locale)).foregroundStyle(AresiumColor.ink2))\(Text(verbatim: opens ? "\u{00A0}›" : "").foregroundStyle(AresiumColor.steel))")
            .font(.system(.footnote, weight: .semibold)).tracking(0.8)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The day's total, on one line.
    private func amount(_ total: String) -> some View {
        Text(verbatim: total).font(.system(.footnote, weight: .semibold)).monospacedDigit()
            .foregroundStyle(AresiumColor.ink2).lineLimit(1).fixedSize()
    }

    /// What VoiceOver reads: the whole date, year included, then the day's total.
    static func spoken(_ date: String, total: String?) -> String {
        ([DayPageWording.title(date)] + [total].compactMap { $0 }).joined(separator: ", ")
    }
}
