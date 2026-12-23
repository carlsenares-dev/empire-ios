import Testing
import UIKit
@testable import Aresium

/// Add cash as opened from the Cash page, on the app's whole screen.
@MainActor
struct CashFormTests {
    /// The page draws again while its form is open. What is typed stays, Save takes it, and the next form is empty.
    @Test func whatIsTypedOnTheCashPageStays() async throws {
        let app = try await ShownApp(arguments: ["-redesignLook"])
        defer { app.close() }
        app.cover.places.month.path = [DashboardRoute(category: "", side: .expenses, month: "2025-09", cash: true)]

        try await app.tap("Add received cash")
        try await app.wait("the form") { app.rests && app.windows.count == 1 && app.field != nil }
        try await app.type("12.50")
        try await Task.sleep(for: .milliseconds(500))                 // the page has drawn again by then
        try #require(app.field?.text == "12.50" && saves(app), "the amount stays: \(app.field?.text ?? "no field")")
        try await app.tap("Save")
        try await app.wait("the form to close") { app.rests && app.windows.isEmpty }
        let saved = try #require(try await app.phone.cash()).movements
        #expect(saved.map(\.amount) == [12.5])

        try await app.tap("Add spending")
        try await app.wait("the next form") { app.rests && app.windows.count == 1 && app.field != nil }
        #expect(app.field?.text == "" && !saves(app))
    }

    private func saves(_ app: ShownApp) -> Bool {
        app.control("Save").map { !$0.accessibilityTraits.contains(.notEnabled) } ?? false
    }
}
