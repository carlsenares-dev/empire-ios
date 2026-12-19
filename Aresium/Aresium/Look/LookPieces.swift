import SwiftUI

// The new look's pieces, built from its tokens only (`AresiumType`, `AresiumColor`): words, a category's bare symbol,
// rows you tap, links, section heads, tables with lined-up columns, notices, the loading line and a pushed page.

/// The new look's measures: the margins, a row's height, the space between sections.
enum LookSpace {
    static let margin: CGFloat = 24
    static let row: CGFloat = 56
    static let section: CGFloat = 40
}

/// Words in one of the type styles and one of the inks.
struct LookText: View {
    let text: String
    var style = AresiumType.body
    var ink = AresiumColor.ink

    init(_ text: String, _ style: AresiumType = .body, ink: LookColor = AresiumColor.ink) {
        self.text = text
        self.style = style
        self.ink = ink
    }

    var body: some View {
        Text(verbatim: text).aresiumType(style).foregroundStyle(ink)
    }
}

/// A name or a label on a row, in one of the type styles and one of the inks: its lines break between words, and where a
/// word is wider than the line at the larger sizes the name gets smaller until it fits (`WholeWords`), never broken at a
/// bare letter. The line limit comes from outside.
struct LookName: View {
    let text: String
    var style = AresiumType.body
    var ink = AresiumColor.ink

    init(_ text: String, _ style: AresiumType = .body, ink: LookColor = AresiumColor.ink) {
        self.text = text
        self.style = style
        self.ink = ink
    }

    var body: some View {
        WholeWords(text).aresiumType(style).foregroundStyle(ink)
    }
}

extension View {
    /// A sheet's title in its bar, inline; at the accessibility sizes, where beside the bar's buttons it would be cut or
    /// drawn smaller than they are, none there: the page shows it at its top instead (`SheetPageTitle`).
    func sheetTitle(_ title: String) -> some View { modifier(SheetTitle(title: title)) }
}

private struct SheetTitle: ViewModifier {
    let title: String
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content.navigationTitle(Text(verbatim: typeSize.isAccessibilitySize ? "" : title))
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// Words with web addresses in them ("Log in at banking.dkb.de."), each address kept whole wherever the line ends.
enum WebAddress {
    /// Names joined by dots ending in a top-level domain, with the path after it (its last dot is the sentence's).
    private static let address = #/(?:[A-Za-z0-9-]+\.)+(?:de|com|at|ch|eu|net|org|io)\b(?:/[A-Za-z0-9/._~%-]*[A-Za-z0-9/_~%-])?/#

    /// The words as one text, each address typeset by English rules, which never hyphenate it (German rules would:
    /// "ban-king.dkb.de"), with its own hyphens and slashes never ending a line. Font and colour come from outside.
    static func keptWhole(_ words: String) -> Text {
        let found = words.ranges(of: address)
        guard !found.isEmpty else { return Text(verbatim: words) }
        var parts = LocalizedStringKey.StringInterpolation(literalCapacity: 0, interpolationCount: found.count * 2 + 1)
        var start = words.startIndex
        for range in found {
            parts.appendInterpolation(Text(verbatim: String(words[start..<range.lowerBound])))
            parts.appendInterpolation(Text(verbatim: unbroken(words[range])).typesettingLanguage(Self.english))
            start = range.upperBound
        }
        parts.appendInterpolation(Text(verbatim: String(words[start...])))
        // Built at run time, so no catalog has its key: the parts show as they are.
        return Text(LocalizedStringKey(stringInterpolation: parts))
    }

    /// The address as it is drawn: a non-breaking hyphen for each hyphen and a word joiner between every two
    /// characters, so no line ends inside it and no hyphenation splits it.
    static func unbroken(_ address: Substring) -> String {
        String(address).replacing("-", with: "\u{2011}").map(String.init).joined(separator: "\u{2060}")
    }

    /// The addresses in `words`, as they are written.
    static func addresses(in words: String) -> [String] { words.ranges(of: address).map { String(words[$0]) } }

    private static let english = Locale.Language(identifier: "en")
}

/// Words with web addresses in them (`WebAddress`): at the larger text sizes drawn at the largest size up to the
/// person's at which each address, with what is joined to it ("(banking.dkb.de)."), fits on a line, so no address is
/// broken where the line ends. In English, which is typeset without hyphenation, every other word too: a word wider
/// than the line would break at a bare letter or before its closing bracket ("(transactions" over ")"); German
/// typesetting hyphenates such a word instead. Font, colour and line spacing come from outside.
struct WebAddressText: View {
    let text: String
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ text: String) { self.text = text }

