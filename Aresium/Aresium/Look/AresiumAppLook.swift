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
}

extension EnvironmentValues {
    /// Whether Aresium runs in its new look (`AresiumLaunchLook`): the screens rebuilt for it show in place of today's.
    var showsRedesign: Bool { appLook == .aresium }
}

/// Which look Aresium runs in, chosen once at launch and nowhere else (never in a view): today's in every build. DEBUG:
/// `-redesignLook` shows the new one, as does the look sampler (`-lookSampler`).
enum AresiumLaunchLook {
    static func identity(arguments: [String] = LaunchArguments.current) -> EmpireAppIdentity {
        showsRedesign(arguments: arguments)
            ? .aresium.styled(AppLook.aresium.extraFlag(at: ThemeState.key(arguments: arguments))) : .aresium
    }

    /// Whether this launch shows the new look: never in a release build.
    static func showsRedesign(arguments: [String] = LaunchArguments.current) -> Bool {
        #if DEBUG
        arguments.contains("-redesignLook") || arguments.contains("-lookSampler")
        #else
        false
        #endif
    }
}
