import SwiftUI

/// The chrome's clear glass (`ChromeStyle.glass`) on a shape, drawn with plain shapes and gradients: no material, no
/// mask, no offscreen pass, so it can move over the wall (the chosen month's capsule). The fill
/// carries the glow inside the edge and, in light mode, the shadows on the wall as its own shape style; the lines inside
/// the top and bottom edges are the shape less itself moved by 1 pt; the rim is a 1 pt stroke inside the edge.
struct ClearGlass<Glass: InsettableShape>: View {
    let shape: Glass
    @Environment(\.chrome) private var chrome
    @State private var size = CGSize.zero

    var body: some View {
        let glass = chrome.glass
        ZStack {
            shape.fill(fill(glass))
            if glass.topLine.opacity > 0 { EdgeLine(shape: shape, shift: 1).fill(glass.topLine.color) }
            if glass.bottomLine.opacity > 0 { EdgeLine(shape: shape, shift: -1).fill(glass.bottomLine.color) }
            shape.strokeBorder(glass.rim.style(in: size), lineWidth: 1)
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The fill with its glow inside the edge and its shadows outside it, each a shape style's shadow.
    private func fill(_ glass: ChromeGlass) -> AnyShapeStyle {
        var style = glass.fill.style(in: size)
        if glass.glow.opacity > 0 {
            style = AnyShapeStyle(style.shadow(.inner(color: glass.glow.color, radius: glass.glowBlur / 2)))
        }
        for shadow in glass.shadows {
            style = AnyShapeStyle(style.shadow(.drop(color: shadow.color.color, radius: shadow.blur / 2, y: shadow.y)))
        }
        return style
    }
}

/// What of a shape its copy moved down by `shift` (up, when negative) leaves uncovered: a line as fine as `shift` inside
/// the top edge (or the bottom edge), thinning towards the round ends, as CSS draws an inset shadow without blur.
nonisolated struct EdgeLine<Base: Shape>: Shape {
    let shape: Base
    let shift: CGFloat

    func path(in rect: CGRect) -> Path {
        shape.path(in: rect).subtracting(shape.path(in: rect.offsetBy(dx: 0, dy: shift)))
    }
}
