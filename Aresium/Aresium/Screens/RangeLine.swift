import SwiftUI

/// A small label: a page's months, the label over a figure, the year a list goes on in. The type
/// scale's secondary text as written, no longer small spaced capitals.
struct CapsLabel: View {
    let text: String
    let color: Color

    var body: some View {
        Text(verbatim: text).font(TypeScale.secondaryStrong).foregroundStyle(color)
    }
}

struct CapsLink: View {
    let text: String
    /// Where the chevron points: to a page or a later month, to an earlier one, or down to a menu.
    var chevron = Edge.trailing
    let palette: Palette

    var body: some View {
        HStack(spacing: 4) {
            if chevron == .leading { symbol("chevron.left") }
            CapsLabel(text: text, color: palette.secondary).multilineTextAlignment(.leading)
            if chevron == .trailing { symbol("chevron.right") }
            if chevron == .bottom { symbol("chevron.down") }
        }
        .foregroundStyle(palette.secondary)
        .minimumTapArea()
    }

    private func symbol(_ name: String) -> some View {
        Color.clear.frame(width: chevron == .bottom ? 10 : 7, height: 10)
            .overlay { Image(systemName: name).font(.system(size: 10, weight: .semibold)) }
            .accessibilityHidden(true)
    }
}

struct RangeLine: View {
    let store: DashboardStore
    let palette: Palette
    let scope: DashboardScope
    var picksMonth = false

    var body: some View {
        if scope.isCurrent, let other = store.otherMonth(scope), let shown = store.month(scope) {
            let link = OtherMonthLink(month: other, later: other.key > shown.key, palette: palette) {
                store.showCurrent(month: other.key)
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    range.lineLimit(1)
                    Spacer(minLength: 8)
                    link.lineLimit(1)
                }
                VStack(alignment: .leading, spacing: 6) {
                    range
                    link
                }
            }
        } else {
            range
        }
    }

    @ViewBuilder private var range: some View {
        if picksMonth, scope.isCurrent, let months = store.dashboard?.selectableMonths, months.count > 1,
           let shown = store.month(scope) {
            MonthMenu(months: months, shown: shown, palette: palette) { store.showCurrent(month: $0) }
        } else {
            CapsLabel(text: store.rangeLabel(scope), color: palette.muted)
        }
    }
}

private struct MonthMenu: View {
    let months: [Month]
    let shown: Month
    let palette: Palette
    let show: (String) -> Void

    var body: some View {
        Menu {
            Picker(selection: Binding(get: { shown.key }, set: { show($0) })) {
                ForEach(months.reversed()) { Text(verbatim: ResultWording.month($0)).tag($0.key) }
            } label: { EmptyView() }
            .pickerStyle(.inline)
        } label: {
            CapsLink(text: shown.isLeftOut ? CurrentMonthWording.other(shown) : shown.title(),
                     chevron: .bottom, palette: palette)
        }
        .menuOrder(.fixed)
        .accessibilityLabel(Text("Month"))
        .accessibilityValue(Text(verbatim: ResultWording.month(shown)))
        .accessibilityIdentifier("monthMenu")
    }
}

private struct OtherMonthLink: View {
    let month: Month
    /// The month comes after the one shown (the chevron points forward).
    let later: Bool
    let palette: Palette
    let show: () -> Void

    var body: some View {
        let words = CurrentMonthWording.other(month)
        Button(action: show) { CapsLink(text: words, chevron: later ? .trailing : .leading, palette: palette) }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: words))
            .accessibilityIdentifier("otherMonth")
    }
}
