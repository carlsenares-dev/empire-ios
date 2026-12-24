import SwiftUI

// The look's pieces, built from its tokens only (`AresiumType`, `AresiumColor`): words, a category's bare symbol,
// rows you tap, links, section heads, tables with lined-up columns, notices, the loading line and a pushed page.

/// The look's measures: the margins, a row's height, the space between sections.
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

extension View {
    /// The words of a main button (`FormButtonStyle`) at any text size: on several lines where one is too narrow, never cut off.
    func wrapsInButton() -> some View {
        lineLimit(nil).minimumScaleFactor(1).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 8)
    }

    /// A field to type a name in, in the look of the login's fields.
    func lookField() -> some View {
        font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink)
            .padding(.horizontal, 14).frame(minHeight: 50)
            .background(AresiumColor.fill, in: RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous).strokeBorder(AresiumColor.rowLine))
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

/// Dashboard loading and retry status.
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
