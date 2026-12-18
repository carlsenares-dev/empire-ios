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

/// A payment's row in every payment list: its category's bare symbol (steel, or its colour where Display says so), the
/// name with its marks, a quiet line under it, and the amount in ink as the row counts it, with its sign. The list's day
/// headings give the date; VoiceOver reads the row as one, the date included (`PaymentRowSpeech`).
struct LookPaymentLabel: View {
    let transaction: Transaction
    /// The category's symbol and stored colour (`Category.icon`, `.color`).
    let icon: String
    let color: String?
    /// Where categories mix in the list (a month's, a day's): the line starts with the category's name.
    var lineCategory: String? = nil
    /// Listed here by a tag; its own category is another.
    var tagged = false
    /// Where the list has no day headings (a summed row's payments): the line starts with the payment's day.
    var dated = false
    let store: DashboardStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var symbolDrop: CGFloat = 6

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
        let drop = symbolDrop
        let symbol = LookSymbol(name: CategorySymbol.name(for: icon), color: color)
        Group {
            if typeSize.isAccessibilitySize {
                HStack(alignment: .top, spacing: 12) {
                    symbol
                    VStack(alignment: .leading, spacing: 4) {
                        words
                        LookText(amount, .bodyStrong, ink: amountInk)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    symbol.alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + drop }
                    words.frame(maxWidth: .infinity, alignment: .leading)
                    LookText(amount, .bodyStrong, ink: amountInk).fixedSize()
                }
                .padding(.vertical, 8)
            }
        }
        .frame(minHeight: LookSpace.row)
        .background(AresiumColor.ground)            // the swipe slides the row over its actions
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: PaymentRowSpeech.label(title: title, day: DayPageWording.title(String(transaction.date.prefix(10))),
                                                                  line: listLine, marks: marks, amount: amount)))
    }

    private var title: String { ReceiptRowWording.title(transaction, movement: store.cashMovement(transaction.receiptId)) }
    /// The line as the list writes it; with `dated`, after the payment's day (VoiceOver reads the day once, as on every row).
    private var listLine: String { Self.line(transaction, category: lineCategory, store: store) }
    private var line: String {
        dated ? MonthPagesWording.datedLine(String(transaction.date.prefix(10)), listLine: listLine) : listLine
    }
    private var amount: String { PaybackWording.rowAmount(transaction) }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                LookText(title).fixedSize(horizontal: false, vertical: true)
                if transaction.isWaitingReceipt {
                    // A card receipt counted until its bank payment comes: a quiet mark.
                    Image(systemName: "clock").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AresiumColor.ink2)
                }
                if tagged {
                    Image(systemName: "tag").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AresiumColor.ink2)
                }
            }
            if !line.isEmpty {
                LookText(line, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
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

    /// Ink, as every amount; ink 2 for a row that counts nothing (money paid back covers it).
    private var amountInk: LookColor {
        PaybackWording.countsNothing(transaction) ? AresiumColor.ink2 : AresiumColor.ink
    }

    /// The second line: the place or the receipt's state (a linked payment: why it counts what it does), after the
    /// category's name where the list mixes categories.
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
}

extension PaymentListEntry {
    /// The day the entry is listed at: its payment's, or a summed row's newest payment's.
    var listDay: String {
        switch self {
        case let .payment(row, _): String(row.transaction.date.prefix(10))
        case let .summed(sum): String(sum.newest.date.prefix(10))
        }
    }
}

/// A day's heading in a payment list: the day as the month's list writes it, a heading for VoiceOver with the whole
/// date.
struct PaymentDayHeading: View {
    let date: String

    var body: some View {
        HStack(spacing: 0) {
            LookText(MonthPagesWording.dayHeading(date), .bodyStrong).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: DayPageWording.title(date)))
        .accessibilityAddTraits(.isHeader)
    }
}
