import SwiftUI

struct NumbersScreen: View {
    let store: DashboardStore
    let palette: Palette
    /// Current, or as it opens (a card of the chooser).
    var scope = DashboardScope.current
    let band: AresiumBand
    var openGuide: (() -> Void)? = nil
    var openCategories: (() -> Void)? = nil
    var openImports: (() -> Void)? = nil
    var rest = StartRest.unkept
    let pick: (DashboardRoute) -> Void
    @State private var position = ScrollPosition(edge: .top)
    /// The numbers are scrolled out of sight, if only in part: a month picked then brings them back.
    @State private var numbersAway = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let top: CGFloat = 30

    var body: some View {
        VStack(spacing: 0) {
            DashboardStatus(store: store, palette: palette)
            ScrollViewReader { proxy in
                WordmarkScrollView {
                    content
                } band: { _ in band }
                .refreshable { await store.reload() }.scrollBounceBehavior(.always)
                .scrollPosition($position)
                .onScrollGeometryChange(for: Bool.self) { GraphMotion.offset($0) > Self.top } action: { _, away in
                    numbersAway = away
                }
                .rests(rest, on: .expenses, position: $position)
                .tourScrollsToTarget()
                #if DEBUG
                .task(id: store.dashboard == nil) {
                    guard store.dashboard != nil, !rest.isPicture else { return }
                    // Screenshots, as on the other start pages: `-scrollToEnd`, `-scrollGraph <points>`.
                    try? await Task.sleep(for: .milliseconds(300))
                    if LaunchArguments.current.contains("-scrollToEnd") { proxy.scrollToWordmark() }
                    if let points = LaunchArguments.value("-scrollGraph").flatMap(Double.init) { position.scrollTo(y: points) }
                }
                #endif
            }
        }
    }

    @ViewBuilder private var content: some View {
        if let months = store.resultMonths {
            if let month = store.month(scope), let result = store.result(scope) {
                VStack(spacing: 0) {
                    monthNumber(month, result: result, lastPayment: months.lastPayment)
                        .padding(.horizontal, Spacing.wall).padding(.top, Self.top)
                    SideCards(result: result, palette: palette) { pick(DashboardRoute(monthPage: month.key, side: $0)) }
                        .padding(.horizontal, Spacing.card).padding(.top, 24)
                    if store.dashboard?.accounts != nil {
                        if let page = store.accountsPage() {
                            if page.accounts.months[month.key] != nil {
                                Button { pick(.accounts(month: month.key)) } label: {
                                    AccountsRow(row: page.numbersRow(month.key), palette: palette)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("accountsRow")
                                .insetCard(palette)
                                .padding(.top, 12)
                            }
                        } else {
                            Text("Accounts unavailable").font(AppFont.text(14)).foregroundStyle(palette.secondary)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .padding(.horizontal, Spacing.wall).padding(.top, 12)
                        }
                    }
                    if store.everyImportLeftOut, let openImports {
                        ListCard(symbol: "tray.and.arrow.down", title: String(localized: "No bank payment counts"),
                                 line: String(localized: "Every import with bank payments is left out. Open Imports to take one back in."),
                                 palette: palette, open: openImports)
                            .accessibilityIdentifier("openImports")
                            .padding(.horizontal, Spacing.card).padding(.top, 18)
                    }
                    if let openCategories, store.waitsForCategories {
                        CategoriesCard(palette: palette, open: openCategories).padding(.horizontal, Spacing.card).padding(.top, 18)
                    }
                    MonthsList(months: months, names: store.dashboard?.months ?? [], shown: month.key, palette: palette,
                               openOverview: { pick(.overview()) }, show: show)
                        .padding(.top, Spacing.section)
                }
            } else {
                EmptyMessage(text: store.emptyNumbersMessage, palette: palette)
                let leftOut = openImports != nil && store.everyImportLeftOut
                if leftOut, let openImports {
                    ImportsLink(tint: palette.secondary, action: openImports).padding(.top, -14)
                }
                if !months.isEmpty {
                    MonthsList(months: months, names: store.dashboard?.months ?? [], shown: "", palette: palette,
                               openOverview: { pick(.overview()) }, show: show)
                        .padding(.top, 24)
                }
                if !leftOut, let openGuide { GuideLink(tint: palette.secondary, action: openGuide).padding(.top, -14) }
            }
        }
    }

    @ViewBuilder private func monthNumber(_ month: Month, result: MonthResult, lastPayment: String?) -> some View {
        let number = MonthNumber(month: month, result: result, lastPayment: lastPayment, palette: palette)
        if let page = store.accountsPage(), page.accounts.months[month.key] != nil {
            Button { pick(.accounts(month: month.key)) } label: { number.contentShape(Rectangle()) }
                .buttonStyle(.plain)
        } else {
            number
        }
    }

    /// A month of the list: its numbers above, in place.
    private func show(_ month: String) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { store.showCurrent(month: month) }
        guard numbersAway else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { position.scrollTo(edge: .top) }
    }
}

