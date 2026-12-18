import os
import Synchronization
import SwiftUI
import UIKit

struct PrivacyCover {
    let word: String
    var fill: AnyShapeStyle? = nil
    /// The app's own wordmark in place of the band, for the cover's width, centred on its wall; it has the app's look and
    /// the window's (`appLook`, `showsExtraAppearance`, the colour scheme) and nothing else from the app. nil: the band.
    var wordmark: (@MainActor (CGFloat) -> AnyView)? = nil

    static var app: PrivacyCover {
        PrivacyCover(word: Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "")
    }
}

/// The cover's picture: the app's name on its wall, in the app's look and the look the window shows (passed in: the
/// cover's window inherits nothing from the app's).
struct PrivacyCoverView: View {
    let cover: PrivacyCover
    var look = AppLook.empire
    var extra = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let window: WindowLook = extra ? .extra : WindowLook(scheme)
        GeometryReader { proxy in
            ZStack {
                if let ground = look.colors.coverGround { ground.color(window) } else { Color("LaunchBackground") }
                if let wordmark = cover.wordmark {
                    wordmark(proxy.size.width)
                } else {
                    WordmarkBand(word: cover.word, width: proxy.size.width,
                                 fill: cover.fill ?? WordmarkBand.fill(ink: look.colors.ink.color(window)), face: look.text)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .environment(\.showsExtraAppearance, extra)
        .environment(\.appLook, look)
    }

    /// The hosting view's colour behind it, the same wall.
    static func ground(_ look: AppLook, extra: Bool) -> UIColor? {
        guard let ground = look.colors.coverGround else { return UIColor(named: "LaunchBackground") }
        return UIColor(ground.color(extra ? .extra : .light))
    }
}

nonisolated enum SystemPrompt {
    private struct State {
        var open = 0
        var ended: ContinuousClock.Instant?
    }

    /// How long a prompt still counts as up after its answer came (about 3.5 times the 0.42 s measured).
    static let afterAnswer: Duration = .milliseconds(1500)
    private static let state = Mutex(State())
    private static let log = Logger(subsystem: "de.ares-empire.shared", category: "cover")

    static var isUp: Bool { isUp(at: .now) }

    static func isUp(at now: ContinuousClock.Instant) -> Bool {
        state.withLock { state in
            state.open > 0 || state.ended.map { now - $0 < afterAnswer } == true
        }
    }

    static func begin() {
        state.withLock { $0.open += 1 }
        log.debug("prompt begins")
    }

    static func end(at now: ContinuousClock.Instant = .now) {
        state.withLock { state in
            state.open = max(0, state.open - 1)
            state.ended = now
        }
        log.debug("prompt ended")
    }
}

/// When the cover shows (pure, so tests pin it): as the app goes to the background, always; as it stops being active
/// (the app switcher, Control Center, Notification Center, an alert iOS shows by itself), unless a prompt the app asked
/// for is up. While such a prompt is up the app switcher finds the app already inactive and sends nothing new, so it
/// shows the app as it is behind the prompt; going on to another app or the home screen covers it.
nonisolated enum PrivacyCoverRule {
    enum Moment { case willDeactivate, didEnterBackground }

    static func shows(at moment: Moment, promptUp: Bool) -> Bool {
        switch moment {
        case .didEnterBackground: true
        case .willDeactivate: !promptUp
        }
    }
}

/// Puts the cover in a window of its own above everything the app shows (sheets and alerts included), on the app's
/// scene. Shown at once when the scene stops being active (`willDeactivate`, before iOS takes the app switcher's
/// picture) and when it goes to the background (`PrivacyCoverRule`: not behind the app's own prompts); faded out when the
/// scene is active again. Never takes touches.
/// `AppRoot` attaches it to the app's window (`WindowReference`) and tells it the look the window shows (`show(_:)`):
/// it takes that look, also the app's extra appearance (Aresium's Wine), never the launch screen's in its place.
/// DEBUG: `-privacyCover` keeps it shown, for screenshots.
final class PrivacyCoverWindow {
    private let cover: PrivacyCover
    private let look: AppLook
    /// The look the app's window shows now (`AppRoot`).
    private var shown = ShownAppearance(scheme: nil, extra: false)
    private weak var appWindow: UIWindow?
    private var coverWindow: UIWindow?
    private var host: UIHostingController<PrivacyCoverView>?
    private var observers: [NSObjectProtocol] = []
    private var pinned = false
    private static let log = Logger(subsystem: "de.ares-empire.shared", category: "cover")

    init(cover: PrivacyCover, look: AppLook = .empire) {
        self.cover = cover
        self.look = look
    }

    /// The look the app's window shows now; a cover on screen (DEBUG `-privacyCover`) takes it at once.
    func show(_ shown: ShownAppearance) {
        guard shown != self.shown else { return }
        let extraChanged = shown.extra != self.shown.extra
        self.shown = shown
        if extraChanged, let host { dress(host) }
        if let coverWindow, !coverWindow.isHidden { coverWindow.overrideUserInterfaceStyle = shown.interfaceStyle }
    }

    private func dress(_ host: UIHostingController<PrivacyCoverView>) {
        host.rootView = PrivacyCoverView(cover: cover, look: look, extra: shown.extra)
        host.view.backgroundColor = PrivacyCoverView.ground(look, extra: shown.extra)
    }

    isolated deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// Called whenever the app's window is known; a window it already covers changes nothing.
    func attach(to window: UIWindow?) {
        guard let window, window !== appWindow, let scene = window.windowScene else { return }
        observers.forEach(NotificationCenter.default.removeObserver)
        coverWindow?.isHidden = true
        appWindow = window

        let coverWindow = UIWindow(windowScene: scene)
        coverWindow.windowLevel = .alert + 1
        coverWindow.isUserInteractionEnabled = false
        let host = UIHostingController(rootView: PrivacyCoverView(cover: cover, look: look, extra: shown.extra))
        dress(host)
        self.host = host
        coverWindow.rootViewController = host
        coverWindow.isHidden = true
        self.coverWindow = coverWindow

        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIScene.willDeactivateNotification, object: scene, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.show(at: .willDeactivate) }
            },
            center.addObserver(forName: UIScene.didEnterBackgroundNotification, object: scene, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.show(at: .didEnterBackground) }
            },
            center.addObserver(forName: UIScene.didActivateNotification, object: scene, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.hide() }
            },
        ]
        #if DEBUG
        if LaunchArguments.current.contains("-privacyCover") {
            pinned = true
            show()
        }
        #endif
    }

    private func show(at moment: PrivacyCoverRule.Moment) {
        guard PrivacyCoverRule.shows(at: moment, promptUp: SystemPrompt.isUp) else {
            Self.log.debug("cover held back: the app's own prompt is up")
            return
        }
        show()
    }

    private func show() {
        guard let coverWindow else { return }
        // The cover takes the look the app shows now (its choice, a mode that holds one, like Aresium's red, or the
        // app's extra appearance), as `AppRoot` resolved it for the window.
        coverWindow.overrideUserInterfaceStyle = shown.interfaceStyle
        coverWindow.layer.removeAllAnimations()
        coverWindow.alpha = 1
        coverWindow.isHidden = false
        Self.log.debug("cover shown")
    }

    private func hide() {
        guard let coverWindow, !coverWindow.isHidden, !pinned else { return }
        UIView.animate(withDuration: 0.18, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
            coverWindow.alpha = 0
        } completion: { finished in
            if finished { coverWindow.isHidden = true }
        }
        Self.log.debug("cover hidden")
    }
}
