import CoreText
import SwiftUI
import UIKit

// An app's look as the shared screens draw it (Settings, Appearance, Language, Support, cards, form pieces, the undo
// bar, row swipes, tour cards, the switcher cover). Each app's identity carries one (`EmpireAppIdentity.look`);
// `AppRoot` puts it and the window's look into the environment, and the shared pieces read both from there. The
// Empire's own look (`AppLook.empire`: Space Grotesk, JetBrains Mono, `Ink`, the app's accent, `GlassCard`) is every
// identity's default, so an app that brings no look of its own draws exactly as before.

// MARK: - The window's look

/// The look a window shows: light, dark, or the app's extra appearance (Aresium's Wine). Colour tokens (`LookColor`)
/// resolve from it.
nonisolated enum WindowLook: Hashable, Sendable, CaseIterable {
    case light, dark, extra

    init(_ scheme: ColorScheme) {
        self = scheme == .dark ? .dark : .light
    }
}

extension EnvironmentValues {
    /// The app's look (`AppRoot`, from its identity); the Empire's outside a root.
    nonisolated var appLook: AppLook {
        get { self[AppLookKey.self] }
        set { self[AppLookKey.self] = newValue }
    }

    /// Whether the window shows the app's extra appearance (Aresium's Wine), as `AppRoot` sets it for the window and its
    /// sheets; off outside a root (a widget, a preview).
    nonisolated var showsExtraAppearance: Bool {
        get { self[ExtraAppearanceShownKey.self] }
        set { self[ExtraAppearanceShownKey.self] = newValue }
    }

    /// The look the window shows, which the tokens resolve from: the app's extra appearance where the window shows it,
    /// else light or dark as SwiftUI's colour scheme says, so a part held in light or dark draws in it.
    nonisolated var windowLook: WindowLook { showsExtraAppearance ? .extra : WindowLook(colorScheme) }

    /// The app's look with its colours for the window's look: what a shared piece draws with.
    nonisolated var drawnLook: DrawnLook { DrawnLook(look: appLook, window: windowLook) }
}

// Written out rather than with `@Entry`, which would make them main-actor properties: colour tokens read the window's
// look while SwiftUI resolves them, outside the main actor.
private nonisolated struct AppLookKey: EnvironmentKey {
    static let defaultValue = AppLook.empire
}

private nonisolated struct ExtraAppearanceShownKey: EnvironmentKey {
    static let defaultValue = false
}

// MARK: - Colours

/// One colour in each look a window shows. As a `ShapeStyle` it resolves from the window's look in the environment, so a
/// view names the token, never the look; `color(_:)` gives it as a plain colour where one is needed (a gradient, a tint).
nonisolated struct LookColor: ShapeStyle, Hashable, Sendable {
    /// Light and dark as one colour that resolves by the window's light or dark.
    let pair: Color
    /// In the app's extra appearance (Aresium's Wine).
    let extra: Color

    init(light: Color, dark: Color, extra: Color) {
        pair = Color(light: light, dark: dark)
        self.extra = extra
    }

    /// From sRGB hex values (`0x5B636E`); only a token file names them.
    init(light: UInt32, dark: UInt32, extra: UInt32) {
        self.init(light: Color(hex: light), dark: Color(hex: dark), extra: Color(hex: extra))
    }

    /// A light/dark pair as it is (the Empire's `Ink`, an `AppAccent`); an extra appearance, a dark one, shows its dark side.
    init(_ pair: Color) {
        self.pair = pair
        extra = pair
    }

    func color(_ look: WindowLook) -> Color { look == .extra ? extra : pair }

    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        color(environment.windowLook).resolve(in: environment)
    }

}

