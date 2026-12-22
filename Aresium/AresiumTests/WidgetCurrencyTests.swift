import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// The widgets write their amounts in the currency of their own file, whatever the app shows meanwhile.
@MainActor
struct WidgetCurrencyTests {
    private static let pounds = HomeTest.pounds, yen = HomeCurrency("JPY")!

    private func dashboard(in home: HomeCurrency) throws -> Dashboard {
        var dashboard = try Dashboard.sample()
        dashboard.homeCurrency = home
        return dashboard
    }

    private func snapshot(in home: HomeCurrency) throws -> WidgetSnapshot {
        try #require(WidgetSnapshot(dashboard: dashboard(in: home)))
    }

    /// The file's fields as text, in a fixed order.
    private func file(_ snapshot: WidgetSnapshot) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(snapshot), as: UTF8.self)
    }

    private func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "widget-currency-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    // MARK: the file

    @Test func inEurosTheFileSaysNothingOfACurrency() throws {
        let euros = try snapshot(in: .euro), text = try file(euros)
        #expect(euros.currency == nil && euros.homeCurrency == .euro)
        let fields = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        #expect(Set(fields.keys) == ["monthKey", "monthLabel", "daysInMonth", "dayExpenseRunning", "expense", "income", "result",
                                     "newestTransactionDate", "categories", "phone", "gated"])
        // Read back and written again: the same bytes.
        #expect(try file(JSONDecoder().decode(WidgetSnapshot.self, from: Data(text.utf8))) == text)
    }

    @Test(arguments: ["GBP", "JPY"]) func anotherCurrencyIsInTheFile(code: String) throws {
        let home = try #require(HomeCurrency(code)), saved = try snapshot(in: home)
        #expect(saved.currency == code && saved.homeCurrency == home)
        let text = try file(saved)
        #expect(text.replacing("\"currency\":\"\(code)\",", with: "") == (try file(snapshot(in: .euro))), "only the code is added")
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: Data(text.utf8)) == saved)
    }

    /// A code no amount can be written in: no widget shows numbers, least of all as euros.
    @Test(arguments: ["BHD", "XXX", "", "€"]) func anUnknownCodeMakesTheFileUnreadable(code: String) throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let text = try file(snapshot(in: Self.pounds)).replacing("\"GBP\"", with: "\"\(code)\"")
        try Data(text.utf8).write(to: folder.appending(path: "widget-snapshot.json"))
        let store = WidgetSnapshotStore(directory: folder)
        guard case .failed = store.shown().result else { Issue.record("\(code) was read"); return }
        #expect(store.shown().snapshot == nil && !store.shown().locked && store.shownCategories().isEmpty)
        // The app can still replace and remove it.
        try store.save(snapshot(in: Self.yen))
        #expect(store.shown().snapshot?.homeCurrency == Self.yen)
        try store.delete()
        #expect(!store.hasSnapshotFile)
    }

    @Test func thePublisherWritesTheDashboardsOwnCurrency() throws {
        let publisher = WidgetSnapshotPublisher.temporary()
        try HomeCurrency.$scoped.withValue(.euro) { try publisher.publish(dashboard(in: Self.pounds)) }
        #expect(publisher.store.shown().snapshot?.currency == "GBP")
        try publisher.publish(dashboard(in: .euro))
        #expect(publisher.store.shown().snapshot?.currency == nil)
        try publisher.clear()
    }

    @Test func theGallerysSampleStaysInEuros() throws {
        let sample = try HomeCurrency.$scoped.withValue(Self.pounds) { try #require(WidgetSnapshot.sample) }
        #expect(sample.currency == nil && sample.homeCurrency == .euro)
    }

    // MARK: the views

    private enum Kind: CaseIterable { case month, categories }

    private func image(_ kind: Kind, _ snapshot: WidgetSnapshot, appIn app: HomeCurrency) throws -> Data {
        let date = try #require(WidgetFormatting.date("2025-10-24"))
        return try HomeCurrency.$scoped.withValue(app) {
            let view = Group {
                switch kind {
                case .month: SpendingWidgetView(snapshot: snapshot, theme: .light, date: date)
                // "Coins" is the one symbol that follows the currency.
                case .categories: CategoriesWidgetView(snapshot: snapshot, firstCategory: "Coins", secondCategory: nil,
                                                       theme: .light, date: date)
                }
            }
            let renderer = ImageRenderer(content: view.frame(width: 300, height: 170))
            renderer.scale = 2
            return try #require(renderer.uiImage?.pngData())
        }
    }

    /// `file` with a category that has the coin.
    private func withCoins(_ home: HomeCurrency) throws -> WidgetSnapshot {
        let coin = "{\"name\":\"Coins\",\"icon\":\"Coins\",\"color\":\"#34E27A\",\"total\":12.5},"
        let text = try file(snapshot(in: home)).replacing("\"categories\":[", with: "\"categories\":[" + coin, maxReplacements: 1)
        return try JSONDecoder().decode(WidgetSnapshot.self, from: Data(text.utf8))
    }

    /// The renderer's first pictures can differ in a few pixels from its later ones of the very same view, so both are drawn
    /// again before they count as different. Another currency never draws alike.
    private func drawsAlike(_ kind: Kind, _ snapshot: WidgetSnapshot, appIn one: HomeCurrency, and other: HomeCurrency) throws -> Bool {
        for _ in 0..<5 where try image(kind, snapshot, appIn: one) == image(kind, snapshot, appIn: other) { return true }
        return false
    }

    /// Drawn while the app shows euros, pounds or yen, a widget is the same picture; only its own file changes it.
    @Test func everyWidgetTakesItsCurrencyFromItsOwnFile() throws {
        for kind in Kind.allCases {
            var pictures: [Data] = []
            for home in [HomeCurrency.euro, Self.pounds, Self.yen] {
                let snapshot = try withCoins(home)
                for app in [HomeCurrency.euro, Self.pounds, Self.yen] where app != home {
                    #expect(try drawsAlike(kind, snapshot, appIn: home, and: app),
                            "\(kind): a file in \(home.code), the app in \(app.code)")
                }
                pictures.append(try image(kind, snapshot, appIn: home))
            }
            #expect(Set(pictures).count == 3, "\(kind): the currencies look alike")
        }
    }
}