private struct ImportsLink: View {
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text("Open Imports").font(AppFont.text(13.5, weight: .semibold))
                Image(systemName: "arrow.right").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(tint)
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("openImports")
    }
}

// MARK: - the month in numbers

private struct AccountsRow: View {
    let row: AccountsPage.NumbersRow
    let palette: Palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            RowColumns {
                VStack(alignment: .leading, spacing: 2) {
                    WholeWords(String(localized: "Accounts")).font(TypeScale.rowTitle).foregroundStyle(palette.ink)
                    if let change = row.change {
                        Text(verbatim: change).font(TypeScale.secondary).foregroundStyle(palette.secondary)
                    }
                    if let prompt = row.prompt {
                        Text("\(Text(Image(systemName: "plus.circle.fill"))) \(Text(verbatim: prompt))")
                            .font(TypeScale.secondaryStrong).foregroundStyle(palette.accent)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            } amount: {
                if row.prompt == nil {
                    VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                        Text(verbatim: row.total).font(TypeScale.rowAmount).foregroundStyle(palette.ink).fixedSize()
                        if let caption = row.caption {
                            Text(verbatim: caption).font(TypeScale.secondary).foregroundStyle(palette.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.muted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Spacing.inner).padding(.vertical, 13)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: row.spoken))
    }
}

/// The month, its result as the screen's one big number, and what the number is.
private struct MonthNumber: View {
    let month: Month
    let result: MonthResult
    /// The running month's newest bank payment.
    let lastPayment: String?
    let palette: Palette

    var body: some View {
        let title = ResultWording.month(month)
        let caption = ResultWording.caption(running: month.partial, lastPayment: lastPayment)
        // The big number's line keeps about a third of its size free above and below its figures: the month and the
        // caption move into that room, so the three read as one.
        VStack(spacing: 0) {
            CapsLabel(text: title, color: palette.secondary)
            BigNumber(text: Money.signedTotal(result.value))
                .foregroundStyle(month.partial ? palette.secondary : palette.ink)
                .padding(.top, -4)
            Text(verbatim: caption).font(AppFont.text(14.5, weight: .medium)).foregroundStyle(palette.secondary)
                .padding(.top, -8)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [title, caption, ResultWording.spoken(result.value)].joined(separator: ", ")))
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("monthNumber")
    }
}

/// An amount as large as its room lets it stand on one line, up to 72 pt. It does not grow with the text size: larger it
/// would not fit, and the amounts on the cards stop growing below it.
private struct BigNumber: View {
    let text: String
    private static let sizes = stride(from: CGFloat(72), through: 36, by: -4)

    var body: some View {
        ZStack {
            // The largest size's height, so a longer amount moves nothing below it.
            number("0", 72).hidden()
            ViewThatFits(in: .horizontal) {
                ForEach(Array(Self.sizes), id: \.self) { number(text, $0).lineLimit(1) }
            }
        }
        .dynamicTypeSize(.large)
    }

    /// The figures stand closer than the font sets them, the sign a little apart. The euro sign is smaller, so the
    /// figures carry the number: before them (English) at their top, as on a price, after them (German) on their line,
    /// close by, where the font's full space left a gap as wide as a figure.
    private func number(_ text: String, _ size: CGFloat) -> Text {
        let parts = AmountParts(text)
        let unit = (size * 0.58).rounded()
        func run(_ text: String, _ size: CGFloat, weight: Font.Weight = .bold, tracking: CGFloat = 0,
                 raised: CGFloat = 0) -> AttributedString {
            var piece = AttributedString(text)
            piece.font = AppFont.amount(size, weight: weight)
            piece.tracking = tracking
            piece.baselineOffset = raised
            return piece
        }
        // The sign stands a little apart from what follows. Space Grotesk's plus and minus are equally wide and carry a
        // tenth of the size free on each side (v3; JetBrains Mono's minus was narrower and moved closer), so they stand
        // closer than the font sets them, a little less before a small euro sign than before the figures.
        let signTracking = parts.leading.isEmpty ? -size / 30 : -size / 48
        var line = run(parts.sign, size, tracking: signTracking)
        if !parts.leading.isEmpty {
            line += run(parts.leading, unit, weight: .semibold, tracking: size / 40, raised: (size - unit) * 0.70)
        }
        line += run(parts.figures, size, tracking: -size / 24)
        if !parts.trailing.isEmpty {
            line += run(" ", size / 5)
            line += run(parts.trailing, unit, weight: .semibold)
        }
        return Text(line)
    }
}

/// An amount as the big number draws it: its sign, a currency before or after the figures, and the figures, so each can
/// have its own size. Spaces around the currency go; text without figures is all figures.
struct AmountParts: Equatable {
    var sign = "", leading = "", figures = "", trailing = ""

