import SwiftUI

/// The small heading over payments that count nowhere, in the small capitals of the app's other sections.
struct NotCountedHeading: View {
    let palette: Palette

    var body: some View {
        Text(verbatim: String(localized: "Not counted").uppercased())
            .font(Font.system(.caption2, weight: .semibold)).tracking(1.3).foregroundStyle(AresiumColor.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .accessibilityAddTraits(.isHeader)
    }
}

struct NotCountedSection: View {
    let rows: [NotCountedRow]
    /// The month's payments not in euros; nil without any.
    let foreign: ForeignCurrencyRow?
    let palette: Palette
    let open: (NotCountedRow) -> Void
    let openForeign: () -> Void

    var body: some View {
        if !rows.isEmpty || foreign != nil {
            Rectangle().fill(AresiumColor.rowLine).frame(height: 1).padding(.horizontal, 12).padding(.vertical, 6)
            NotCountedHeading(palette: palette).padding(.top, 10).padding(.bottom, 2)
            ForEach(rows) { row in
                Button { open(row) } label: {
                    NotCountedRowLabel(icon: row.category.icon, color: row.category.color, title: row.category.shownName,
                                       caption: row.caption(), amounts: [Money.total(row.amount)], palette: palette)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("notCounted-\(row.meaning)")
            }
            if let foreign {
                let tile = ForeignCurrencyRow.tile()
                Button(action: openForeign) {
                    NotCountedRowLabel(icon: tile.icon, color: tile.color, title: tile.name,
                                       caption: ForeignCurrencyRow.caption(), amounts: foreign.sums.map { $0.text() },
                                       palette: palette)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("notCounted-foreignCurrency")
            }
        }
    }
}

private struct NotCountedRowLabel: View {
    let icon: String
    /// The category's colour as stored (its symbol's, `CategoryTile`).
    let color: String
    let title: String
    let caption: String
    let amounts: [String]
    let palette: Palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            CategoryTile(icon: icon, color: color, palette: palette).accessibilityHidden(true)
            RowColumns {
                VStack(alignment: .leading, spacing: 3) {
                    WholeWords(title).font(Font.system(.subheadline, weight: .semibold))
                    Text(verbatim: caption).font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            } amount: {
                // Below the words at the accessibility sizes (`RowColumns`), where they start at the left edge too.
                VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                    ForEach(amounts, id: \.self) { amount in
                        Text(verbatim: amount).font(Font.system(.footnote, weight: .semibold).monospacedDigit()).foregroundStyle(AresiumColor.ink2).fixedSize()
                    }
                }
            }
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .medium)).foregroundStyle(AresiumColor.muted)
                .accessibilityHidden(true)
        }
        .foregroundStyle(AresiumColor.ink).padding(.horizontal, 12).padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A payment that counts nowhere on its name's page, as the payment rows (`LookPaymentLabel`): the category's bare
/// symbol, the day in the name's place (every row there has the page's name), the category and the account under it,
/// the amount signed and in ink.
struct NotCountedPaymentLabel: View {
    let payment: NotCountedPayment
    let palette: Palette

    var body: some View {
        HStack(spacing: 12) {
            LookSymbol(name: CategorySymbol.name(for: payment.category.icon), color: payment.category.color)
            VStack(alignment: .leading, spacing: 2) {
                LookText(payment.day())
                LookText(payment.line(), .note, ink: AresiumColor.ink2)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            LookText(ForeignMoney.payment(payment.transaction.amount, currency: payment.transaction.uncountedCurrency?.code),
                     .bodyStrong)
                .monospacedDigit().fixedSize()
        }
        .padding(.vertical, 8)
        .frame(minHeight: LookSpace.row)
        .background(AresiumColor.ground)            // the swipe slides the row over its actions
        .contentShape(Rectangle())
    }
}
