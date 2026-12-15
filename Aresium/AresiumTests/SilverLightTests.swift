import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// The silver panels' light: the setting (still by default), the band's place for any tilt (always inside its travel),
/// and when the readings run: only with Moves when you tilt, without Reduce Motion, while the app is active, a panel that
/// follows the light is on screen and the iPhone has device motion; otherwise they stop and the band is still.
@MainActor
struct SilverLightTests {
    /// Readings handed over by the test; it records whether they run.
    final class TestSensor: TiltSensor {
        var isAvailable = true
        private(set) var running = false
        private(set) var starts = 0
        private var take: (@MainActor @Sendable (TiltReading) -> Void)?

        func start(_ take: @escaping @MainActor @Sendable (TiltReading) -> Void) {
            running = true
            starts += 1
            self.take = take
        }

        func stop() { running = false }

        /// A reading, delivered whether or not readings run (a late one after stopping).
        func send(_ reading: TiltReading) { take?(reading) }
    }

    /// Readings that tilt the iPhone away from where it rests, so the band moves.
    private func lean(_ sensor: TestSensor, readings: Int = 20) {
        sensor.send(TiltReading(x: 0, y: -0.6))
        for _ in 0..<readings { sensor.send(TiltReading(x: 0.3, y: -0.8)) }
    }

    /// A tilt with everything that lets it follow, but the one thing the test changes.
    private func followingTilt(_ sensor: TestSensor) -> SilverTilt {
        let tilt = SilverTilt(sensor: sensor)
        tilt.setting = .moves
        tilt.active = true
        tilt.light.panelAppeared()
        return tilt
    }

    // MARK: the setting

    @Test func theSettingIsStillUntilMovingIsChosen() {
        let defaults = PhoneTest.defaults()
        #expect(SilverLightSetting.standard == .still)
        #expect(SilverLightSetting.stored(in: defaults) == .still, "nothing stored")
        defaults.set("moves", forKey: SilverLightSetting.key)
        #expect(SilverLightSetting.stored(in: defaults) == .moves)
        defaults.set("still", forKey: SilverLightSetting.key)
        #expect(SilverLightSetting.stored(in: defaults) == .still)
        defaults.set("sparkles", forKey: SilverLightSetting.key)
        #expect(SilverLightSetting.stored(in: defaults) == .still, "anything unknown is the default")
        #expect(SilverLightSetting.key == "aresium.silverLight")
        #expect(SilverLightSetting.allCases == [.still, .moves])
    }

    @Test func theSettingsNames() {
        AppLanguage.$scoped.withValue(.english) {
            #expect(SilverLightSetting.still.name == "Still")
            #expect(SilverLightSetting.moves.name == "Moves when you tilt")
            #expect(SilverLightSetting.still.shortName == "Still")
            #expect(SilverLightSetting.moves.shortName == "Moves")
        }
        AppLanguage.$scoped.withValue(.german) {
            #expect(SilverLightSetting.still.name == "Ruhig")
            #expect(SilverLightSetting.moves.name == "Bewegt sich beim Neigen")
            #expect(SilverLightSetting.still.shortName == "Ruhig")
            #expect(SilverLightSetting.moves.shortName == "Bewegt sich")
        }
    }

    // MARK: the band's place

    @Test func theTravelIsAroundTheStillPlaceAndDrawnAsGiven() {
        let travel = SilverSheen.travel
        #expect(travel.lowerBound < SilverSheen.still && SilverSheen.still < travel.upperBound)
        #expect(abs((SilverSheen.still - travel.lowerBound) - (travel.upperBound - SilverSheen.still)) < 1e-9)
        // The panel draws every place of the travel where it is given, its shade and soft edge on the panel.
        for place in [travel.lowerBound, SilverSheen.still, travel.upperBound] {
            #expect(SilverSheen(band: place).place == place)
        }
        #expect(travel.lowerBound - SilverSheen.reach > 0 && travel.upperBound + SilverSheen.reach < 1)
    }

    @Test func aPlaceIsHeldInsideTheTravel() {
        #expect(SilverSheen.inTravel(-5) == SilverSheen.travel.lowerBound)
        #expect(SilverSheen.inTravel(5) == SilverSheen.travel.upperBound)
        #expect(SilverSheen.inTravel(.nan) == SilverSheen.still)
        #expect(SilverSheen.inTravel(.infinity) == SilverSheen.still)
        #expect(SilverSheen.inTravel(0.5) == 0.5)
        #expect(SilverLight(band: 9).band == SilverSheen.travel.upperBound)
    }

    @Test func noTiltIsTheStillPlaceAndATiltStaysInTheTravel() {
        #expect(SilverTiltFilter.place(tilt: 0) == SilverSheen.still)
        #expect(SilverTiltFilter.place(tilt: .nan) == SilverSheen.still)
        var previous = -Double.infinity
        for step in -400...400 {
            let tilt = Double(step) / 40                     // −10…10, far past any real reading
            let place = SilverTiltFilter.place(tilt: tilt)
            #expect(SilverSheen.travel.contains(place))
            #expect(place >= previous, "a larger tilt never moves the band back")
            previous = place
        }
        #expect(SilverTiltFilter.place(tilt: 0.35) > SilverSheen.still + 0.08, "about 20° goes most of the way")
        #expect(SilverTiltFilter.place(tilt: -0.35) < SilverSheen.still - 0.08)
    }