    var body: some View {
        let words = WholeWords.words(of: text)
        let kept = AppLanguage.current == .german ? words.filter { !WebAddress.addresses(in: $0).isEmpty } : words
        let joined = Array(Set(kept)).sorted()      // each once: they are the ForEach's ids
        if joined.isEmpty || typeSize <= .large {
            whole
        } else {
            ViewThatFits(in: .horizontal) {
                ForEach(WholeWords.sizes(from: typeSize), id: \.self) { size in
                    ZStack {
                        ForEach(joined, id: \.self) { WebAddress.keptWhole($0).lineLimit(1).hidden() }
                        whole.frame(idealWidth: 1)
                    }
                    .dynamicTypeSize(size)
                }
                whole
            }
        }
    }

    private var whole: some View { WebAddress.keptWhole(text).fixedSize(horizontal: false, vertical: true) }
}

/// A sheet's title at the top of its page, at the accessibility sizes only (`sheetTitle`), in whole words.
struct SheetPageTitle: View {
    let title: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            LookName(title, .note, ink: AresiumColor.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// A row you tap: no chevron; while it is pressed, a fill behind it that reaches a little past the margins.
/// A button as plain words, no box: semibold, in ink or the destructive red, centred on a 44 pt line; dimmed while
/// pressed or off.
struct LookWordButtonStyle: ButtonStyle {
    var destructive = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, weight: .semibold))
            .foregroundStyle(destructive ? AnyShapeStyle(FormButtonStyle.dangerInk) : AnyShapeStyle(AresiumColor.ink))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed || !enabled ? 0.45 : 1)
    }
}

struct LookPressStyle: ButtonStyle {
    /// The pressed fill: the panel colour on the ground.
    var pressed = AnyShapeStyle(AresiumColor.fill)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .padding(.horizontal, 12)
            .background {
                RoundedRectangle(cornerRadius: AresiumRadius.large, style: .continuous).fill(pressed)
                    .opacity(configuration.isPressed ? 1 : 0)
            }
            .padding(.horizontal, -12)
    }
}

/// A category's bare symbol, no container, in the glyph's steel or the category's colour: filled and semibold, 19 pt in
/// a 28 pt box (a list's); or in lines, medium, 15 pt in a 24 pt box (a row on a month's page), or semibold, 13 pt in a
/// 24 pt box (beside a page's title). It grows with the text up to twice that.
struct LookSymbol: View {
    /// How the symbol is drawn.
    enum Drawn { case filled, row, title }

    let name: String
    /// The category's stored colour, drawn when Display says Colour; nil (Cash, a page's title): always steel.
    var color: String? = nil
    var drawn = Drawn.filled
    /// In its colour whatever Display says (Settings' category lists, where the colour is chosen).
    var alwaysColour = false
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 19
    @ScaledMetric(relativeTo: .body) private var box: CGFloat = 28
    @ScaledMetric(relativeTo: .body) private var rowSize: CGFloat = 15
    @ScaledMetric(relativeTo: .body) private var titleSize: CGFloat = 13
    @ScaledMetric(relativeTo: .body) private var lineBox: CGFloat = 24
    @Environment(\.categoryIcons) private var style
    @Environment(\.chrome) private var chrome

    var body: some View {
        let side = drawn == .filled ? min(box, 56) : min(lineBox, 48)
        Image(systemName: name)
            .symbolVariant(drawn == .filled ? .fill : .none)
            .font(font)
            .foregroundStyle(fill(side))
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }

    private var font: Font {
        switch drawn {
        case .filled: .system(size: min(size, 38), weight: .semibold)
        case .row: .system(size: min(rowSize, 30), weight: .medium)
        case .title: .system(size: min(titleSize, 26), weight: .semibold)
        }
    }

    /// Steel: the chrome's glyph; Colour: the category's hue.
    private func fill(_ side: CGFloat) -> AnyShapeStyle {
        if style == .colour || alwaysColour, let color { return AnyShapeStyle(CategoryHue.of(color).color) }
        return chrome.glyph.style(in: CGSize(width: side, height: side))
    }
}

