import SwiftUI

/// The month page's bar (`IncomeBar`): its pieces side by side with a small gap, each at its true width (one too narrow
/// to see is not drawn), the first rounded at the start and the last at the end, then the empty part that is left; a
/// thin ink line where the income ends when more than it was spent; the words under it. Steel: each piece in the chrome's bar metal
/// (darker by rank, the rest darker still) with one soft light across the used part; Colour: each category in its own
/// colour, the rest flat grey, no light. Every piece has a fine light top edge and a dark bottom edge.
struct IncomeBarView: View {
    let bar: IncomeBar
    var showsCaption = true
    /// The category whose piece stands out while the others step back (`BarMatch`); nil: all alike.
    var matched: IncomeBar.Part? = nil
    /// Tap to match: a tap on a category's own piece names it; nil: the pieces take no taps.
    var tapPiece: ((IncomeBar.Part) -> Void)? = nil
    @Environment(\.chrome) private var chrome
    @Environment(\.categoryIcons) private var icons
    @Environment(\.windowLook) private var look

    /// The bar's height, the gap between pieces, the outer and inner corners, and the width of the income's mark.
    static let height: CGFloat = 30
    static let gap: CGFloat = 2
    static let outer: CGFloat = 9
    static let inner: CGFloat = 4
    static let mark: CGFloat = 2
    /// The pieces' opacity while another stands out: clearly behind it, still seen on the dark walls.
    static let stepBack: Double = 0.55

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geometry in
                pieces(width: geometry.size.width)
            }
            .frame(height: Self.height)
            .accessibilityHidden(true)
            if showsCaption { caption }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: IncomeBarWording.spoken(bar.caption) ?? ""))
        .accessibilityHidden(!showsCaption || bar.caption == .none)
        .accessibilityIdentifier("incomeBar")
    }

    // MARK: - the pieces

    /// A piece as drawn: its segment, its width and whether it is the first or last part drawn.
    private struct Piece: Identifiable {
        let segment: IncomeBar.Segment
        let width: CGFloat
        let first: Bool
        let last: Bool
        var id: IncomeBar.Part { segment.part }
    }

    private func pieces(width: CGFloat) -> some View {
        let layout = bar.layout(in: width, gap: Self.gap)
        let hasEmpty = layout.empty > 0
        let drawn = bar.segments.indices.filter { layout.segments[$0] > 0 }
        let pieces = drawn.enumerated().map { place, index in
            Piece(segment: bar.segments[index], width: CGFloat(layout.segments[index]), first: place == 0,
                  last: place == drawn.count - 1 && !hasEmpty)
        }
        let used = pieces.reduce(CGFloat(0)) { $0 + $1.width } + Self.gap * CGFloat(max(pieces.count - 1, 0))
        return HStack(spacing: Self.gap) {
            ForEach(pieces) { piece in
                let shape = corners(first: piece.first, last: piece.last)
                shape.fill(fill(piece.segment, size: CGSize(width: piece.width, height: Self.height)))
                    .overlay { edges.clipShape(shape) }
                    .overlay {
                        if matched == piece.segment.part { shape.strokeBorder(AresiumColor.ink.color(look), lineWidth: 2) }
                    }
                    .opacity(matched == nil || matched == piece.segment.part ? 1 : Self.stepBack)
                    .frame(width: piece.width)
                    .contentShape(shape)
                    .gesture(TapGesture().onEnded { tapPiece?(piece.segment.part) },
                             isEnabled: tapPiece != nil && piece.segment.rank != nil)
            }
            if hasEmpty {
                let shape = corners(first: pieces.isEmpty, last: true)
                shape.fill(chrome.barEmpty.color)
                    .overlay { shape.strokeBorder(chrome.barEmptyEdge.color, lineWidth: 0.5) }
                    .frame(width: CGFloat(layout.empty))
            }
        }
        .frame(width: width, alignment: .leading)
        .overlay(alignment: .leading) {
            if icons == .steel, used > 0 {
                // One light across the used part, inside the pieces only.
                Rectangle()
                    .fill(chrome.barSweep.style(in: CGSize(width: used, height: Self.height)))
                    .frame(width: used)
                    .mask(alignment: .leading) {
                        HStack(spacing: Self.gap) {
                            ForEach(pieces) { piece in
                                corners(first: piece.first, last: piece.last).frame(width: piece.width)
                            }
                        }
                    }
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .leading) {
            if let end = layout.incomeEnd {
                // Where the income ends: a thin line in ink, a little taller than the bar.
                Capsule().fill(AresiumColor.ink.color(look))
                    .frame(width: Self.mark, height: Self.height + 8)
                    .offset(x: CGFloat(end) - Self.mark / 2)
                    .allowsHitTesting(false)
            }
        }
    }

    /// A piece's shape: the bar's outer corners at its ends, smaller ones between pieces.
    private func corners(first: Bool, last: Bool) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: first ? Self.outer : Self.inner,
                               bottomLeadingRadius: first ? Self.outer : Self.inner,
                               bottomTrailingRadius: last ? Self.outer : Self.inner,
                               topTrailingRadius: last ? Self.outer : Self.inner, style: .continuous)
    }

    /// The fine light along a piece's top and the dark along its bottom.
    private var edges: some View {
        VStack(spacing: 0) {
            Rectangle().fill(chrome.barTopEdge.color).frame(height: 1)
            Spacer(minLength: 0)
            Rectangle().fill(chrome.barBottomEdge.color).frame(height: 1)
        }
        .allowsHitTesting(false)
    }

    private func fill(_ segment: IncomeBar.Segment, size: CGSize) -> AnyShapeStyle {
        if icons == .colour {
            switch segment.part {
            case .category: return AnyShapeStyle(CategoryHue.of(segment.color).color)
            case .rest: return AnyShapeStyle(chrome.barRestFlat.color)
            case .whole: break
            }
        }
        switch segment.part {
        case .rest: return chrome.barRest.style(in: size)
        case .category, .whole:
            let shades = chrome.barShades
            let rank = min(segment.rank ?? 0, max(shades.count - 1, 0))
            return shades.isEmpty ? chrome.barRest.style(in: size) : shades[rank].style(in: size)
        }
    }

    // MARK: - the words

    @ViewBuilder private var caption: some View {
        switch bar.caption {
        case let .left(left):
            captionLine(IncomeBarWording.left(left), figure: left)
        case let .over(over):
            captionLine(IncomeBarWording.over(over), figure: over)
        case .noIncome:
            Text(verbatim: IncomeBarWording.noIncome()).font(.system(.footnote)).foregroundStyle(AresiumColor.muted)
                .fixedSize(horizontal: false, vertical: true)
                .wrapsBetweenWords()
        case .none:
            EmptyView()
        }
    }

    /// The one line under the bar, its figure set apart.
    private func captionLine(_ text: String, figure: String) -> some View {
        Text(emphasised(text, figure: figure))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .wrapsBetweenWords()
    }

    /// `text` in the caption's grey with `figure` in it larger and in ink.
    private func emphasised(_ text: String, figure: String) -> AttributedString {
        var line = AttributedString(text)
        line.font = .system(.footnote)
        line.foregroundColor = AresiumColor.muted.color(look)
        if let range = line.range(of: figure) {
            line[range].font = .system(.subheadline, weight: .medium).monospacedDigit()
            line[range].foregroundColor = AresiumColor.ink.color(look)
        }
        return line
    }
}
