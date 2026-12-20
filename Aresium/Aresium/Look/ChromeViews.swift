import SwiftUI

/// The tab bar the dashboard shows: the system's own (`TabView`'s bar), or the app's (`DashboardTabBar`) on the
/// system's glass with a pill that can be dragged.
nonisolated enum TabBarStyle: String, CaseIterable, Sendable {
    case system, own
}

// The chrome on screen: the person's choices (Settings → Display), the style they and the window's look give
// (`ChromeStyle`, in the environment for every view), and text filled with a chrome part.

// MARK: - The choices

/// How a category's symbol is drawn: in the steel of the chrome (the default) or in the category's colour.
nonisolated enum CategoryIconStyle: String, CaseIterable, Sendable {
    case steel, colour
}

/// Settings → Display's chrome choices, each kept under its own key (display choices, outside the export). Nothing
/// stored, or anything unknown, is the default.
nonisolated enum ChromeChoice {
    static let finishKey = "aresium.chrome.finish"
    static let scopeKey = "aresium.chrome.scope"
    static let levelKey = "aresium.chrome.level"
    static let iconsKey = "aresium.categoryIcons"
    /// The dashboard's tab bar (Settings → Display → Tab bar).
    static let tabBarKey = "aresium.tabBar"

    /// What a person who has not chosen sees: the finish only on the big numbers and the name, and chrome only on the
    /// big numbers and the graphs' lines. A stored choice is kept as it is.
    static let defaultScope = ChromeScope.numberAndName
    static let defaultLevel = ChromeLevel.numberAndGraph
    /// Each category's symbol in its own colour, so the colour tells the categories apart.
    static let defaultIcons = CategoryIconStyle.colour

    static func finish(_ stored: String?) -> ChromeFinish { stored.flatMap(ChromeFinish.init(rawValue:)) ?? .silver }
    static func scope(_ stored: String?) -> ChromeScope { stored.flatMap(ChromeScope.init(rawValue:)) ?? defaultScope }
    static func level(_ stored: String?) -> ChromeLevel { stored.flatMap(ChromeLevel.init(rawValue:)) ?? defaultLevel }
    static func icons(_ stored: String?) -> CategoryIconStyle {
        stored.flatMap(CategoryIconStyle.init(rawValue:)) ?? defaultIcons
    }
    /// The stored tab bar, the app's own when nothing (or nothing known) is stored.
    static func tabBar(_ stored: String?) -> TabBarStyle {
        stored.flatMap(TabBarStyle.init(rawValue:)) ?? .own
    }
}

extension EnvironmentValues {
    /// The chrome for the window's look and the person's choices (`followsChromeChoices`); dark silver outside it.
    @Entry var chrome = ChromeStyle(theme: .dark)
    /// How category symbols are drawn (`followsChromeChoices`).
    @Entry var categoryIcons = CategoryIconStyle.steel
}

extension View {
    /// Puts the chrome for the window's look and the stored choices into the environment, kept up to date as they
    /// change. Once, at the app's root (inside `AppRoot`, which sets the window's look).
    func followsChromeChoices() -> some View { modifier(FollowsChromeChoices()) }

    /// Fills the text with a chrome part: its metal, and its light over it as a second copy of the text, each gradient
    /// laid over the text's own box, as CSS lays a gradient over a line of text.
    func chromeText(_ part: KeyPath<ChromeStyle, ChromeFill>) -> some View { modifier(ChromeText(part: part)) }

    /// Fills the text with a fill given as it is (a finish's swatch, the band's letters).
    func chromeText(fill: ChromeFill) -> some View { modifier(ChromeText(fill: fill)) }
}

private struct FollowsChromeChoices: ViewModifier {
    @AppStorage(ChromeChoice.finishKey) private var finish: String?
    @AppStorage(ChromeChoice.scopeKey) private var scope: String?
    @AppStorage(ChromeChoice.levelKey) private var level: String?
    @AppStorage(ChromeChoice.iconsKey) private var icons: String?
    @Environment(\.windowLook) private var look