/// A section's head in the Heading style, with what belongs at the end of its line (a table's column heads).
/// At the accessibility sizes that goes under the title (`RowColumns`).
struct LookSectionHead<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        // At the accessibility sizes what follows the title (a total) goes under it, so neither breaks inside a word.
        RowColumns(alignment: .firstTextBaseline) {
            LookName(title, .heading).accessibilityAddTraits(.isHeader)
        } amount: {
            trailing
        }
    }
}

extension LookSectionHead where Trailing == EmptyView {
    init(_ title: String) { self.init(title: title) { EmptyView() } }
}

/// A link: its words and "›" in steel. On a line of its own it takes the line's width; `fills: false` keeps it as
/// wide as its words, for links set side by side.
struct LookLink: View {
    let title: String
    var fills = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                LookText(title + "\u{00A0}›", ink: AresiumColor.steel).fixedSize(horizontal: false, vertical: true)
                if fills { Spacer(minLength: 0) }
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(LookPressStyle())
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(.isLink)
    }
}

// MARK: - Tables

/// A table's row. `ID` says what the row is (a category, Cash, a list of Not counted), so a tap is routed by it and
/// never by a name a person can type.
struct LookTableRow<ID: Hashable>: Identifiable {
    let id: ID
    var symbol: String? = nil
    /// The symbol's category colour as stored (`LookSymbol`).
    var color: String? = nil
    let name: String
    var detail: String? = nil
    var share: String? = nil
    var amount: String? = nil
    /// Ink 2 for an amount that counts in no total.
    var amountInk = AresiumColor.ink
    /// The row's test and screenshot name.
    var identifier: String? = nil
}