    init(_ text: String) {
        guard let first = text.firstIndex(where: \.isNumber), let last = text.lastIndex(where: \.isNumber) else {
            figures = text
            return
        }
        let head = text[..<first]
        sign = String(head.prefix { "+−-".contains($0) })
        leading = head.dropFirst(sign.count).trimmingCharacters(in: .whitespaces)
        figures = String(text[first...last])
        trailing = text[text.index(after: last)...].trimmingCharacters(in: .whitespaces)
    }

    init(sign: String = "", leading: String = "", figures: String, trailing: String = "") {
        (self.sign, self.leading, self.figures, self.trailing) = (sign, leading, figures, trailing)
    }
}

/// Income and expenses as two cards, beside each other while both amounts fit. A tap opens the month's page on that side.
private struct SideCards: View {
    let result: MonthResult
    let palette: Palette
    let open: (DashboardSide) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 12) { cards }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { cards }
                VStack(spacing: 12) { cards }
            }
        }
    }

    private var cards: some View {
        ForEach(ThreeNumbers.sides, id: \.self) { side in
            SideCard(side: side, amounts: ThreeNumbers.sides.map(amount), amount: amount(side), palette: palette) { open(side) }
                .tourAnchor(side == .expenses ? .expensesCard : nil)
        }
    }

    private func amount(_ side: DashboardSide) -> String { Money.total(side == .income ? result.income : result.expense) }
}

private struct SideCard: View {
    let side: DashboardSide
    /// Both cards' amounts: each keeps room for the longer one, so the two are equally wide.
    let amounts: [String]
    let amount: String
    let palette: Palette
    let open: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous)
        Button(action: open) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(verbatim: side.title).font(AppFont.text(15, weight: .semibold))
                        .foregroundStyle(palette.sideName(income: side == .income))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.muted)
                }
                ZStack(alignment: .leading) {
                    ForEach(amounts, id: \.self) { number($0).lineLimit(1).hidden() }
                    number(amount)
                }
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            }
            .padding(EdgeInsets(top: 16, leading: 16, bottom: 17, trailing: 15))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { RaisedCard(shape: shape, palette: palette) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: [side.title, amount].joined(separator: ", ")))
        .accessibilityIdentifier("card-" + side.rawValue)
    }

    private func number(_ text: String) -> some View {
        WholeWords(text).font(AppFont.amount(25, weight: .bold)).tracking(-0.4).foregroundStyle(palette.ink)
    }
}

/// The cards' surface: the inset cards' own, flat, no light, no shadow; red mode keeps its sheen and its edge.
struct RaisedCard: View {
    let shape: RoundedRectangle
    let palette: Palette

    var body: some View {
        shape.fill(palette.raisedCard)
            .overlay {
                if palette.red {
                    shape.fill(LinearGradient(colors: [palette.raisedSheen, .clear], startPoint: .top, endPoint: .bottom))
                }
            }
            .overlay { shape.strokeBorder(palette.raisedEdge) }
    }
}

// MARK: - the months

/// Every month with its result, newest first, on one card under the section's heading with the way to Overview.
private struct MonthsList: View {
    let months: ResultMonths
    /// The dashboard's months, for their names.
    let names: [Month]
    /// The month the numbers above are of.
    let shown: String
    let palette: Palette
    let openOverview: () -> Void
    let show: (String) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    /// Inside the card, the picked month's fill stands this far from the card's edges; the row's words a little further.
    private static let fillInset: CGFloat = 6
    private static let rowInset: CGFloat = Spacing.inner - fillInset

