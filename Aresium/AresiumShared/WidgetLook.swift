import SwiftUI

/// How the widgets look, as chosen in the app: red mode, or the light or dark of Settings → Appearance. With "like the
/// iPhone" they follow the home screen, like the widgets around them.
nonisolated struct WidgetLook: Equatable, Sendable {
    var red = false
    var appearance = Appearance.iPhone

    /// The look chosen now, as the widgets read it from the App Group.
    static func chosen(in store: WidgetSnapshotStore = WidgetSnapshotStore(),
                       appearance: ExtensionAppearance = .aresium) -> WidgetLook {
        WidgetLook(red: store.redMode, appearance: appearance.choice)
    }

    func theme(homeScreen: ColorScheme) -> AppTheme {
        if red { return .red }
        return (appearance.colorScheme ?? homeScreen) == .light ? .light : .dark
    }
}