/// Names, an optional share column and amounts, on the ground. The columns line up across the rows: each is as wide as
/// its widest entry, its head included, measured once for the whole table. A row whose name does not fit beside them
/// stacks, its amount under its name, as every row does at the accessibility sizes.
struct LookTable<ID: Hashable>: View {
    let rows: [LookTableRow<ID>]
    var title: String? = nil
    var shareHead: String? = nil
    var amountHead: String? = nil
    /// A tap on a row; nil: the rows only show.
    var open: ((LookTableRow<ID>) -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize
    /// From the symbol's middle down to the name's baseline, so the symbol sits on the name's line.
    @ScaledMetric(relativeTo: .body) private var symbolDrop: CGFloat = 6
    /// The columns' widths as measured (nil before the first measure: each cell as wide as its own entry).
    @State private var shareWidth: CGFloat?
    @State private var amountWidth: CGFloat?

    var body: some View {
        let shares = Self.entries(rows.compactMap(\.share), head: shareHead)
        let amounts = Self.entries(rows.compactMap(\.amount), head: amountHead)
        let hasShares = rows.contains { $0.share != nil }
        let hasAmounts = rows.contains { $0.amount != nil }
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                LookSectionHead(title: title) {
                    if !typeSize.isAccessibilitySize {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            if hasShares, let shareHead {
                                cell(shareHead, width: shareWidth, style: .note, ink: AresiumColor.ink2)
                            }
                            if hasAmounts, let amountHead {
                                cell(amountHead, width: amountWidth, style: .note, ink: AresiumColor.ink2)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                }
                .padding(.bottom, 4)
            }
            ForEach(rows) { row in
                if let open {
                    Button { open(row) } label: { line(row, shares: hasShares, amounts: hasAmounts) }
                        .buttonStyle(LookPressStyle())
                        .accessibilityIdentifier(row.identifier ?? "")
                } else {
                    line(row, shares: hasShares, amounts: hasAmounts)
                }
            }
        }
        .background(alignment: .topLeading) {
            // Each column's entries once, unseen, at their own size: the widest sets the column's width.
            HStack(alignment: .top, spacing: 0) {
                widest(shares, style: .body).onGeometryChange(for: CGFloat.self) { $0.size.width } action: {
                    shareWidth = $0
                }
                widest(amounts, style: .bodyStrong).onGeometryChange(for: CGFloat.self) { $0.size.width } action: {
                    amountWidth = $0
                }
            }
            .hidden()
            .accessibilityHidden(true)
        }
    }

    /// A column's distinct entries and its head, each measured once.
    private static func entries(_ cells: [String], head: String?) -> [String] {
        Array(Set(cells + (head.map { [$0] } ?? []))).sorted()
    }

    private func widest(_ entries: [String], style: AresiumType) -> some View {
        ZStack { ForEach(entries, id: \.self) { LookText($0, style) } }.fixedSize()
    }

    private func line(_ row: LookTableRow<ID>, shares: Bool, amounts: Bool) -> some View {
        let drop = symbolDrop
        return Group {
            if typeSize.isAccessibilitySize {
                stacked(row)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        if let symbol = row.symbol {
                            LookSymbol(name: symbol, color: row.color)
                                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + drop }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            LookText(row.name).fixedSize()
                            if let detail = row.detail {
                                // A detail may wrap beside the columns; only the name decides whether the row stacks
                                // (no ideal width of its own, so ViewThatFits measures the row without it).
                                LookText(detail, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                                    .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if shares { cell(row.share ?? "", width: shareWidth, style: .body, ink: AresiumColor.ink2) }
                        if amounts { cell(row.amount ?? "", width: amountWidth, style: .bodyStrong, ink: row.amountInk) }
                    }
                    .padding(.vertical, 8)
                    .frame(minHeight: LookSpace.row)
                    stacked(row)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func stacked(_ row: LookTableRow<ID>) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if let symbol = row.symbol { LookSymbol(name: symbol, color: row.color) }
            VStack(alignment: .leading, spacing: 4) {
                LookText(row.name).fixedSize(horizontal: false, vertical: true)
                if let detail = row.detail {
                    LookText(detail, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                }
                if row.amount != nil || row.share != nil {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        if let amount = row.amount { LookText(amount, .bodyStrong, ink: row.amountInk) }
                        if let share = row.share { LookText(share, ink: AresiumColor.ink2) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .frame(minHeight: LookSpace.row)
    }

    /// A cell of a column: its entry at the column's end, the column as wide as its widest entry.
    private func cell(_ text: String, width: CGFloat?, style: AresiumType, ink: LookColor) -> some View {
        LookText(text, style, ink: ink).fixedSize().frame(width: width, alignment: .trailing)
    }
}

// MARK: - Notices, the loading line

/// A notice: one thing to act on, as a unit, on a filled panel; its action's words in steel.
struct LookNotice: View {
    let title: String
    let line: String
    let action: String
    let perform: () -> Void

    var body: some View {
        Button(action: perform) {
            VStack(alignment: .leading, spacing: 4) {
                LookText(title, .bodyStrong)
                LookText(line, .note, ink: AresiumColor.ink2)
                LookText(action + "\u{00A0}›", ink: AresiumColor.steel).padding(.top, 8)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .buttonStyle(NoticeStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private struct NoticeStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(configuration.isPressed ? AresiumColor.press : AresiumColor.fill,
                            in: RoundedRectangle(cornerRadius: AresiumRadius.large, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: AresiumRadius.large, style: .continuous))
        }
    }
}

/// While the numbers load, one quiet line; when they could not, what went wrong with Retry, on a filled panel.
struct LookStatus: View {
    let store: DashboardStore

    var body: some View {
        if store.isLoading {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).tint(AresiumColor.ink2)
                LookText(String(localized: "Loading dashboard…"), .note, ink: AresiumColor.ink2)
            }
            .padding(8)
        }
        if let error = store.error {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                LookText(error, .note).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { Task { await store.reload() } } label: {
                    LookText(String(localized: "Retry"), .bodyStrong, ink: AresiumColor.steel).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .disabled(store.isLoading)
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
            .background(AresiumColor.fill, in: RoundedRectangle(cornerRadius: AresiumRadius.large, style: .continuous))
            .padding(.horizontal, LookSpace.margin - 8)
            .accessibilityElement(children: .contain)
        }
    }
}

// MARK: - A pushed page

/// A page pushed from the Month screen: the back arrow, its subject in the Title style with what it covers under it,
/// then its content, on the ground. The back swipe stays the system's.
struct LookPage<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    /// Its numbers' store: while they load, and when they could not, the page says so with Retry (`LookStatus`), as the
    /// Month screen does, so figures a failed refresh left are never shown unmarked.
    let store: DashboardStore
    let back: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                LookBack(action: back)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, LookSpace.margin - 14)
            LookStatus(store: store)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 2) {
                        LookText(title, .title).fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("pageTitle")
                        if let subtitle {
                            LookText(subtitle, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.bottom, 20)
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, LookSpace.margin)
                .padding(.top, 4)
                .padding(.bottom, LookSpace.section)
            }
        }
        .background { AresiumWall() }
    }
}

/// Back: a plain chevron in steel, no bubble, 44 pt to tap.
struct LookBack: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .scaledFont(19, weight: .semibold)
                .foregroundStyle(AresiumColor.steel)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Back"))
    }
}
