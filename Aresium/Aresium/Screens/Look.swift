import SwiftUI

/// The app's type scale: the big number (`BigNumber`, Numbers' result), a section's heading, a row's title with its
/// amount, and secondary text. Nothing else on a dashboard screen.
enum TypeScale {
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
    /// Where the words of an action row start (`ActionRow`: its 32 pt symbol and the gap): its hairline begins there.
    static let actionText: CGFloat = inner + 32 + 12
}

extension View {
    /// The content on an inset card: the card's surface (no edge, no shadow; red mode its hairline), at the screen's
    /// card margin. The content sets its own inner padding (rows run to the card's edges for their tap area).
    func insetCard(_ palette: Palette, margin: CGFloat = Spacing.card) -> some View {
        let shape = RoundedRectangle(cornerRadius: AresiumRadius.large, style: .continuous)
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