/// The colours the shared screens draw with (`AppLook.colors`), each named for what it does there.
nonisolated struct LookColors: Hashable, Sendable {
    /// The wall behind a screen and a sheet.
    var ground: LookColor
    /// The switcher cover's wall (`PrivacyCover`); nil: the app's `LaunchBackground`, as its launch screen.
    var coverGround: LookColor?
    /// Words and marks that matter.
    var ink: LookColor
    /// Secondary words: a row's value, the line under a heading.
    var secondary: LookColor
    /// Quiet words: a row's subtitle, a section's heading, a note under a form.
    var muted: LookColor
    /// Marks only: a row's chevron or arrow.
    var mark: LookColor
    /// The line between rows.
    var line: LookColor
    /// A row while it is pressed.
    var press: LookColor
    /// A quiet tile a step apart from the wall (a row's quiet swipe action).
    var raised: LookColor
    /// The edge of an outlined button, a field or a quiet tile.
    var edge: LookColor

    /// The Empire's `Ink`.
    static let empire = LookColors(ground: LookColor(Ink.background), coverGround: nil, ink: LookColor(Ink.primary),
                                   secondary: LookColor(Ink.secondary), muted: LookColor(Ink.muted),
                                   mark: LookColor(Ink.muted), line: LookColor(Ink.line), press: LookColor(Ink.press),
                                   raised: LookColor(Ink.card2), edge: LookColor(Ink.edge))
}

// MARK: - Type

/// A typeface the shared screens set words or figures in (`AppLook.text`, `AppLook.numbers`).
nonisolated enum LookFace: Hashable, Sendable {
    /// A face bundled in `Shared/Fonts`, by its PostScript name (`AppFont`).
    case named(String)
    /// SF Pro, the system's own; `tabularDigits`: every figure as wide as the others, for amounts that line up.
    case system(tabularDigits: Bool)

    static let spaceGrotesk = LookFace.named(AppFont.textName)
    static let jetBrainsMono = LookFace.named(AppFont.numberName)
    static let sfPro = LookFace.system(tabularDigits: false)

    /// The face at `size` (its size at the default text size), growing with Dynamic Type relative to `style`. A
    /// bundled face scales by itself (`relativeTo:`, as `AppFont`); SF Pro is drawn at `scaled`, the size the caller's
    /// `@ScaledMetric` gives (`FaceFont`). `maximum`: it grows no further (Aresium's large figure).
    func font(size: CGFloat, scaled: CGFloat, weight: Font.Weight, relativeTo style: Font.TextStyle = .body,
              maximum: CGFloat? = nil) -> Font {
        switch self {
        case let .named(name):
            if let maximum { return .custom(name, fixedSize: min(scaled, maximum)).weight(weight) }
            return .custom(name, size: size, relativeTo: style).weight(weight)
        case let .system(tabular):
            let font = Font.system(size: min(scaled, maximum ?? .greatestFiniteMagnitude), weight: weight)
            return tabular ? font.monospacedDigit() : font
        }
    }

    /// At one size whatever the text size (the wordmark band, measured to its width).
    func font(fixedSize size: CGFloat, weight: Font.Weight) -> Font {
        switch self {
        case let .named(name): .custom(name, fixedSize: size).weight(weight)
        case let .system(tabular):
            tabular ? .system(size: size, weight: weight).monospacedDigit() : .system(size: size, weight: weight)
        }
    }

    /// The same face for UIKit at its size for the default text size, to measure words before they are laid out
    /// (`LongestWord`); `tabularDigits`: figures of equal width, as an amount column sets them.
    func uiFont(size: CGFloat, weight: UIFont.Weight, tabularDigits: Bool = false) -> UIFont {
        var descriptor: UIFontDescriptor
        switch self {
        case let .named(name):
            descriptor = UIFontDescriptor(name: name, size: size)
                .addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight]])
        case let .system(tabular):
            descriptor = UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor
            if tabular { descriptor = descriptor.addingAttributes(Self.tabularFigures) }
        }
        if tabularDigits { descriptor = descriptor.addingAttributes(Self.tabularFigures) }
        return UIFont(descriptor: descriptor, size: size)
    }

    private static var tabularFigures: [UIFontDescriptor.AttributeName: Any] {
        [.featureSettings: [[UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                             UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector]]]
    }
}

