import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// The new look's rules the Month screen rests on: one red-mode flag per launch (a sample's own), light and dark from
/// the colour scheme with Wine the only look of its own, the pressed row, the panel's labels, Wine over a held scheme,
/// and the band that turns Wine on and back off.
@MainActor
@Suite(.serialized)
struct MonthLookTests {
    // MARK: one flag per launch

    @Test func aSampleKeepsRedModeUnderItsOwnKey() {
        #expect(ThemeState.key(arguments: []) == ThemeState.preferenceKey)
        #expect(ThemeState.key(arguments: ["-redesignLook"]) == ThemeState.preferenceKey)
        for sample in ["-sampleData", "-samplePhone", "-samplePhoneEmpty"] {
            #expect(ThemeState.key(arguments: [sample]) == ThemeState.sampleKey)
            #expect(ThemeState.key(arguments: ["-redesignLook", sample, "-sampleRed"]) == ThemeState.sampleKey)
        }
        #expect(ThemeState.sampleKey != ThemeState.preferenceKey)
    }

    /// The band, Settings → Appearance (Wine) and the window read the same flag: the identity's extra appearance is
    /// kept under this launch's key.
    @Test func settingsAndTheWindowReadTheLaunchsFlag() {
        let real = AresiumLaunchLook.identity(arguments: ["-redesignLook"])
        #expect(real.look.extraAppearance?.key == ThemeState.preferenceKey)
        for sample in ["-sampleData", "-samplePhone", "-samplePhoneEmpty"] {
            let identity = AresiumLaunchLook.identity(arguments: ["-redesignLook", sample])
            #expect(identity.look.extraAppearance?.key == ThemeState.sampleKey)
            #expect(identity.look.extraAppearance?.scheme == .dark)
            AppLanguage.$scoped.withValue(.english) { #expect(identity.look.extraAppearance?.name() == "Wine") }
        }
        // Today's look offers no Wine, in a sample or not.
        #expect(AresiumLaunchLook.identity(arguments: ["-samplePhone"]).look.extraAppearance == nil)
    }

    /// A sample starts as `-sampleRed` says, each launch, and never writes the real flag.
    @Test func aSampleStartsAsItsArgumentSays() throws {
        let name = "aresium-tests-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(true, forKey: ThemeState.preferenceKey)
        ThemeState.startSample(arguments: ["-samplePhone", "-sampleRed"], defaults: defaults)
        #expect(defaults.bool(forKey: ThemeState.sampleKey))
        ThemeState.startSample(arguments: ["-samplePhone"], defaults: defaults)
        #expect(defaults.object(forKey: ThemeState.sampleKey) as? Bool == false)
        ThemeState.startSample(arguments: ["-redesignLook", "-sampleRed"], defaults: defaults)
        #expect(defaults.object(forKey: ThemeState.sampleKey) as? Bool == false, "no sample, nothing written")
        #expect(defaults.bool(forKey: ThemeState.preferenceKey), "the real flag as it was")
    }

    // MARK: light and dark follow the colour scheme

    @Test func lightAndDarkFollowTheColourSchemeAndWineIsTheLooksOwn() {
        var environment = EnvironmentValues()
        environment.colorScheme = .light
        #expect(environment.windowLook == .light)
        environment.colorScheme = .dark
        #expect(environment.windowLook == .dark, "a part held in dark draws in dark")
        environment.showsExtraAppearance = true
        #expect(environment.windowLook == .extra)
        environment.colorScheme = .light
        #expect(environment.windowLook == .extra, "Wine whatever the scheme")
        // The tokens resolve from it.
        environment.showsExtraAppearance = false
        environment.colorScheme = .dark
        #expect(AresiumColor.ink.resolve(in: environment) == AresiumColor.ink.color(.dark).resolve(in: environment))
        environment.showsExtraAppearance = true
        #expect(AresiumColor.ground.resolve(in: environment) == AresiumColor.ground.color(.extra).resolve(in: environment))
    }

    // MARK: Wine over a held scheme

    /// Red mode holds the window in dark. Over light or dark the held scheme applies; Wine stays Wine.
    @Test func wineWinsOverAHeldScheme() {
        let wine = ShownAppearance(scheme: .dark, extra: true)
        #expect(wine.holding(.dark) == wine && wine.holding(.light) == wine && wine.holding(nil) == wine)
        let light = ShownAppearance(scheme: .light, extra: false)
        #expect(light.holding(.dark) == ShownAppearance(scheme: .dark, extra: false))
        #expect(light.holding(nil) == light)
        // Wine chosen with red mode's flag on: the window's look is Wine whichever scheme the window reports.
        let shown = AppearanceSetting(saved: .light, extraOn: true, offered: .wine).shown.holding(.dark)
        #expect(shown.extra && shown.windowLook(showing: .light) == .extra && shown.windowLook(showing: .dark) == .extra)
    }

    // MARK: the pressed row

    @Test func aPressedRowStandsOutFromItsPanel() {
        #expect(AppLook.aresium.colors.press == AresiumColor.press)
        for look in WindowLook.allCases {
            #expect(hex(AresiumColor.press, look) != hex(AresiumColor.fill, look))
            #expect(contrast(AresiumColor.press, AresiumColor.fill, look) >= 1.1, "the press shows on a panel")
            #expect(contrast(AresiumColor.ink, AresiumColor.press, look) >= 7, "words still read while pressed")
        }
        #expect([hex(AresiumColor.press, .light), hex(AresiumColor.press, .dark), hex(AresiumColor.press, .extra)]
                == [0xE0E0E0, 0x2F2F2F, 0x6F3645])
    }

    // MARK: the panel's labels

