import Foundation

/// The home currency a store without one would take: the region's, when neither a file nor the person names another.
nonisolated enum HomeProposal {
    /// Tests: the region instead of the iPhone's.
    @TaskLocal static var region: Locale.Region?

    /// The iPhone's region, whatever the app's language.
    static var currentRegion: Locale.Region? {
        if let region { return region }
        #if DEBUG
        // A test that names no region has none, wherever the tests run: a new store in euros, and files read without hints.
        if DebugLaunch.isTesting { return nil }
        #endif
        return Locale.current.region
    }

    static var current: HomeCurrency {
        // The launch of a made-up store names its own.
        SampleHome.currency ?? HomeCurrency.of(region: currentRegion)
    }
}
