import Foundation

/// The home currency a store without one would take: the region's, when neither a file nor the person names another.
nonisolated enum HomeProposal {
    /// Tests: the region instead of the iPhone's.
    @TaskLocal static var region: Locale.Region?

    static var current: HomeCurrency {
        // The launch of a made-up store names its own.
        if let sample = SampleHome.currency { return sample }
        if let region { return HomeCurrency.of(region: region) }
        #if DEBUG
        // A test that names no region has a new store in euros, wherever the tests run.
        if DebugLaunch.isTesting { return .euro }
        #endif
        return HomeCurrency.of(region: Locale.current.region)
    }
}
