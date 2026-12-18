import SwiftUI

/// Text that wraps between its words and never inside one: at the larger text sizes it is drawn at the largest size up to
/// the person's at which its longest word still fits the room. An amount is one word (its currency is joined to it), so
/// it is never cut. Font, colour and line limit come from outside.
struct WholeWords: View {
    let text: String
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ text: String) { self.text = text }

    var body: some View {
        if typeSize <= .large {
            whole
        } else {
            // Each candidate is as wide as its longest word, so the first that fits keeps every word on one line.
            ViewThatFits(in: .horizontal) {
                ForEach(Self.sizes(from: typeSize), id: \.self) { size in
                    ZStack {
                        ForEach(Self.words(of: text), id: \.self) { Text(verbatim: $0).lineLimit(1).hidden() }
                        whole.frame(idealWidth: 1)
                    }
                    .dynamicTypeSize(size)
                }
            }
        }
    }

    private var whole: some View { Text(verbatim: text).fixedSize(horizontal: false, vertical: true) }

    /// The person's size, then every smaller one down to the standard size.
    static func sizes(from typeSize: DynamicTypeSize) -> [DynamicTypeSize] {
        DynamicTypeSize.allCases.filter { $0 <= typeSize && $0 >= .large }.reversed()
    }

    static func words(of text: String) -> [String] {
        var seen = Set<Substring>()
        return text.split { $0 == " " || $0.isNewline }.filter { seen.insert($0).inserted }.map(String.init)
    }
}

/// A row's words with its amount: side by side, and at the accessibility sizes the amount below them, where beside it a
/// name would keep room for a few letters.
struct RowColumns<Words: View, Amount: View>: View {
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat = 12
    @ViewBuilder let words: Words
    @ViewBuilder let amount: Amount
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout {
            words.frame(maxWidth: .infinity, alignment: .leading)
            amount
        }
    }
}

/// A page's heading over its amount: the heading in the type scale's secondary size and its colour, the
/// amount below it as the page's figure, and an optional small word after the amount ("spent"); the word goes under the
/// amount where both don't fit on one line.
struct HeadingAmount: View {
    let title: String
    let color: Color
    /// nil while there is none (the dashboard is loading).
    let amount: String?
    var caption: String? = nil
    /// 21 and more: the page's figure; less (a second total under the first): a smaller one.
    var size: CGFloat = 21
    let palette: Palette

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            WholeWords(title).font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(color)
            if let amount {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        figure(amount).lineLimit(1)
                        small.lineLimit(1)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        WholeWords(amount).font(Font.system(size: figureSize, weight: .bold).monospacedDigit()).tracking(-0.4)
                        small
                    }
                }
                .foregroundStyle(AresiumColor.ink)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var figureSize: CGFloat { size >= 21 ? 30 : 22 }

    private func figure(_ amount: String) -> some View {
        Text(verbatim: amount).font(Font.system(size: figureSize, weight: .bold).monospacedDigit()).tracking(-0.4)
    }

    @ViewBuilder private var small: some View {
        if let caption { Text(verbatim: caption).font(Font.system(.footnote)).foregroundStyle(AresiumColor.ink2) }
    }
}

extension DynamicTypeSize {
    /// How many lines a text of `standard` lines takes as it grows: one more above the standard size, and at the
    /// accessibility sizes as many as it needs.
    func lines(_ standard: Int) -> Int? {
        isAccessibilitySize ? nil : self > .large ? standard + 1 : standard
    }
}