    var body: some View {
        let byKey = Dictionary(names.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let columns = ResultColumns(width: width - 2 * (Spacing.card + Self.fillInset + Self.rowInset),
                                    names: names.map { CurrentMonthWording.other($0) },
                                    amounts: months.years.flatMap(\.rows).filter(\.canSelect).map { Money.signedTotal($0.result.value) },
                                    typeSize: typeSize)
        VStack(spacing: 0) {
            CardHeading(title: String(localized: "Months"), palette: palette) { overview }
                .padding(.bottom, Spacing.tight)
            VStack(spacing: 0) {
                ForEach(months.years) { year in
                    if year.hasHeading {
                        CapsLabel(text: String(year.year), color: palette.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Self.rowInset).padding(.top, 14).padding(.bottom, 4)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(year.rows) { row in
                        if let month = byKey[row.month] {
                            ResultRow(month: month, row: row, scale: months.scale, columns: columns,
                                      picked: row.month == shown, palette: palette) { show(row.month) }
                                .disabled(!row.canSelect)
                                .tourAnchor(.month(row.month))
                        }
                    }
                }
            }
            .padding(Self.fillInset)
            .insetCard(palette)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private var overview: some View {
        Button(action: openOverview) { HeadingLink(text: String(localized: "Overview"), palette: palette) }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Overview"))
            .accessibilityIdentifier("overview")
            .tourAnchor(.overview)
    }
}

/// The months' columns, the same in every row: the amounts as wide as the longest, the bars up to 128 pt of what the names
/// leave. Where the text leaves them too little the bars go, and at the accessibility sizes the amount stands under the name.
struct ResultColumns: Equatable {
    /// The bars' width; nil: none.
    let bars: CGFloat?
    let amounts: CGFloat
    static let spacing: CGFloat = 12
    static let least: CGFloat = 56, most: CGFloat = 128

    init(width: CGFloat, names: [String], amounts: [String], typeSize: DynamicTypeSize) {
        let name = LongestWord.line(names, face: .spaceGrotesk, size: 15, weight: .medium, at: typeSize)
        self.amounts = LongestWord.amounts(amounts, face: .spaceGrotesk, size: 15, at: typeSize)
        let room = width - name - self.amounts - 2 * Self.spacing
        bars = typeSize.isAccessibilitySize || room < Self.least ? nil : min(room, Self.most)
    }
}

/// A month: its name, its result as a bar from the one line all rows share, and as an amount. The running month stands
/// quietly and has no bar, as its result isn't final.
private struct ResultRow: View {
    let month: Month
    let row: ResultMonths.Row
    let scale: ResultScale
    let columns: ResultColumns
    let picked: Bool
    let palette: Palette
    let show: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        Button(action: show) {
            Group {
                if let bars = columns.bars {
                    HStack(spacing: ResultColumns.spacing) {
                        name.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        bar.frame(width: bars)
                        amount.frame(width: columns.amounts, alignment: .trailing)
                    }
                } else {
                    RowColumns { name } amount: { amount }.padding(.vertical, 8)
                }
            }
            .padding(.horizontal, Spacing.inner - 6).frame(minHeight: 46)
            .background {
                if picked { shape.fill(palette.pickedRow).overlay { shape.strokeBorder(palette.pickedEdge) } }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: row.canSelect ? ResultWording.spoken(month, result: row.result) : CurrentMonthWording.other(month)))
        .accessibilityHint(row.canSelect ? Text("Shows its numbers above.") : Text(""))
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("month-" + month.key)
    }

    private var name: some View {
        Text(verbatim: CurrentMonthWording.other(month)).font(TypeScale.rowTitle)
            .foregroundStyle(month.partial ? palette.secondary : palette.ink)
    }

    @ViewBuilder private var amount: some View {
        if row.canSelect {
            Text(verbatim: Money.signedTotal(row.result.value)).font(TypeScale.rowAmount)
                .foregroundStyle(month.partial ? palette.secondary : palette.ink).lineLimit(1).fixedSize()
        }
    }

    /// The line runs through the rows; the bar goes from it to its side, rounded at its end.
    private var bar: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, line = scale.line(in: width)
            Rectangle().fill(palette.line).frame(width: 1).offset(x: min(line, width - 1))
            if !month.partial && !month.isLeftOut {
                let length = scale.length(row.result.value, in: width), gain = row.result.value > 0
                UnevenRoundedRectangle(topLeadingRadius: gain ? 0 : 3, bottomLeadingRadius: gain ? 0 : 3,
                                       bottomTrailingRadius: gain ? 3 : 0, topTrailingRadius: gain ? 3 : 0)
                    .fill(gain ? palette.gainBar : palette.expense)
                    .frame(width: length, height: 6)
                    .offset(x: gain ? line : line - length, y: (proxy.size.height - 6) / 2)
            }
        }
        .accessibilityHidden(true)
    }
}
