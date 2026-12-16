import Foundation

/// What the app shows in place of its dashboard (ContentView).
nonisolated enum MainScreen: Equatable, Sendable {
    /// The phone's store is opening, or did not open (`StoreStatusScreen`).
    case opening
    /// The tour or Look around on its made-up store (`TourScreen`, `LookAroundScreen`).
    case tour
    /// Empty store: First run (`FirstRunScreen`; in today's look "No data yet", `PhoneFirstScreen`).
    case firstScreen
    /// The dashboard: the store with data, or the bundled sample.
    case dashboard

    @MainActor static func choose(tour: TourModel.Phase?, storeShown: Bool,
                                  phoneRecords: Int?) -> MainScreen {
        if let tour, tour != .ended { return .tour }
        guard storeShown else { return .opening }
        if phoneRecords == 0 { return .firstScreen }
        return .dashboard
    }
}