    /// Any readings, real or not, in any order: the band is always inside its travel.
    @Test func theBandStaysInTheTravelForAnyAttitude() {
        let values: [Double] = [-1e9, -2, -1, -0.7, -0.3, 0, 0.3, 0.7, 1, 2, 1e9, .nan, .infinity, -.infinity]
        var filter = SilverTiltFilter()
        for x in values {
            for y in values {
                let place = filter.take(TiltReading(x: x, y: y))
                #expect(SilverSheen.travel.contains(place), "x \(x), y \(y)")
            }
        }
        var generator = SystemRandomNumberGenerator()
        var random = SilverTiltFilter()
        for _ in 0..<5_000 {
            let place = random.take(TiltReading(x: .random(in: -1...1, using: &generator),
                                                y: .random(in: -1...1, using: &generator)))
            #expect(SilverSheen.travel.contains(place))
        }
    }

    @Test func aTiltMovesTheBandSmoothlyAndItSettlesBackWhenHeldStill() {
        var filter = SilverTiltFilter()
        #expect(filter.take(TiltReading(x: 0, y: -0.6)) == SilverSheen.still, "the first reading is where it rests")
        let first = filter.take(TiltReading(x: 0.3, y: -0.6))
        #expect(first > SilverSheen.still)
        #expect(first < SilverTiltFilter.place(tilt: 0.3), "one reading moves it only part of the way")
        var place = first
        for _ in 0..<30 { place = filter.take(TiltReading(x: 0.3, y: -0.6)) }
        #expect(place > SilverSheen.still + 0.06, "half a second at that tilt: most of the way")
        for _ in 0..<1_500 { place = filter.take(TiltReading(x: 0.3, y: -0.6)) }
        #expect(abs(place - SilverSheen.still) < 0.01, "held still at the new tilt, it glides back")
        // Not a number changes nothing.
        #expect(filter.take(TiltReading(x: .nan, y: 0)) == place)
    }

    // MARK: when the readings run

    @Test func stillKeepsTheBandStillAndTheReadingsOff() {
        let sensor = TestSensor()
        let tilt = followingTilt(sensor)
        tilt.setting = .still
        #expect(!sensor.running && !tilt.follows && tilt.light.band == SilverSheen.still)
        tilt.setting = .moves
        #expect(sensor.running && tilt.follows)
        lean(sensor)
        #expect(tilt.light.band != SilverSheen.still)
        tilt.setting = .still
        #expect(!sensor.running && tilt.light.band == SilverSheen.still, "back to still at once")
    }

    @Test func reduceMotionKeepsTheBandStill() {
        let sensor = TestSensor()
        let tilt = followingTilt(sensor)
        lean(sensor)
        #expect(tilt.light.band != SilverSheen.still)
        tilt.reduceMotion = true
        #expect(!sensor.running && tilt.light.band == SilverSheen.still)
        lean(sensor)
        #expect(tilt.light.band == SilverSheen.still, "a late reading moves nothing")
        tilt.reduceMotion = false
        #expect(sensor.running && sensor.starts == 2)
    }

    @Test func readingsStopWhenNoPanelIsOnScreen() {
        let sensor = TestSensor()
        let tilt = SilverTilt(sensor: sensor)
        tilt.setting = .moves
        tilt.active = true
        #expect(!sensor.running, "no panel: no readings")
        tilt.light.panelAppeared()
        tilt.light.panelAppeared()
        #expect(sensor.running && sensor.starts == 1, "one start for any number of panels")
        lean(sensor)
        tilt.light.panelDisappeared()
        #expect(sensor.running, "one panel still shows")
        tilt.light.panelDisappeared()
        #expect(!sensor.running && tilt.light.band == SilverSheen.still)
        tilt.light.panelDisappeared()
        #expect(tilt.light.panels == 0, "never below none")
        tilt.light.panelAppeared()
        #expect(sensor.running && sensor.starts == 2)
    }

    @Test func readingsStopInTheBackground() {
        let sensor = TestSensor()
        let tilt = followingTilt(sensor)
        lean(sensor)
        tilt.active = false
        #expect(!sensor.running && tilt.light.band == SilverSheen.still)
        lean(sensor)
        #expect(tilt.light.band == SilverSheen.still)
        tilt.active = true
        #expect(sensor.running)
        sensor.send(TiltReading(x: 0.3, y: -0.8))
        #expect(tilt.light.band == SilverSheen.still, "after a start the first reading is the new rest")
    }

    @Test func withoutDeviceMotionTheBandIsStill() {
        let sensor = TestSensor()
        sensor.isAvailable = false
        let tilt = followingTilt(sensor)
        #expect(!sensor.running && sensor.starts == 0 && tilt.light.band == SilverSheen.still)
    }

    // MARK: the panel on screen

    /// A panel that follows the light counts itself while it shows; one with a band of its own never does.
    @Test func aPanelTellsTheLightWhileItShows() async throws {
        let light = SilverLight()
        let window = UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first))
        defer { window.isHidden = true; window.rootViewController = nil }
        window.rootViewController = UIHostingController(rootView: Text(verbatim: "panel").padding(40).silverPanel()
            .environment(\.silverLight, light))
        window.makeKeyAndVisible()
        try await waitUntil("the panel") { light.panels == 1 }
        window.rootViewController = UIHostingController(rootView: Text(verbatim: "none"))
        try await waitUntil("the panel gone") { light.panels == 0 }
        window.rootViewController = UIHostingController(rootView: Text(verbatim: "fixed").silverPanel(band: 0.45)
            .environment(\.silverLight, light))
        try await Task.sleep(for: .milliseconds(200))
        #expect(light.panels == 0, "a band of its own follows nothing")
    }

    private func waitUntil(_ what: String, _ condition: () -> Bool) async throws {
        let start = ContinuousClock.now
        while !condition() {
            guard ContinuousClock.now - start < .seconds(5) else {
                Issue.record("timed out waiting for \(what)")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
