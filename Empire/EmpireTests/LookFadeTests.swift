import SwiftUI
import Testing
import UIKit
@testable import Empire

/// The fade of a look choice (Shared/Design/LookFade.swift): the choice is always written, one still at most lies over
/// the window and none stays, and the still is out of the way of touches, VoiceOver and the app switcher.
@MainActor
@Suite(.serialized)
struct LookFadeTests {
    /// A window with a screen on the app's scene, and the fade's stills over it.
    private final class Shown {
        let window: UIWindow
        let fade: LookFade
        private let own: Set<UIView>

        init(takeStill: ((UIWindow) -> UIView?)? = nil) async throws {
            let scene = try await Shown.activeScene()
            window = UIWindow(windowScene: scene)
            window.rootViewController = UIViewController()
            window.makeKeyAndVisible()
            // A window not drawn yet has no still: the tests begin once it is on screen.
            let window = window
            try await wait("the window's first frame") { window.snapshotView(afterScreenUpdates: false) != nil }
            own = Set(window.subviews)
            fade = takeStill.map(LookFade.init(takeStill:)) ?? LookFade()
            fade.window = window
        }

        var stills: [UIView] { window.subviews.filter { !own.contains($0) } }

        func close() {
            fade.end()
            window.isHidden = true
            window.rootViewController = nil
        }

        static func activeScene() async throws -> UIWindowScene {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            try await wait("the app to be active") { scene.activationState == .foregroundActive }
            return scene
        }
    }

    private struct TookTooLong: Error { let what: String }

    private static func wait(_ what: String, _ condition: () -> Bool) async throws {
        let start = ContinuousClock.now
        while !condition() {
            guard ContinuousClock.now - start < .seconds(10) else { throw TookTooLong(what: what) }
            try await Task.sleep(for: .milliseconds(4))
        }
    }

    @Test func withoutAWindowTheChoiceIsWrittenAtOnce() {
        let fade = LookFade()
        var written = 0
        fade.change { written += 1 }
        #expect(written == 1 && fade.still == nil)
    }

    @Test func aWindowOffTheScreenOrWithoutAStillWritesTheChoiceWithoutAFade() async throws {
        let loose = LookFade()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.windowScene = nil
        loose.window = window
        var written = 0
        loose.change { written += 1 }
        #expect(written == 1 && loose.still == nil && window.subviews.isEmpty)

        let shown = try await Shown(takeStill: { _ in nil })
        defer { shown.close() }
        shown.fade.change { written += 1 }
        #expect(written == 2 && shown.fade.still == nil && shown.stills.isEmpty)
    }

    /// The still is taken before the choice is written, lies over everything in the window while it is, and is gone when
    /// it has faded.
    @Test func theStillCoversTheWindowWhileTheChoiceIsWrittenAndThenGoes() async throws {
        var steps: [String] = []
        let shown = try await Shown(takeStill: { window in
            steps.append("still")
            return window.snapshotView(afterScreenUpdates: false)
        })
        defer { shown.close() }
        shown.fade.change {
            steps.append("written")
            #expect(shown.window.subviews.last === shown.fade.still && shown.stills.count == 1)
        }
        #expect(steps == ["still", "written"])
        #expect(shown.fade.still?.frame == shown.window.bounds)
        try await Self.wait("the still to go") { shown.stills.isEmpty }
        #expect(shown.fade.still == nil)
    }

    @Test func theStillTakesNoTouchesAndIsNotThereForVoiceOver() async throws {
        let shown = try await Shown()
        defer { shown.close() }
        let middle = CGPoint(x: shown.window.bounds.midX, y: shown.window.bounds.midY)
        let touched = shown.window.hitTest(middle, with: nil)
        shown.fade.change {}
        let still = try #require(shown.fade.still)
        #expect(!still.isUserInteractionEnabled && still.accessibilityElementsHidden)
        #expect(touched != nil && shown.window.hitTest(middle, with: nil) === touched, "the screen under it")
    }

    /// Two choices at once, then one while the second's still is already fading: both written, one still, in the end none.
    @Test func quickChoicesLeaveOneStillAndInTheEndNone() async throws {
        let shown = try await Shown()
        defer { shown.close() }
        var written: [Int] = []
        shown.fade.change { written.append(1) }
        let first = try #require(shown.fade.still)
        shown.fade.change { written.append(2) }
        let second = try #require(shown.fade.still)
        #expect(written == [1, 2] && first !== second)
        #expect(shown.stills == [second] && first.superview == nil)
        try await Self.wait("the second still to fade") { second.alpha == 0 }
        shown.fade.change { written.append(3) }
        let third = try #require(shown.fade.still)
        #expect(written == [1, 2, 3] && shown.stills == [third])
        try await Self.wait("the last still to go") { shown.stills.isEmpty }
        #expect(shown.fade.still == nil)
    }

    /// The app switcher, Control Center, a call: the still is gone before anything else is drawn, also before it began to
    /// fade, and does not come back.
    @Test func theStillGoesAtOnceWhenTheSceneStopsBeingActive() async throws {
        let shown = try await Shown()
        defer { shown.close() }
        let scene = try #require(shown.window.windowScene)
        for fading in [false, true] {
            shown.fade.change {}
            let still = try #require(shown.fade.still)
            if fading { try await Self.wait("the fade to begin") { still.alpha == 0 } }
            NotificationCenter.default.post(name: UIScene.willDeactivateNotification, object: scene)
            #expect(shown.fade.still == nil && shown.stills.isEmpty, "fading: \(fading)")
        }
        NotificationCenter.default.post(name: UIScene.didActivateNotification, object: scene)      // the cover away again
        try await Task.sleep(for: .milliseconds(100))
        #expect(shown.stills.isEmpty)
    }

    /// The root offers the fade of its own window to its screens; the choice already chosen is written without one.
    @Test func theRootFadesItsWindow() async throws {
        final class Seen { var changeLook: ChangeLookAction? }
        struct Probe: View {
            let seen: Seen
            @Environment(\.changeLook) private var changeLook
            var body: some View { Color.clear.onAppear { seen.changeLook = changeLook } }
        }
        let seen = Seen()
        let window = UIWindow(windowScene: try await Shown.activeScene())
        window.rootViewController = UIHostingController(rootView: AppRoot(cover: PrivacyCover(word: "Fade")) { Probe(seen: seen) })
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        try await Self.wait("the root") { seen.changeLook != nil }
        let changeLook = try #require(seen.changeLook)
        let own = window.subviews.count
        var written = 0
        changeLook(fading: false) { written += 1 }
        #expect(written == 1 && window.subviews.count == own)
        changeLook(fading: true) { written += 1 }
        #expect(written == 2 && window.subviews.count == own + 1)
        try await Self.wait("the still to go") { window.subviews.count == own }
    }
}
