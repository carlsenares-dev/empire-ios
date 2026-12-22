import SwiftUI
import UIKit

/// Fades the app's window from how it looks to how it will look when a look choice is made (light or dark, an accent, a
/// chrome choice): a still of the window as it is on screen, sheets and bars included, lies over it while the choice is
/// written, then fades out over the window as it is now. `AppRoot` holds one for its window and offers it to the screens
/// as `changeLook`.
///
/// The still takes no touches, is not there for VoiceOver, and goes at once when the scene stops being active. It lies in
/// the app's own window, so under the switcher cover (`PrivacyCoverWindow`) and an app's lock. It is only ever shown,
/// never kept or written anywhere. With Reduce Motion the fade stays as it is: nothing in it moves.
final class LookFade {
    /// How long the still takes to fade out.
    static let duration: TimeInterval = 0.3
    /// How long it covers the window first: a few frames, in which SwiftUI and the system's bars take the new look.
    static let hold: Duration = .milliseconds(50)

    weak var window: UIWindow? {
        didSet { if window !== oldValue { end() } }
    }
    /// The one still over the window, while a fade is under way.
    private(set) var still: UIView?
    private let takeStill: (UIWindow) -> UIView?
    private var fading: Task<Void, Never>?
    private var deactivation: (any NSObjectProtocol)?

    /// - Parameter takeStill: a still of the window as it is on screen; nil when none can be taken.
    init(takeStill: @escaping (UIWindow) -> UIView? = { $0.snapshotView(afterScreenUpdates: false) }) {
        self.takeStill = takeStill
    }

    /// Writes the choice, always and at once; over a window on screen the change is faded. During a fade the new still
    /// shows the window with the old one as far as it has faded, and takes its place.
    func change(_ write: () -> Void) {
        guard let window, let scene = window.windowScene, scene.activationState == .foregroundActive,
              let new = takeStill(window) else {
            end()
            write()
            return
        }
        end()
        new.frame = window.bounds
        new.isUserInteractionEnabled = false
        new.accessibilityElementsHidden = true
        window.addSubview(new)
        still = new
        deactivation = NotificationCenter.default.addObserver(forName: UIScene.willDeactivateNotification, object: scene,
                                                              queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.end() }
        }
        write()
        // Both hold on to `self`, so a still is taken away even if the root goes during its fade.
        fading = Task {
            try? await Task.sleep(for: Self.hold)
            guard !Task.isCancelled else { return }
            UIView.animate(withDuration: Self.duration, delay: 0, options: .curveEaseOut) {
                new.alpha = 0
            } completion: { _ in
                if self.still === new { self.end() }
            }
        }
    }

    /// Takes the still away at once.
    func end() {
        fading?.cancel()
        fading = nil
        deactivation.map(NotificationCenter.default.removeObserver)
        deactivation = nil
        still?.removeFromSuperview()
        still = nil
    }
}

/// Writes a look choice with one fade of the whole window (`LookFade`, through `AppRoot`). Outside a root (previews, a
/// view hosted on its own) it only writes it.
struct ChangeLookAction {
    let run: (_ write: () -> Void) -> Void

    /// - Parameter fading: false for the choice that is already chosen: it is written, and nothing on screen changes.
    func callAsFunction(fading: Bool, _ write: () -> Void) {
        if fading { run(write) } else { write() }
    }
}

extension EnvironmentValues {
    @Entry var changeLook = ChangeLookAction { write in write() }
}
