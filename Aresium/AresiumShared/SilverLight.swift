import SwiftUI
import UIKit

// The light on the silver panels: still, or following how the iPhone is held. The band's whole travel is one constant
// (`SilverSheen.travel`), so whatever checks the panel's colours can sample every place the band can reach. Panels read
// the light from the environment (`silverLight`); without one (the widget, a preview) the band stays still.

nonisolated extension SilverSheen {
    /// Every place the band can take, the still one in the middle: a modest shift along the diagonal, so the band
    /// with its shade and soft edge always stays on the panel.
    static let travel: ClosedRange<Double> = (still - 0.12)...(still + 0.12)

    /// Smaller moves of the band than this would not show; they are not drawn.
    static let smallestMove = 0.0005

    /// A place held inside the travel; anything that is not a number is the still place.
    static func inTravel(_ place: Double) -> Double {
        guard place.isFinite else { return still }
        return min(max(place, travel.lowerBound), travel.upperBound)
    }
}

/// Where the band of every panel that follows the light is drawn now, and how many such panels can be seen. One for the
/// app: whatever moves the band (the app's tilt) writes it, the panels' fills read it, so a move redraws only them.
@Observable final class SilverLight {
    /// The band's place now, inside `SilverSheen.travel`.
    private(set) var band = SilverSheen.still
    /// Panels following the light that can be seen now (`SilverPanelFill`).
    @ObservationIgnored private(set) var panels = 0
    /// Told when a panel comes into view or leaves it.
    @ObservationIgnored var panelsChanged: () -> Void = {}
    /// Panels look again now and then whether something the app presents covers them: only while the light could follow
    /// (set by whatever moves it), since a full screen cover tells the view under it nothing.
    var checksCovers = false

    init(band: Double = SilverSheen.still) {
        self.band = SilverSheen.inTravel(band)
    }

    /// Moves the band, held inside its travel.
    func move(to place: Double) {
        let place = SilverSheen.inTravel(place)
        if place != band { band = place }
    }

    func panelCameIntoView() {
        panels += 1
        panelsChanged()
    }

    func panelLeftView() {
        panels = max(0, panels - 1)
        panelsChanged()
    }
}

extension EnvironmentValues {
    /// The light the silver panels follow; nil: none, and the band stays still.
    @Entry var silverLight: SilverLight? = nil
}

/// The panel's shape with the sheen: its band where it is given, else where the light in the environment puts it,
/// which it then tells while any of it can be seen. A plain gradient fill: no shadow, no material, no mask.
struct SilverPanelFill: View {
    /// A fixed place for the band; nil: the light's.
    let band: Double?
    let silver: AresiumSilver
    @Environment(\.silverLight) private var light

    var body: some View {
        let follows = band == nil ? light : nil
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(SilverSheen(band: band ?? follows?.band ?? SilverSheen.still, silver: silver))
            .modifier(CountedWhileSeen(light: follows))
    }
}

/// Tells the light about the panel while any of it can be seen: it is shown, some of it lies inside its scroll view's
/// visible part, and nothing the app presents (a sheet, a cover, an alert) or the end of the app's window hides it. A
/// panel scrolled away in a scroll view that keeps it, or under a sheet, keeps no motion running.
private struct CountedWhileSeen: ViewModifier {
    /// The light to tell; nil: the panel follows none.
    let light: SilverLight?
    @State private var shown = false
    @State private var inScrolledPart = true
    @State private var uncovered = false
    /// The light this panel told it is in view, so it tells the same one when it leaves.
    @State private var counted: SilverLight?

    func body(content: Content) -> some View {
        content
            .background {
                if let light {
                    UncoveredProbe(rechecks: light.checksCovers) { uncovered in
                        self.uncovered = uncovered
                        recount()
                    }
                }
            }
            .onGeometryChange(for: Bool.self) { proxy in Self.inScrolledPart(proxy) } action: { inside in
                inScrolledPart = inside
                recount()
            }
            .onAppear {
                shown = true
                recount()
            }
            .onDisappear {
                shown = false
                recount()
            }
            .onChange(of: light.map(ObjectIdentifier.init)) { recount() }
    }

    /// Whether any of the view lies inside the visible part of its scroll view; outside of one, yes.
    nonisolated private static func inScrolledPart(_ proxy: GeometryProxy) -> Bool {
        guard let visible = proxy.bounds(of: .scrollView) else { return true }
        return visible.intersects(CGRect(origin: .zero, size: proxy.size))
    }

    /// Tells the light that should know (nil while it cannot be seen) and lets go of the one told before.
    private func recount() {
        let seen = shown && inScrolledPart && uncovered ? light : nil
        guard seen !== counted else { return }
        counted?.panelLeftView()
        counted = seen
        seen?.panelCameIntoView()
    }
}

/// Tells whether the view it sits behind can be seen as far as the app's presentations go: false while it is in no
/// window, while the iPhone dims it (behind a sheet or an alert) or while a controller presented over its own covers it.
/// Checked when it moves between windows and when its dimming changes; and, with `rechecks`, every half second, since a
/// full screen cover leaves the view under it in its window, undimmed and untold.
private struct UncoveredProbe: UIViewRepresentable {
    let rechecks: Bool
    let changed: (Bool) -> Void

    func makeUIView(context: Context) -> ProbeView { ProbeView() }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.changed = changed
        view.rechecks = rechecks
    }

    static func dismantleUIView(_ view: ProbeView, coordinator: ()) {
        view.changed = { _ in }
        view.rechecks = false
    }

    final class ProbeView: UIView {
        var changed: (Bool) -> Void = { _ in }
        var rechecks = false {
            didSet { if rechecks != oldValue { schedule() } }
        }
        private var told: Bool?
        private var timer: Timer?
        private static let recheckEvery: TimeInterval = 0.5

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            schedule()
            check()
        }

        override func tintColorDidChange() {
            super.tintColorDidChange()
            check()
        }

        /// The half-second checks, while asked for and in a window.
        private func schedule() {
            timer?.invalidate()
            timer = nil
            guard rechecks, window != nil else { return }
            let timer = Timer(timeInterval: Self.recheckEvery, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tell() }
            }
            timer.tolerance = 0.1
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            check()
        }

        /// Checked after the change that called it has settled, never in the middle of a SwiftUI update.
        private func check() {
            Task { @MainActor [weak self] in self?.tell() }
        }

        private func tell() {
            let uncovered = window != nil && tintAdjustmentMode != .dimmed && !presentedOver
            guard uncovered != told else { return }
            told = uncovered
            changed(uncovered)
        }

        /// A controller presented over the one this view is in, and not on its way out.
        private var presentedOver: Bool {
            var responder = next
            while let current = responder {
                if let controller = current as? UIViewController {
                    guard let presented = controller.presentedViewController else { return false }
                    return !presented.isBeingDismissed
                }
                responder = current.next
            }
            return false
        }
    }
}
