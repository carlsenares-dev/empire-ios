import Testing
@testable import Aresium

/// Each test gets a home currency of its own. Tests run side by side in one process, and a change in Settings, an
/// import or a restore calls `HomeCurrency.show`, which would otherwise change it for all of them.
nonisolated struct OwnHomeCurrency: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(for test: Test, testCase: Test.Case?,
                      performing function: @concurrent @Sendable () async throws -> Void) async throws {
        try await HomeCurrency.$screen.withValue(HomeCurrency.Screen()) { try await function() }
    }
}

extension Trait where Self == OwnHomeCurrency {
    /// `@Suite(.ownHomeCurrency)`: see `OwnHomeCurrency`.
    nonisolated static var ownHomeCurrency: Self { Self() }
}
