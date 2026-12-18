import SwiftUI

/// The chrome's clear glass (`ChromeStyle.glass`) on a shape, drawn with plain shapes and gradients: no material, no
/// mask, no offscreen pass, so it can move over the wall (the chosen month's capsule, the chosen tab's pill). The fill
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

/// The tab bar's own glass (`ChromeStyle.tabBar`) on a shape, in plain shapes as `ClearGlass`: its see-through fill with
/// its shadow as the fill's own style, the line inside its top edge and its hairline edge. The wall's fade behind the bar
/// (`BarFade`) dims what scrolls under it, and the shell's bar inset (`safeAreaBar`) blurs it, so it needs no blur of its
/// own.
struct BarGlass<Glass: InsettableShape>: View {
    let shape: Glass
    @Environment(\.chrome) private var chrome

    var body: some View {
        let bar = chrome.tabBar
        ZStack {
            shape.fill(bar.fill.color.shadow(.drop(color: bar.shadow.color.color, radius: bar.shadow.blur / 2,
                                                   y: bar.shadow.y)))
            EdgeLine(shape: shape, shift: 1).fill(bar.topLine.color)
            shape.strokeBorder(bar.edge.color, lineWidth: 0.5)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The wall fading in behind the tab bar, from clear above it to the ground under it: a plain gradient over what
/// scrolls, as the header's ground at the top (`HeaderGround`), its top `fadeAbove` points over the top edge of the view
/// it is the background of (the bar), its last colour going on past the screen's bottom edge.
struct BarFade: View {
    @Environment(\.chrome) private var chrome

    var body: some View {
        let bar = chrome.tabBar
        let end = bar.fade.stops.last?.color.color ?? .clear
        VStack(spacing: 0) {
            Rectangle().fill(bar.fade.style(in: CGSize(width: 1, height: bar.fadeHeight))).frame(height: bar.fadeHeight)
            Rectangle().fill(end).frame(height: bar.fadeAbove + 60)
        }
        .offset(y: -bar.fadeAbove)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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

/// The system's Liquid Glass as the new look's moving parts take it (the own tab bar's pill, the chosen month's
/// capsule): the regular glass with a faint cool tint, so on the black wall it reads as clear glass rather than a warm
/// grey; it answers a touch.
enum LookGlass {
    static var pill: Glass { .regular.tint(Color(red: 0.72, green: 0.80, blue: 0.94).opacity(0.14)).interactive() }
}