/// A face at a size that grows with the text size (`@ScaledMetric` relative to `style`, the one way the apps scale
/// SF Pro), up to `maximum` if given.
struct FaceFont: ViewModifier {
    let face: LookFace
    let size: CGFloat
    let weight: Font.Weight
    let style: Font.TextStyle
    let maximum: CGFloat?
    @ScaledMetric private var scaled: CGFloat

    init(face: LookFace, size: CGFloat, weight: Font.Weight, relativeTo style: Font.TextStyle = .body,
         maximum: CGFloat? = nil) {
        self.face = face
        self.size = size
        self.weight = weight
        self.style = style
        self.maximum = maximum
        _scaled = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    func body(content: Content) -> some View {
        let font = face.font(size: size, scaled: scaled, weight: weight, relativeTo: style, maximum: maximum)
        content.font(font)
            .environment(\.scaledFace, ScaledFace(face: face, size: size, weight: weight, style: style,
                                                   maximum: maximum, font: font))
    }
}

/// What a `FaceFont` was set with, and the font it made at the text size where it stands. A scaled metric's font has a
/// fixed size once made, so a smaller text size set inside does not change it: `WholeWords` sets the face again there.
struct ScaledFace {
    let face: LookFace
    let size: CGFloat
    let weight: Font.Weight
    let style: Font.TextStyle
    let maximum: CGFloat?
    /// The font it made, to tell whether it is still the one in effect.
    let font: Font

    var modifier: FaceFont { FaceFont(face: face, size: size, weight: weight, relativeTo: style, maximum: maximum) }
}

extension EnvironmentValues {
    /// The nearest `FaceFont` around (`ScaledFace`).
    @Entry var scaledFace: ScaledFace? = nil
}

/// Words or figures in the app's faces (`AppLook.text`, `AppLook.numbers`).
private struct LookFont: ViewModifier {
    let figures: Bool
    let size: CGFloat
    let weight: Font.Weight
    @Environment(\.appLook) private var look

    func body(content: Content) -> some View {
        content.modifier(FaceFont(face: figures ? look.numbers : look.text, size: size, weight: weight))
    }
}

extension View {
    /// Words in the app's face (`AppLook.text`: Space Grotesk unless the app's look brings its own), growing with the
    /// text size as body text does (`AppFont.text`'s sizes and weights).
    func lookFont(_ size: CGFloat, weight: Font.Weight = .medium) -> some View {
        modifier(LookFont(figures: false, size: size, weight: weight))
    }

