import SwiftUI
import UIKit


extension Color {
    nonisolated init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }

    nonisolated init(light: Color, dark: Color) {
        self.init(uiColor: UIColor { @Sendable traits in UIColor(traits.userInterfaceStyle == .dark ? dark : light) })
    }
}

/// An app's accent: the colour of its key control, highlights and the faint light on its wall. On the light wall
/// the accent is a deeper shade of the same colour, so text and marks in it read as well as on the dark one (at
/// least 4.5:1 on `Ink.background`).
nonisolated struct AppAccent: Sendable {
    let color: Color        // controls, selected tab, highlights
    let deep: Color         // the wall's light and the glass edge tint
    var lightsWall = true
    /// Words and marks on a fill of `color` (a main button): dark on the bright dark-mode accent, white on the deeper
    /// light-mode one.
    static let onColor = Color(light: .white, dark: Color(hex: 0x141617))

    /// Arestemis: moonlight violet (Artemis wears a crescent moon).
    static let arestemis = AppAccent(color: Color(light: Color(hex: 0x6A4FE0), dark: Color(hex: 0xA996FF)),
                                     deep: Color(hex: 0x6A4FE0))
    static let standard = AppAccent(color: Color(light: Color(hex: 0x2A62E0), dark: Color(hex: 0x6AA8FF)),
                                  deep: Color(hex: 0x2F6BEA))
}

nonisolated enum Ink {
    static let background = Color(light: Color(hex: 0xECEDF2), dark: Color(hex: 0x050507))           // --bg
    static let primary = Color(light: Color(hex: 0x0A0C12), dark: Color(hex: 0xF6F7FB))              // --ink
    static let secondary = Color(light: Color(hex: 0x525A69), dark: Color(hex: 0xB3B9C6))            // --ink-2
    static let muted = Color(light: Color(hex: 0x6E7685), dark: Color(hex: 0x6B7280))                // --ink-3
    static let line = Color(light: Color(hex: 0x0F1428, opacity: 0.10), dark: .white.opacity(0.08)) // --line-soft
    static let grid = Color(light: Color(hex: 0x0F1428, opacity: 0.07), dark: .white.opacity(0.05)) // --grid
    static let card = Color(light: .white.opacity(0.74), dark: Color(hex: 0x0F1015, opacity: 0.55)) // --card
    static let card2 = Color(light: Color(hex: 0xF7F8FB, opacity: 0.82),                              // --card-2
                             dark: Color(hex: 0x1A1C23, opacity: 0.62))
    /// A row or button while it is pressed (--hover).
    static let press = Color(light: Color(hex: 0x0F1428, opacity: 0.045), dark: .white.opacity(0.05))
    /// An input's fill and edge (the login's fields, quiet outlined buttons).
    static let field = Color(light: .white.opacity(0.62), dark: .white.opacity(0.04))
    static let edge = Color(light: Color(hex: 0x0F1428, opacity: 0.13), dark: .white.opacity(0.12))
    /// The shadow under a card or a floating mark (--shadow): black on the dark wall, a soft blue-grey on the light one.
    static let shadow = Color(light: Color(hex: 0x0F1628, opacity: 0.16), dark: .black.opacity(0.55))
    static let cardRadius: CGFloat = 16                 // --r-card
    static let rowRadius: CGFloat = 11                  // --r-row
}

/// Status words: green for running, red for a problem, grey for off; the same green as the hub's CONQUERED. Deeper
/// on the light wall, as the accents.
nonisolated enum StatusTone: Sendable {
    case active, issue, inactive, accent

    static let activeColor = Color(light: Color(hex: 0x12784A), dark: Color(hex: 0x6FCF9B))
    static let issueColor = Color(light: Color(hex: 0xD11F35), dark: Color(hex: 0xFF5D6C))

    func color(_ accent: AppAccent) -> Color {
        switch self {
        case .active: Self.activeColor
        case .issue: Self.issueColor
        case .inactive: Ink.muted
        case .accent: accent.color
        }
    }
}

/// A short status word in tracked capitals (the hub's ring-tab status).
struct StatusLabel: View {
    let text: String
    let tone: StatusTone
    var accent: AppAccent = .standard
    var size: CGFloat = 10

