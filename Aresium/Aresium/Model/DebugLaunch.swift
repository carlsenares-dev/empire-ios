import Foundation

/// The tab bar the dashboard shows: the system's own (`TabView`'s bar), or the app's (`DashboardTabBar`) on the
/// system's glass with a pill that can be dragged.
nonisolated enum TabBarStyle: String, CaseIterable, Sendable {
    case system, own
}

/// Looks the DEBUG launch argument `-tabBarStyle system|own` sets over the stored choice (for screenshots); without it,
/// and in every other build, nil.
nonisolated enum LookVersions {
    static var tabBarOverride: TabBarStyle? { argument("-tabBarStyle").flatMap(TabBarStyle.init(rawValue:)) }

    private static func argument(_ name: String) -> String? {
        #if DEBUG
        LaunchArguments.value(name)
        #else
        nil
        #endif
    }
}

#if DEBUG
@MainActor
enum DebugLaunch {
    static var isTesting: Bool {
        NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}
#endif