    func body(content: Content) -> some View {
        content
            .environment(\.chrome, ChromeStyle(theme: ChromeTheme(look), level: ChromeChoice.level(level),
                                               finish: ChromeChoice.finish(finish), scope: ChromeChoice.scope(scope)))
            .environment(\.categoryIcons, ChromeChoice.icons(icons))
    }
}

private struct ChromeText: ViewModifier {
    private let part: KeyPath<ChromeStyle, ChromeFill>?
    private let given: ChromeFill?
    @Environment(\.chrome) private var chrome
    @State private var size = CGSize.zero

    init(part: KeyPath<ChromeStyle, ChromeFill>) {
        self.part = part
        given = nil
    }

    init(fill: ChromeFill) {
        part = nil
        given = fill
    }

    func body(content: Content) -> some View {
        let layers = (given ?? part.map { chrome[keyPath: $0] })?.layers ?? []
        content
            .foregroundStyle(layers.first.map { $0.style(in: size) } ?? AnyShapeStyle(.primary))
            .overlay {
                ForEach(Array(layers.dropFirst().enumerated()), id: \.offset) { _, layer in
                    content.foregroundStyle(layer.style(in: size))
                }
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
    }
}

// MARK: - The wall

/// The wall every page sits on: the ground, and in Wine a glow at the top that fades into it (an ellipse 1.2 times the
/// width across and 0.6 times the height down from the top's middle, its colour gone at 60 % of the way).
struct AresiumWall: View {
    @Environment(\.windowLook) private var look

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                Rectangle().fill(AresiumColor.ground)
                if look == .extra {
                    // On a rectangle half the height, the ellipse's radii are 0.72 of its width and height.
                    Rectangle()
                        .fill(EllipticalGradient(stops: [.init(color: AresiumColor.wineGlow, location: 0),
                                                         .init(color: AresiumColor.ground.color(.extra), location: 1)],
                                                 center: .top, startRadiusFraction: 0, endRadiusFraction: 0.72))
                        .frame(height: geometry.size.height / 2)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Gradients as SwiftUI draws them

extension ChromeGradient {
    /// The gradient over a box of `size` (a square before the box is measured).
    func style(in size: CGSize) -> AnyShapeStyle {
        let stops = clippedStops.map { Gradient.Stop(color: $0.color.color, location: $0.location) }
        switch axis {
        case let .angle(degrees):
            let (start, end) = ChromeAngle.points(degrees, in: size)
            return AnyShapeStyle(LinearGradient(stops: stops, startPoint: start, endPoint: end))
        case let .points(start, end):
            return AnyShapeStyle(LinearGradient(stops: stops, startPoint: start, endPoint: end))
        case let .radial(center, radius):
            let side = max(size.width, size.height, 1)
            return AnyShapeStyle(RadialGradient(stops: stops, center: center, startRadius: 0, endRadius: radius * side))
        }
    }

    /// The gradient's colour at `location`, from its stops (for a single colour where a gradient cannot go).
    func color(at location: Double) -> ChromeColor? {
        let stops = clippedStops
        guard let first = stops.first else { return nil }
        guard location > first.location else { return first.color }
        for (low, high) in zip(stops, stops.dropFirst()) where location <= high.location {
            let span = high.location - low.location
            return low.color.mixed(with: high.color, at: span > 0 ? (location - low.location) / span : 1)
        }
        return stops.last?.color
    }
}

/// A CSS gradient angle as SwiftUI's start and end points on a box: the gradient line through the box's centre in the
/// angle's direction, as long as the box's extent along it (`|w sin a| + |h cos a|`), so its ends touch the corners.
nonisolated enum ChromeAngle {
    static func points(_ degrees: Double, in size: CGSize) -> (start: UnitPoint, end: UnitPoint) {
        let width = size.width > 0 ? size.width : 1, height = size.height > 0 ? size.height : 1
        let radians = degrees * .pi / 180
        let (dx, dy) = (sin(radians), -cos(radians))                      // y grows downwards
        let length = abs(width * dx) + abs(height * dy)
        let (ux, uy) = (dx * length / 2 / width, dy * length / 2 / height)
        return (UnitPoint(x: 0.5 - ux, y: 0.5 - uy), UnitPoint(x: 0.5 + ux, y: 0.5 + uy))
    }
}
