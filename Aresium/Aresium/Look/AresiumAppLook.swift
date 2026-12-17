import SwiftUI

extension ExtraAppearance {
    /// Wine: Aresium's red mode as a fourth appearance, on red mode's own flag (`aresium.red`), so whoever has red on
    /// opens in Wine without any moving over. A dark look for the system's parts.
    nonisolated static let wine = ExtraAppearance(key: ThemeState.preferenceKey, scheme: .dark) {
        String(localized: "Wine")
    }
}

extension AppLook {
    /// Aresium's redesign on the shared screens (Settings, Appearance, Language, Support, cards, form pieces, the undo
    /// bar, row swipes, tour cards, the switcher cover): SF Pro, its ink on its ground, steel for links and what is
    /// chosen, flat panels without an edge or a shadow, and Wine after like the iPhone, light and dark. Switches keep a
    /// colour: the Empire's green, as Apple's own.
    nonisolated static let aresium = AppLook(
        text: .sfPro,
        numbers: .system(tabularDigits: true),
        colors: LookColors(ground: AresiumColor.ground, coverGround: AresiumColor.ground, ink: AresiumColor.ink,
                           secondary: AresiumColor.ink2, muted: AresiumColor.ink2, mark: AresiumColor.ink3,
                           line: AresiumColor.line, press: AresiumColor.press, raised: AresiumColor.fill,
                           edge: AresiumColor.line),
        accent: AresiumColor.steel,
        switchOn: LookColor(StatusTone.activeColor),
        surface: .panel(fill: AresiumColor.fill, edge: nil, shadow: false),
        extraAppearance: .wine)

    /// The same look with its extra appearance's flag kept under `key` (a sample's own, `ThemeState.key(arguments:)`).
    func extraFlag(at key: String) -> AppLook {
        var look = self
        look.extraAppearance = extraAppearance.map { ExtraAppearance(key: key, scheme: $0.scheme, name: $0.name) }
        return look
    }

    /// The look as Settings offers it: Wine is the band's to turn on, so Appearance lists it only while the window shows
    /// it (checked, so it can be left there too); otherwise like the iPhone, light and dark. Its flag stays as it is.
    func offeringExtra(whileShown shown: Bool) -> AppLook {
        guard !shown else { return self }
        var look = self
        look.extraAppearance = nil
        return look
    }
}

extension View {
    /// Settings with Wine on Appearance only while the window shows it (`AppLook.offeringExtra(whileShown:)`).
    func offersWineOnlyWhileShown() -> some View { modifier(OffersWineOnlyWhileShown()) }
}

private struct OffersWineOnlyWhileShown: ViewModifier {
    @Environment(\.appLook) private var look
    @Environment(\.showsExtraAppearance) private var shown

    func body(content: Content) -> some View {
        content.environment(\.appLook, look.offeringExtra(whileShown: shown))
    }
}

extension EnvironmentValues {
    /// Whether Aresium runs in its new look (`AresiumLaunchLook`, set at the app's root): the screens rebuilt for it show
    /// in place of today's. Outside the root (a view hosted on its own) today's, unless the host sets it.
    @Entry var showsRedesign = false
}

/// Which look Aresium runs in, chosen once at launch and nowhere else (never in a view): the new one, in every build and
/// without any launch argument. DEBUG `-redesignLook` and the look sampler (`-lookSampler`) still launch it as before.
/// Today's screens stay in the code until they are removed, but nothing in the app shows them any more.
enum AresiumLaunchLook {
    /// Aresium in its look, with Wine's flag under this launch's key (a sample's own in a DEBUG sample).
    static func identity(arguments: [String] = LaunchArguments.current) -> EmpireAppIdentity {
        .aresium.styled(AppLook.aresium.extraFlag(at: ThemeState.key(arguments: arguments)))
    }

    /// Whether this launch shows the new look: always.
    static func showsRedesign(arguments: [String] = LaunchArguments.current) -> Bool { true }
}