    /// The statement's labels read at every point of the silver, wherever the band lies: the gradient sampled along
    /// its diagonal, between its stops as it is drawn.
    @Test(arguments: [SilverSheen.still, 0.3, 0.7])
    func theStatementsLabelsReadOnEveryPointOfTheSheen(band: Double) {
        let sheen = SilverSheen(band: band)
        for look in WindowLook.allCases {
            var lowest = Double.infinity, lowestInk = Double.infinity
            for step in 0...400 {
                let point = sampled(sheen, at: Double(step) / 400, look)
                lowest = min(lowest, contrast(components(AresiumColor.ink2OnSilver, look), point))
                lowestInk = min(lowestInk, contrast(components(AresiumColor.ink, look), point))
            }
            #expect(lowest >= 4.5, "labels in \(look): \(lowest)")
            #expect(lowestInk >= 7, "figures in \(look): \(lowestInk)")
        }
        #expect([hex(AresiumColor.ink2OnSilver, .light), hex(AresiumColor.ink2OnSilver, .dark),
                 hex(AresiumColor.ink2OnSilver, .extra)] == [0x5D5D5D, 0xA7A7A8, 0xC6B2B8])
    }

    @Test func theSheensStopsRunFromStartToEnd() {
        let stops = SilverSheen().stops
        #expect(stops.map(\.location) == stops.map(\.location).sorted())
        #expect(stops.first?.location == 0 && stops.last?.location == 1)
        #expect(stops.map(\.color) == [AresiumColor.silver.start, AresiumColor.silver.shade, AresiumColor.silver.band,
                                       AresiumColor.silver.glow, AresiumColor.silver.end])
    }

    // MARK: the band

    /// The Month screen's band turns Wine on, and off back to the appearance chosen before. In a sample only the
    /// sample's flag moves; outside one the real flag does (and is put back after the test).
    @Test(arguments: [false, true])
    func theBandTurnsWineOnAndBackOff(sample: Bool) async throws {
        let defaults = UserDefaults.standard
        let real = defaults.object(forKey: ThemeState.preferenceKey)
        let sampled = defaults.object(forKey: ThemeState.sampleKey)
        defer {
            defaults.set(real, forKey: ThemeState.preferenceKey)
            defaults.set(sampled, forKey: ThemeState.sampleKey)
        }
        let key = sample ? ThemeState.sampleKey : ThemeState.preferenceKey
        defaults.set(sample, forKey: ThemeState.preferenceKey)          // in a sample, the real flag starts on
        defaults.set(false, forKey: key)
        let app = try await ShownApp(arguments: ["-redesignLook"] + (sample ? ["-sampleData"] : []))
        defer { app.close() }
        try await app.wait("the Month screen") { app.control("Turn Wine on") != nil }
        try await app.tap("Turn Wine on")
        try await app.wait("Wine on") { defaults.bool(forKey: key) }
        try await app.tap("Turn Wine off")
        try await app.wait("Wine off") { !defaults.bool(forKey: key) }
        if sample { #expect(defaults.bool(forKey: ThemeState.preferenceKey), "the real flag untouched") }
    }

    /// The Month screen's links push its pages on the Month tab's place, and their arrow back returns to it.
    @Test func theMonthScreenOpensAllPaymentsAndADayAndComesBack() async throws {
        let app = try await ShownApp(arguments: ["-redesignLook"])
        defer { app.close() }
        try await app.wait("the Month screen") { app.control("Turn Wine on") != nil }
        let month = try #require(app.store.monthKey(.current))
        try await app.tap("All payments")
        try await app.wait("All payments' page") { app.cover.places.month.path == [.allPayments(month: month)] }
        let day = try #require(app.store.monthPayments(month).days.first)
        try await app.tap(DayPageWording.title(day.date))
        try await app.wait("the day's page") { app.cover.places.month.path.last == .dayPage(day.date) }
        try await app.tap("Back")
        try await app.wait("back on All payments") { app.cover.places.month.path == [.allPayments(month: month)] }
        try await app.tap("Back")
        try await app.wait("back on the Month screen") { app.cover.places.month.path.isEmpty }
    }

    // MARK: helpers

    private func sampled(_ sheen: SilverSheen, at t: Double, _ look: WindowLook) -> (Double, Double, Double) {
        let stops = sheen.stops
        guard let after = stops.firstIndex(where: { $0.location >= t }) else { return components(stops.last!.color, look) }
        guard after > 0 else { return components(stops[0].color, look) }
        let (a, b) = (stops[after - 1], stops[after])
        let f = b.location > a.location ? (t - a.location) / (b.location - a.location) : 0
        let (ca, cb) = (components(a.color, look), components(b.color, look))
        return (ca.0 + (cb.0 - ca.0) * f, ca.1 + (cb.1 - ca.1) * f, ca.2 + (cb.2 - ca.2) * f)
    }

    private func components(_ token: LookColor, _ look: WindowLook) -> (Double, Double, Double) {
        let ui = UIColor(token.color(look)).resolvedColor(with: UITraitCollection(userInterfaceStyle: look == .light ? .light : .dark))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        ui.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (Double(red), Double(green), Double(blue))
    }

    private func hex(_ token: LookColor, _ look: WindowLook) -> UInt32 {
        let (r, g, b) = components(token, look)
        func byte(_ value: Double) -> UInt32 { UInt32((value * 255).rounded()) }
        return byte(r) << 16 | byte(g) << 8 | byte(b)
    }

    private func luminance(_ c: (Double, Double, Double)) -> Double {
        func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.0) + 0.7152 * linear(c.1) + 0.0722 * linear(c.2)
    }

    private func contrast(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private func contrast(_ a: LookColor, _ b: LookColor, _ look: WindowLook) -> Double {
        contrast(components(a, look), components(b, look))
    }
}
