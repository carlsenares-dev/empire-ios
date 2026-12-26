import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// Buttons drawn as one accessibility element of their own (their words and value set on it) still do their action
/// when VoiceOver activates them, as a tap does.
@MainActor
@Suite(.serialized)
struct ButtonElementTests {
    /// Income | Expenses (`SwitchTabs`, also on History, Cash and the bank guide): each column chooses its side.
    @Test func aSwitchColumnChoosesItsSideThroughVoiceOver() async throws {
        let chosen = Chosen()
        let shown = try ShownView(SwitchHost(chosen: chosen))
        defer { shown.close() }
        try await shown.wait("the columns") { shown.control(id: "side-income") != nil }
        let income = try #require(shown.control(id: "side-income"))
        #expect(income.accessibilityLabel == "Income" && income.accessibilityValue == "€2,000")
        #expect(income.accessibilityTraits.contains(.button))
        _ = income.accessibilityActivate()
        try await shown.wait("Income chosen") { chosen.sides == [.income] }
    }
}

@MainActor
private final class Chosen {
    var sides: [DashboardSide] = []
}

private struct SwitchHost: View {
    let chosen: Chosen
    @Namespace private var line

    var body: some View {
        SideTabs(tabs: [.init(side: .income, title: "Income", amount: "€2,000"),
                        .init(side: .expenses, title: "Expenses", amount: "€400")],
                 chosen: .expenses, namespace: line, reduceMotion: true) { chosen.sides.append($0) }
    }
}

/// A view alone in a window, its controls found by identifier as VoiceOver and a UI test find them.
@MainActor
final class ShownView {
    let window: UIWindow

    init(_ view: some View) throws {
        Accessibility.turnOn
        window = UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first))
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
    }

    func control(id: String) -> NSObject? {
        var found: NSObject?
        let identifier = NSSelectorFromString("accessibilityIdentifier")
        func collect(_ node: NSObject) {
            guard found == nil else { return }
            if node.isAccessibilityElement, node.responds(to: identifier),
               node.perform(identifier)?.takeUnretainedValue() as? String == id {
                found = node
                return
            }
            ((node.accessibilityElements as? [NSObject]) ?? (node as? UIView)?.subviews ?? []).forEach(collect)
        }
        window.rootViewController.map { collect($0.view) }
        return found
    }

    func wait(_ what: String, _ condition: () -> Bool) async throws {
        let start = ContinuousClock.now
        while !condition() {
            try #require(ContinuousClock.now - start < .seconds(ShownApp.patience), "waited for \(what)")
            try await Task.sleep(for: .milliseconds(4))
        }
    }
}