    /// Figures in the app's number face (`AppLook.numbers`: JetBrains Mono unless the app's look brings its own).
    func lookNumberFont(_ size: CGFloat, weight: Font.Weight = .semibold) -> some View {
        modifier(LookFont(figures: true, size: size, weight: weight))
    }
}

// MARK: - Surfaces

/// Cards and grouped rows (`glassCard()`): the Empire's glass card, or a flat panel.
nonisolated enum LookSurface: Hashable, Sendable {
    /// `GlassCard`: its fill, highlight, glass edge, shadow and blur.
    case glass
    /// A flat panel: one fill, an edge or none, a shadow or none.
    case panel(fill: LookColor, edge: LookColor?, shadow: Bool)
    /// No card: the rows stand on the wall, parted by their hairlines.
    case plain
}

// MARK: - The extra appearance

/// An appearance an app offers after like the iPhone, light and dark (Aresium's Wine), on its own on/off flag, so the
/// shared `Appearance` stays three choices for every other app. Turning it off returns to the choice kept under it.
nonisolated struct ExtraAppearance: Hashable, Sendable {
    /// The defaults key of its flag.
    let key: String
    /// The look the window holds for the system's parts (bars, sheets, the keyboard).
    let scheme: ColorScheme
    /// Its name on Settings → Appearance, looked up when shown (never kept: the language can change).
    let name: @Sendable () -> String

    init(key: String, scheme: ColorScheme, name: @escaping @Sendable () -> String) {
        self.key = key
        self.scheme = scheme
        self.name = name
    }

    static func == (left: ExtraAppearance, right: ExtraAppearance) -> Bool {
        left.key == right.key && left.scheme == right.scheme
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(key)
        hasher.combine(scheme)
    }
}

// MARK: - The look

/// The look fields of an app's identity (`EmpireAppIdentity.look`). Every default is the Empire's look as the shared
/// screens drew it before looks existed.
nonisolated struct AppLook: Hashable, Sendable {
    /// Words: Space Grotesk.
    var text = LookFace.spaceGrotesk
    /// Figures: JetBrains Mono.
    var numbers = LookFace.jetBrainsMono
    /// Ground and inks: the Empire's `Ink`.
    var colors = LookColors.empire
    /// Links, checkmarks, focus and the main button; nil: the accent the app hands the piece (`SettingsApp.accent`,
    /// `undoBar(accent:)`, …), else ink.
    var accent: LookColor? = nil
    /// A switch that is on; nil: the app's accent, else the Empire's green (`EmpireSwitchStyle`).
    var switchOn: LookColor? = nil
    /// Cards and grouped rows: the glass card.
    var surface = LookSurface.glass
    /// An appearance after the three standard ones; nil: none.
    var extraAppearance: ExtraAppearance? = nil
    /// Bar buttons of the shared screens (Settings' Done) as plain words in ink, without the system's glass bubble;
    /// false: the system's button.
    var plainBarButtons = false
    /// Section headings (`SectionHeading`) in sentence case, untracked; false: tracked capitals.
    var quietHeadings = false
    /// A symbol in the accent at the start of each Settings row (`SettingsRow.symbol`, `settingsSymbol(_:)`); false:
    /// none.
    var rowSymbols = false

    /// The Empire's look.
    static let empire = AppLook()
}

/// The app's look with its colours for the window's look (`EnvironmentValues.drawnLook`): what the shared pieces draw
/// with, as plain colours.
nonisolated struct DrawnLook {
    let look: AppLook
    let window: WindowLook

    var text: LookFace { look.text }
    var numbers: LookFace { look.numbers }
    var surface: LookSurface { look.surface }
    var extraAppearance: ExtraAppearance? { look.extraAppearance }
    /// How far from a group's edge its heading and its notes start: near the card's edge, or without a card where the
    /// rows' words start.
    var headingInset: CGFloat { look.surface == .plain ? 16 : 4 }
    var ground: Color { look.colors.ground.color(window) }
    var ink: Color { look.colors.ink.color(window) }
    var secondary: Color { look.colors.secondary.color(window) }
    var muted: Color { look.colors.muted.color(window) }
    var mark: Color { look.colors.mark.color(window) }
    var line: Color { look.colors.line.color(window) }
    var press: Color { look.colors.press.color(window) }
    var raised: Color { look.colors.raised.color(window) }
    var edge: Color { look.colors.edge.color(window) }

    /// What leads on and what is chosen: the look's accent, else the app's (`SettingsApp.accent`, …); nil: ink.
    func accent(_ app: AppAccent?) -> Color? { ownAccent ?? app?.color }

    /// The look's own accent; nil where the app's accent (or ink) stays.
    var ownAccent: Color? { look.accent?.color(window) }

    /// The accent that lights the wall (`ProvinceWall`): the app's, while the look keeps the app's accent.
    func wallLight(_ app: AppAccent?) -> AppAccent? {
        guard look.accent == nil, let app, app.lightsWall else { return nil }
        return app
    }

    /// A switch that is on: the look's colour, else as `EmpireSwitchStyle.onColor`.
    func switchOn(_ app: AppAccent?) -> Color { look.switchOn?.color(window) ?? EmpireSwitchStyle.onColor(app) }
}

// MARK: - Choosing the appearance

/// One choice on Settings → Appearance.
nonisolated enum AppearanceOption: Hashable, Sendable {
    case standard(Appearance)
    /// The app's extra appearance (Aresium's Wine).
    case extra
}

/// Settings → Appearance for an app: the saved choice, the extra appearance's flag when the app offers one, what the
/// page lists and what the window shows (pure, so tests pin it).
nonisolated struct AppearanceSetting: Equatable, Sendable {
    /// The choice of like the iPhone, light or dark (`Appearance.key`); kept while the extra appearance is on.
    var saved: Appearance
    /// The extra appearance's flag; counts only when the app offers it.
    var extraOn: Bool
    /// The extra appearance the app's look offers; nil: none.
    let offered: ExtraAppearance?

    init(saved: Appearance, extraOn: Bool, offered: ExtraAppearance?) {
        self.saved = saved
        self.extraOn = extraOn
        self.offered = offered
    }

    /// The page's rows: like the iPhone, light and dark, then the app's extra appearance.
    var options: [AppearanceOption] {
        Appearance.allCases.map(AppearanceOption.standard) + (offered == nil ? [] : [.extra])
    }

    /// The row with the checkmark.
    var chosen: AppearanceOption { showsExtra ? .extra : .standard(saved) }

    /// Whether the window shows the extra appearance: its flag is on and the app offers it.
    var showsExtra: Bool { offered != nil && extraOn }

    /// A standard choice is saved and turns the extra appearance off; the extra one turns on over the kept choice. An
    /// app without an extra appearance never touches its flag.
    mutating func choose(_ option: AppearanceOption) {
        switch option {
        case let .standard(appearance):
            saved = appearance
            if offered != nil { extraOn = false }
        case .extra:
            if offered != nil { extraOn = true }
        }
    }

    /// An option's name, as the page and the Settings row show it.
    func name(of option: AppearanceOption) -> String {
        switch option {
        case let .standard(appearance): appearance.name
        case .extra: offered?.name() ?? ""
        }
    }

    /// What the window (with its sheets and the switcher cover) shows.
    var shown: ShownAppearance {
        if showsExtra, let offered { ShownAppearance(scheme: offered.scheme, extra: true) }
        else { ShownAppearance(scheme: saved.colorScheme, extra: false) }
    }
}

/// What `AppRoot` shows the window, its sheets and the switcher cover in: a held light or dark (nil follows the
/// iPhone) and whether it is the app's extra appearance.
nonisolated struct ShownAppearance: Equatable, Sendable {
    let scheme: ColorScheme?
    let extra: Bool

    /// With a look a screen holds the window in (`holdsColorScheme`, Aresium's red mode): that scheme over light or
    /// dark. The extra appearance stays as it is, its tokens with its own scheme: a held scheme never puts the
    /// system's parts in light over Wine's colours.
    func holding(_ held: ColorScheme?) -> ShownAppearance {
        extra ? self : ShownAppearance(scheme: held ?? scheme, extra: false)
    }

    /// UIKit's look for the window; `.unspecified` follows the iPhone.
    var interfaceStyle: UIUserInterfaceStyle {
        switch scheme {
        case .light: .light
        case .dark: .dark
        default: .unspecified
        }
    }

    /// The window's look while the window shows `scheme` (the iPhone's own when this follows it).
    func windowLook(showing scheme: ColorScheme) -> WindowLook { extra ? .extra : WindowLook(self.scheme ?? scheme) }
}

/// Reads and writes an extra appearance's flag, for a view that learns the key only from the environment; with no
/// extra appearance, a flag that stays off and is never written.
struct ExtraAppearanceFlag<Content: View>: View {
    let extra: ExtraAppearance?
    @ViewBuilder let content: (Binding<Bool>) -> Content

    var body: some View {
        if let extra {
            StoredFlag(key: extra.key, content: content)
        } else {
            content(.constant(false))
        }
    }

    private struct StoredFlag: View {
        @AppStorage private var on: Bool
        let content: (Binding<Bool>) -> Content

        init(key: String, content: @escaping (Binding<Bool>) -> Content) {
            _on = AppStorage(wrappedValue: false, key)
            self.content = content
        }

        var body: some View { content($on) }
    }
}
