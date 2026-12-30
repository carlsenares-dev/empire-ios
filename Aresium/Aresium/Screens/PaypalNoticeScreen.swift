import SwiftUI

struct PaypalNoticeScreen: View {
    let notice: PaypalNotice
    let store: DashboardStore
    let palette: Palette
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Transaction?
    @State private var menu = PaymentRowMenu()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                LookStatus(store: store)
                if let dashboard = store.dashboard {
                    let rows = notice.rows(in: dashboard)
                    let days = rows.map { String($0.transaction.date.prefix(10)) }
                    if rows.isEmpty {
                        FormNote(text: String(localized: "No payments to check."))
                    } else {
                        FormNote(text: notice.guidance(for: rows)).padding(.bottom, 12)
                    }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if let day = PaymentDays.heading(at: index, days: days) {
                            PaymentDayHeading(date: day).padding(.top, index == 0 ? 0 : PaymentDayHeading.gap)
                        }
                        PaymentRow(row: row, store: store, palette: palette, menu: menu, shortcuts: false) {
                            selection = $0
                        }
                    }
                }
            }
            .padding(.horizontal, LookSpace.margin).padding(.vertical, 16)
        }
        .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
        .navigationTitle("Bank payments to PayPal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }.tint(AresiumColor.ink)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .sheet(item: $selection) { payment in
            PaymentPageSheet(transaction: payment, store: store, palette: palette)
        }
        .asksForWindow { [selection?.id] }
    }
}
