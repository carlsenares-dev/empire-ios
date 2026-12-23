import SwiftUI

/// The spacing system: the screen's margin for cards, the margin for words on the wall (in line with the cards' words), a
/// card's inner margin, and the gaps between sections.
enum Spacing {
    /// From the screen's edge to a card.
    static let card: CGFloat = 16
    /// From the screen's edge to words on the wall: in line with the words inside a card.
    static let wall: CGFloat = 20
    /// A card's inner margin, left and right.
    static let inner: CGFloat = 16
    /// Between sections.
    static let section: CGFloat = 28
    /// Where the words of an action row start (`ActionRow`: its 32 pt symbol and the gap): its hairline begins there.
    static let actionText: CGFloat = inner + 32 + 12
}

extension View {
    /// A block of rows on the wall at the card's margin, without a box, with a hairline above it where `rule` (rows draw
    /// their own between them).
    func rowBlock(_ palette: Palette, rule: Bool = false, margin: CGFloat = Spacing.card) -> some View {
        overlay(alignment: .top) { if rule { CardDivider(palette: palette) } }
            .padding(.horizontal, margin)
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