    var body: some View {
        Text(text.uppercased()).font(AppFont.text(size, weight: .semibold)).tracking(size * 0.2)
            .foregroundStyle(tone.color(accent)).lineLimit(1)
    }
}

struct SectionHeading: View {
    let text: String
    @Environment(\.drawnLook) private var look

    var body: some View {
        if look.look.quietHeadings {
            Text(text).lookFont(13, weight: .semibold).foregroundStyle(look.muted).accessibilityAddTraits(.isHeader)
        } else {
            Text(text.uppercased()).lookFont(11, weight: .semibold).tracking(1.3)
                .foregroundStyle(look.muted).accessibilityAddTraits(.isHeader)
        }
    }
}

/// The wall with the app's accent as a faint light from the top and the far corner (Aresium's walls, `--glow1` /
/// `--glow2`, in the accent colour; on the light wall about a third as strong, as Aresium's).
extension EnvironmentValues {
    @Entry var plainDrawing = false
}

struct ProvinceWall: View {
    let accent: AppAccent
    @Environment(\.colorScheme) private var scheme
    @Environment(\.plainDrawing) private var plain

    var body: some View {
        let light = scheme == .light
        ZStack {
            Ink.background
            glow(accent.deep.opacity(light ? 0.11 : 0.30), center: UnitPoint(x: 0.5, y: -0.12),
                 radius: CGSize(width: 0.72, height: 0.52))
            glow(accent.deep.opacity(light ? 0.05 : 0.16), center: UnitPoint(x: 0.9, y: 1.2),
                 radius: CGSize(width: 0.58, height: 0.5))
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    @ViewBuilder private func glow(_ color: Color, center: UnitPoint, radius: CGSize) -> some View {
        if plain { PlainGlow(color: color, center: center, radius: radius) }
        else { Glow(color: color, center: center, radius: radius) }
    }

    /// The same glow as a gradient on a rectangle the size of its ellipse, drawn with the rest of the screen instead of
    /// in a layer of its own (`plainDrawing`).
    private struct PlainGlow: View {
        let color: Color
        let center: UnitPoint
        let radius: CGSize

        var body: some View {
            GeometryReader { box in
                let size = CGSize(width: box.size.width * radius.width * 2, height: box.size.height * radius.height * 2)
                Rectangle()
                    .fill(EllipticalGradient(stops: [.init(color: color, location: 0), .init(color: .clear, location: 0.6)],
                                             center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5))
                    .frame(width: size.width, height: size.height)
                    .position(x: box.size.width * center.x, y: box.size.height * center.y)
            }
            .allowsHitTesting(false)
        }
    }

    /// A CSS-style radial gradient with separate horizontal and vertical radii.
    private struct Glow: View {
        let color: Color
        let center: UnitPoint
        let radius: CGSize

        var body: some View {
            Canvas { context, size in
                context.translateBy(x: size.width * center.x, y: size.height * center.y)
                context.scaleBy(x: size.width * radius.width, y: size.height * radius.height)
                context.fill(Path(CGRect(x: -10, y: -10, width: 20, height: 20)), with: .radialGradient(
                    Gradient(stops: [.init(color: color, location: 0), .init(color: .clear, location: 0.6)]),
                    center: .zero, startRadius: 0, endRadius: 1))
            }
            .allowsHitTesting(false)
        }
    }
}

struct GlassCard: ViewModifier {
    var accent: AppAccent? = nil
    var radius: CGFloat = Ink.cardRadius
    var raised = false            // a little lighter, for the one card that matters most on a screen
    var edge: Color? = nil
    var blur = true
    @Environment(\.colorScheme) private var scheme
    @Environment(\.self) private var environment
    @Environment(\.plainDrawing) private var plain

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let light = scheme == .light
        let tint = accent?.deep ?? .white
        let fill = raised ? Ink.card2 : Ink.card
        let shadow = CardShadow(light: light)
        let highlight = { (color: Color) in
            RadialGradient(colors: [color.opacity(light ? 0.6 : 0.07), .clear], center: .topLeading,
                           startRadius: 0, endRadius: 220)
        }
        content
            .background {
                if plain { shape.fill(highlight(.white)) } else { shape.fill(highlight(.white).shadow(shadow.drop)) }
            }
            .background {
                if plain {
                    shape.fill(fill)
                } else {
                    ZStack {
                        shape.fill(fill)
                            .shadow(color: Ink.shadow, radius: shadow.radius, y: shadow.y)
                        // The highlight's shadow alone: the highlight in the shadow's colour, moved and blurred as one.
                        shape.fill(highlight(Ink.shadow))
                            .offset(y: shadow.y)
                            .blur(radius: shadow.radius)
                    }
                    .clipShape(shape)
                    .drawingGroup()
                }
            }
            .overlay {
                if let edge {
                    if plain { shape.strokeBorder(edge, lineWidth: 1) } else { shape.strokeBorder(edge.shadow(shadow.drop), lineWidth: 1) }
                } else {
                    glassEdge(shape, light: light, tint: tint, shadow: shadow)
                }
            }
            .background {
                if plain {
                    shape.fill(Ink.background)
                } else if blur {
                    shape.fill(Material.ultraThinMaterial.shadow(shadow.outside(under: fill, in: environment)))
                } else {
                    shape.fill(Ink.background.shadow(shadow.outside(under: fill, in: environment)))
                }
            }
    }

    /// The bright edge that fades: white from the top left, the accent's tint lower down.
    private func glassEdge(_ shape: RoundedRectangle, light: Bool, tint: Color, shadow: CardShadow) -> some View {
        let gradient = LinearGradient(stops: light ? [
            .init(color: .white.opacity(0.95), location: 0),
            .init(color: .white.opacity(0.4), location: 0.35),
            .init(color: accent == nil ? .white.opacity(0.3) : tint.opacity(0.14), location: 0.74),
            .init(color: .white.opacity(0.3), location: 1)
        ] : [
            .init(color: .white.opacity(0.22), location: 0),
            .init(color: .white.opacity(0.04), location: 0.30),
            .init(color: accent == nil ? .white.opacity(0.03) : (accent?.color ?? .white).opacity(0.10), location: 0.68),
            .init(color: .white.opacity(0.03), location: 1)
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
        return Group {
            if plain { shape.strokeBorder(gradient, lineWidth: 1) } else { shape.strokeBorder(gradient.shadow(shadow.drop), lineWidth: 1) }
        }
    }
}

/// The glass card's shadow: softer and shorter on the light wall.
private struct CardShadow {
    let radius: CGFloat
    let y: CGFloat

    init(light: Bool) {
        radius = light ? 18 : 22
        y = light ? 10 : 14
    }

    /// The shadow as part of a shape's style (the highlight, the edge).
    var drop: ShadowStyle { .drop(color: Ink.shadow, radius: radius, y: y) }

    func outside(under fill: Color, in environment: EnvironmentValues) -> ShadowStyle {
        var color = Ink.shadow.resolve(in: environment)
        let fillOpacity = fill.resolve(in: environment).opacity
        color.opacity *= 1 + fillOpacity * (1 - color.opacity)   // 1 − (1 − s)(1 − s·fill)
        return .drop(color: Color(color), radius: radius, y: y)
    }
}

extension View {
    /// A card or a group of rows in the app's surface (`AppLook.surface`): the glass card, or the look's flat panel.
    func glassCard(accent: AppAccent? = nil, radius: CGFloat = Ink.cardRadius, raised: Bool = false,
                   edge: Color? = nil, blur: Bool = true) -> some View {
        modifier(LookCard(card: GlassCard(accent: accent, radius: radius, raised: raised, edge: edge, blur: blur)))
    }
}

/// `glassCard()` in the app's look: the glass card itself, or a flat panel (its fill, its edge or the caller's, a shape
/// style's shadow when the look has one; no material, no offscreen pass).
private struct LookCard: ViewModifier {
    let card: GlassCard
    @Environment(\.drawnLook) private var look

    func body(content: Content) -> some View {
        switch look.surface {
        case .glass:
            content.modifier(card)
        case let .panel(fill, edge, shadow):
            let shape = RoundedRectangle(cornerRadius: card.radius, style: .continuous)
            let color = fill.color(look.window)
            content
                .background {
                    if shadow { shape.fill(color.shadow(.drop(color: Ink.shadow, radius: 18, y: 10))) }
                    else { shape.fill(color) }
                }
                .overlay {
                    if let line = card.edge ?? edge?.color(look.window) { shape.strokeBorder(line, lineWidth: 1) }
                }
        case .plain:
            content
        }
    }
}

/// A square glass icon button (Aresium's header buttons).
struct GlassIconButton: View {
    let symbol: String
    let label: String
    var tint: Color = Ink.secondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(Ink.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Ink.line))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct WordmarkBand: View {
    let word: String
    let width: CGFloat
    var fill = WordmarkBand.fill(ink: Ink.primary)
    /// The letters' face (the app's text face: Space Grotesk unless its look brings its own).
    var face = LookFace.spaceGrotesk

    /// The band's ink, fading down into grey.
    static func fill(ink: Color) -> AnyShapeStyle {
        AnyShapeStyle(LinearGradient(stops: [.init(color: ink, location: 0),
                                             .init(color: Color(hex: 0x7F7F7F, opacity: 0.18), location: 1.16)],
                                     startPoint: .top, endPoint: .bottom))
    }

    /// The letters' size for a word across a width.
    static func letterSize(of word: String, width: CGFloat) -> CGFloat {
        min(220, max(48, width / CGFloat(max(word.count, 1)) * 1.08))
    }

    static func height(of word: String, width: CGFloat) -> CGFloat { letterSize(of: word, width: width) * 0.74 }

    var body: some View {
        let letters = Array(word.uppercased())
        let size = Self.letterSize(of: word, width: width)
        Rectangle().fill(fill)
            .frame(width: width, height: Self.height(of: word, width: width))
            .mask {
                Canvas { context, canvasSize in
                    let glyphs = letters.map {
                        context.resolve(Text(String($0)).font(face.font(fixedSize: size, weight: .bold))
                            .tracking(-size * 0.015))
                    }
                    let proposal = CGSize(width: canvasSize.width, height: .infinity)
                    let widths = zip(letters, glyphs).map { $0 == " " ? size * 0.5 : $1.measure(in: proposal).width }
                    let gap = (canvasSize.width - 8 - widths.reduce(0, +)) / CGFloat(max(glyphs.count - 1, 1))
                    var x: CGFloat = 4
                    for (index, glyph) in glyphs.enumerated() {
                        context.draw(glyph, at: CGPoint(x: x, y: canvasSize.height - glyph.firstBaseline(in: proposal)),
                                     anchor: .topLeading)
                        x += widths[index] + gap
                    }
                }
            }
            .opacity(0.9)
            .accessibilityHidden(true)
    }
}

struct WordmarkScrollView<Content: View, Band: View>: View {
    private let content: Content
    private let band: (CGFloat) -> Band
    @State private var visible = CGSize.zero

    init(@ViewBuilder content: () -> Content, @ViewBuilder band: @escaping (CGFloat) -> Band) {
        self.content = content()
        self.band = band
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    content.fixedSize(horizontal: false, vertical: true)   // only the gap grows, never the content
                    Spacer(minLength: WordmarkEnd.above)
                }
                .frame(minHeight: visible.height, alignment: .top)
                band(visible.width)
                    .padding(.bottom, WordmarkEnd.below)
                    .opacity(visible == .zero ? 0 : 1)      // never seen in the first frame, before the measure
                    .id(WordmarkEnd.id)
            }
        }
        .onScrollGeometryChange(for: CGSize.self) { geometry in
            CGSize(width: geometry.containerSize.width, height: geometry.containerSize.height + geometry.contentInsets.bottom)
        } action: { _, size in
            visible = size
        }
    }
}

extension WordmarkScrollView where Band == WordmarkBand {
    init(word: String, @ViewBuilder content: () -> Content) {
        self.init(content: content) { width in WordmarkBand(word: word, width: width) }
    }
}

enum WordmarkEnd {
    static let above: CGFloat = 44
    static let below: CGFloat = 10
    fileprivate static let id = "wordmark-end"
}

extension ScrollViewProxy {
    func scrollToWordmark() { scrollTo(WordmarkEnd.id, anchor: .bottom) }
}
