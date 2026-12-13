import SwiftUI

struct MonthResultLine: View {
    let result: MonthResult
    let side: DashboardSide
    let palette: Palette

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(verbatim: result.oneLine(from: side)).lineLimit(1)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: result.otherSide(from: side))
                Text(verbatim: result.result())
            }
        }
        .font(TypeScale.secondary).foregroundStyle(palette.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: result.oneLine(from: side)))
        .accessibilityIdentifier("monthResult")
    }
}
