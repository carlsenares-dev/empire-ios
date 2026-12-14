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
                           line: AresiumColor.line, press: AresiumColor.fill, raised: AresiumColor.fill,
                           edge: AresiumColor.line),
        accent: AresiumColor.steel,
        switchOn: LookColor(StatusTone.activeColor),
        surface: .panel(fill: AresiumColor.fill, edge: nil, shadow: false),
        extraAppearance: .wine)
}

/// Which look Aresium runs in, chosen once at launch and nowhere else (never in a view): today's in every build. DEBUG:
/// `-redesignLook` shows the new one, as does the look sampler (`-lookSampler`).
enum AresiumLaunchLook {
    static func identity(arguments: [String] = LaunchArguments.current) -> EmpireAppIdentity {
        #if DEBUG
        if arguments.contains("-redesignLook") || arguments.contains("-lookSampler") { return .aresium.styled(.aresium) }
        #endif
        return .aresium
    }
}
