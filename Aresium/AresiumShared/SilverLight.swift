import SwiftUI

// The light on the silver panels: still, or following how the iPhone is held. The band's whole travel is one constant
// (`SilverSheen.travel`), so whatever checks the panel's colours can sample every place the band can reach. Panels read
// the light from the environment (`silverLight`); without one (the widget, a preview) the band stays still.

nonisolated extension SilverSheen {
    /// Every place the band can take, the still one in the middle: a modest shift along the diagonal, so the band
    /// with its shade and soft edge always stays on the panel.
    static let travel: ClosedRange<Double> = (still - 0.12)...(still + 0.12)

    /// A place held inside the travel; anything that is not a number is the still place.
    static func inTravel(_ place: Double) -> Double {
        guard place.isFinite else { return still }
        return min(max(place, travel.lowerBound), travel.upperBound)
    }
}

/// Where the band of every panel that follows the light is drawn now, and how many such panels are on screen. One for
/// the app: whatever moves the band (the app's tilt) writes it, the panels' fills read it, so a move redraws only them.
@Observable final class SilverLight {
    /// The band's place now, inside `SilverSheen.travel`.
    private(set) var band = SilverSheen.still
    /// Panels on screen that follow the light.
    @ObservationIgnored private(set) var panels = 0
    /// Told when a panel comes on screen or leaves it.
    @ObservationIgnored var panelsChanged: () -> Void = {}

    /// Smaller moves than this would not show; they are not drawn.
    static let smallestMove = 0.0005

    init(band: Double = SilverSheen.still) {
        self.band = SilverSheen.inTravel(band)
    }

    /// Moves the band (held inside its travel); a move too small to see is skipped, the still place always taken.
    func move(to place: Double) {
        let place = SilverSheen.inTravel(place)
        guard place != band else { return }
        if abs(place - band) >= Self.smallestMove || place == SilverSheen.still { band = place }
    }

    func panelAppeared() {
        panels += 1
        panelsChanged()
    }

    func panelDisappeared() {
        panels = max(0, panels - 1)
        panelsChanged()
    }
}

extension EnvironmentValues {
    /// The light the silver panels follow; nil: none, and the band stays still.
    @Entry var silverLight: SilverLight? = nil
}

/// The panel's shape with the sheen: its band where it is given, else where the light in the environment puts it, which
/// it then tells it is on screen. A plain gradient fill: no shadow, no material, no mask.
struct SilverPanelFill: View {
    /// A fixed place for the band; nil: the light's.
    let band: Double?
    let silver: AresiumSilver
    @Environment(\.silverLight) private var light
    /// The light this panel told it is on screen, so it tells the same one when it leaves.
    @State private var counted: SilverLight?

    var body: some View {
        let follows = band == nil ? light : nil
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(SilverSheen(band: band ?? follows?.band ?? SilverSheen.still, silver: silver))
            .onAppear {
                counted = follows
                follows?.panelAppeared()
            }
            .onDisappear {
                counted?.panelDisappeared()
                counted = nil
            }
    }
}
