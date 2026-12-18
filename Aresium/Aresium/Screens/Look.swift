import SwiftUI

/// The app's type scale: the big number (`BigNumber`, Numbers' result), a page's figure (a total at a page's top), a
/// section's heading, a row's title with its amount, and secondary text. Nothing else on a dashboard screen.
enum TypeScale {
    /// A total at the top of a page (a side's, a category's month, a name's, the accounts').
    static let figure = Font.system(.title, weight: .bold).monospacedDigit()
    /// A section's heading above its card ("Months", "Details").
    static let heading = Font.system(.headline)
    /// A row's title on a card.
    static let rowTitle = Font.system(.subheadline, weight: .medium)
    /// A row's amount, beside its title.
    static let rowAmount = Font.system(.subheadline, weight: .semibold).monospacedDigit()
    /// Everything quieter: a line under a title, a label over a figure, a note under a card.
    static let secondary = Font.system(.footnote)
    static let secondaryStrong = Font.system(.footnote, weight: .medium)
}

/// The spacing system: the screen's margin for cards, the margin for words on the wall (in line with the cards' words), a
/// card's inner margin, and the gaps between sections.
enum Spacing {
    /// From the screen's edge to a card.
    static let card: CGFloat = 16
    /// From the screen's edge to words on the wall: in line with the words inside a card.
    static let wall: CGFloat = 20
    /// A card's inner margin, left and right.
    static let inner: CGFloat = 16
    /// Between a section's heading and its card, and between cards of one section.
    static let tight: CGFloat = 8
    /// Between sections.
    static let section: CGFloat = 28
    /// A card's corner.
    static let radius: CGFloat = 18
    /// Where the words of an action row start (`ActionRow`: its 32 pt symbol and the gap): its hairline begins there.
    static let actionText: CGFloat = inner + 32 + 12
}

extension View {
    /// The content on an inset card: the card's surface (no edge, no shadow; red mode its hairline), at the screen's
    /// card margin. The content sets its own inner padding (rows run to the card's edges for their tap area).
    func insetCard(_ palette: Palette, margin: CGFloat = Spacing.card) -> some View {
        let shape = RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous)
        return background(palette.card, in: shape)
            .overlay { shape.strokeBorder(palette.cardEdge) }
            .padding(.horizontal, margin)
    }

    /// A block of rows: in the new look on the wall at the card's margin without a box, with a hairline above it where
    /// `rule` (rows draw their own between them); in today's look on an inset card (`insetCard`).
    func rowBlock(_ palette: Palette, rule: Bool = false, margin: CGFloat = Spacing.card) -> some View {
        modifier(RowBlock(palette: palette, rule: rule, margin: margin))
    }
}

private struct RowBlock: ViewModifier {
    let palette: Palette
    let rule: Bool
    let margin: CGFloat
    @Environment(\.showsRedesign) private var redesign

    @ViewBuilder func body(content: Content) -> some View {
        if redesign {
            content
                .overlay(alignment: .top) { if rule { CardDivider(palette: palette) } }
                .padding(.horizontal, margin)
        } else {
            content.insetCard(palette, margin: margin)
        }
    }
}

/// The hairline between two rows of a card, from where the rows' words start (`inset`) to the card's right edge.
struct CardDivider: View {
    let palette: Palette
    var inset: CGFloat = Spacing.inner

    var body: some View {
        Rectangle().fill(palette.separator).frame(height: 0.5).padding(.leading, inset).accessibilityHidden(true)
    }
}

/// A section's heading on the wall, in line with its card's words, with an optional way somewhere at the right ("See
/// all ›"); below each other where a larger text size leaves no room for both.
struct CardHeading<Trailing: View>: View {
    let title: String
    let palette: Palette
    @ViewBuilder let trailing: Trailing

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                heading.lineLimit(1)
                Spacer(minLength: 8)
                trailing.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 6) {
                heading
                trailing
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Spacing.wall)
    }

    private var heading: some View {
        Text(verbatim: title).font(TypeScale.heading).foregroundStyle(palette.ink).accessibilityAddTraits(.isHeader)
    }
}

extension CardHeading where Trailing == EmptyView {
    init(title: String, palette: Palette) {
        self.init(title: title, palette: palette) { EmptyView() }
    }
}

/// A way somewhere beside a section's heading: its words in the second ink at the row titles' size, a chevron after.
struct HeadingLink: View {
    let text: String
    let palette: Palette

    var body: some View {
        HStack(spacing: 3) {
            Text(verbatim: text).font(TypeScale.secondaryStrong)
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
        }
        .foregroundStyle(palette.secondary)
        .minimumTapArea()
    }
}

// MARK: - the month's picture

/// How a page's total divides into its categories: one split bar in the categories' colours above
/// their rows, so "rent is almost half" shows without reading. Display only: it opens nothing.
struct SplitBar: View {
    let segments: [SplitShares.Segment]
    let spoken: String
    let palette: Palette
    private static let height: CGFloat = 12
    @Environment(\.displayScale) private var scale

    var body: some View {
        Canvas { context, size in
            // Round shared edges, so a fractional width never leaves a seam between two colours.
            var start: CGFloat = 0
            var end: CGFloat = 0
            for segment in segments {
                end += size.width * segment.fraction
                let edge = (end * scale).rounded() / scale
                let rect = CGRect(x: start, y: 0, width: edge - start, height: size.height)
                context.fill(Path(rect), with: .color(color(segment)), style: FillStyle(antialiased: false))
                start = edge
            }
        }
        .frame(height: Self.height)
        .clipShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Split by category"))
        .accessibilityValue(Text(verbatim: spoken))
    }

    /// A category's colour (red mode, where categories have none: its ink, quieter for each smaller part); the parts too
    /// small to see apart, together in the quiet grey.
    private func color(_ segment: SplitShares.Segment) -> Color {
        guard let stored = segment.color else { return palette.muted.opacity(0.4) }
        if palette.red { return palette.ink.opacity(max(0.25, 0.9 - Double(segment.order) * 0.15)) }
        return palette.categoryMark(stored)
    }
}
