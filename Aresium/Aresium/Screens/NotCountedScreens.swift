import SwiftUI

/// The heading over payments that count nowhere, written as the list's day headings are, in the second ink.
struct NotCountedHeading: View {
    let palette: Palette

    var body: some View {
        Text(String(localized: "Not counted"))
            .font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.ink2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .accessibilityAddTraits(.isHeader)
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
        .rowGround()            // the swipe slides the row over its actions
        .contentShape(Rectangle())
    }
}
