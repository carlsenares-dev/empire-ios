import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// The silver panels' light: the setting (still by default, read the same lenient way everywhere), the band's place for
/// any tilt (always inside its travel, by time rather than by the number of readings), and when the readings run: only
/// with Moves when you tilt, without Reduce Motion, while the app is active and not locked, a panel that follows the
/// light can be seen and the iPhone has device motion; otherwise they stop and the band is still. A brief inactive
/// phase only pauses them. Readings are filtered off the main actor; only moves large enough to draw reach it.
@MainActor
struct SilverLightTests {
    /// Readings handed over by the test; it records whether they run.
    final class TestSensor: TiltSensor {
        var isAvailable = true
        private(set) var running = false
        private(set) var starts = 0
        private(set) var take: (@Sendable (TiltReading) -> Void)?

        func start(_ take: @escaping @Sendable (TiltReading) -> Void) {
            running = true
            starts += 1
            self.take = take
        }

        func stop() { running = false }

        /// The readings' clock: 30 a second, as the device's.
        var clock = 0.0

        /// A reading, delivered whether or not readings run (a late one after stopping).
        func send(x: Double, y: Double) {
            clock += DeviceTiltSensor.interval
            take?(TiltReading(x: x, y: y, time: clock))
        }
    }

    /// Readings that tilt the iPhone away from where it rests, so the band moves; returned once its moves have landed.
    private func lean(_ sensor: TestSensor, readings: Int = 20) async throws {
        sensor.send(x: 0, y: -0.6)
        for _ in 0..<readings { sensor.send(x: 0.3, y: -0.8) }
        try await landed()
    }

    /// The band's moves are handed to the main actor as tasks of their own; this lets the ones sent so far land.
    private func landed() async throws {
        try await Task.sleep(for: .milliseconds(30))
    }

    /// A tilt with everything that lets it follow, but the one thing the test changes.
    private func followingTilt(_ sensor: TestSensor) -> SilverTilt {
        let tilt = SilverTilt(sensor: sensor)
        tilt.setting = .moves
        tilt.phase = .active
        tilt.light.panelCameIntoView()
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
        defaults.set(1, forKey: SilverLightSetting.key)
        #expect(SilverLightSetting.stored(in: defaults) == .still, "not even a string")
        #expect(SilverLightSetting(stored: "moves") == .moves && SilverLightSetting(stored: nil) == .still)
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

    /// Any readings, real or not, at any times and in any order: the band is always inside its travel.
    @Test func theBandStaysInTheTravelForAnyAttitude() {
        let values: [Double] = [-1e9, -2, -1, -0.7, -0.3, 0, 0.3, 0.7, 1, 2, 1e9, .nan, .infinity, -.infinity]
        let times: [Double] = [0, 0.033, 0.01, 5, -3, .nan, .infinity, 1e9]
        var filter = SilverTiltFilter()
        for x in values {
            for y in values {
                for time in times {
                    let place = filter.take(TiltReading(x: x, y: y, time: time))
                    #expect(SilverSheen.travel.contains(place), "x \(x), y \(y), at \(time)")
                }
            }
        }
        var generator = SystemRandomNumberGenerator()
        var random = SilverTiltFilter()
        var time = 0.0
        for _ in 0..<5_000 {
            time += .random(in: 0...0.2, using: &generator)
            let place = random.take(TiltReading(x: .random(in: -1...1, using: &generator),
                                                y: .random(in: -1...1, using: &generator), time: time))
            #expect(SilverSheen.travel.contains(place))
        }
    }

    @Test func aTiltMovesTheBandSmoothlyAndItSettlesBackWhenHeldStill() {
        var clock = 0.0
        func reading(x: Double, y: Double) -> TiltReading {
            clock += DeviceTiltSensor.interval
            return TiltReading(x: x, y: y, time: clock)
        }
        var filter = SilverTiltFilter()
        #expect(filter.take(reading(x: 0, y: -0.6)) == SilverSheen.still, "the first reading is where it rests")
        let first = filter.take(reading(x: 0.3, y: -0.6))
        #expect(first > SilverSheen.still)
        #expect(first < SilverTiltFilter.place(tilt: 0.3), "one reading moves it only part of the way")
        var place = first
        for _ in 0..<15 { place = filter.take(reading(x: 0.3, y: -0.6)) }
        #expect(place > SilverSheen.still + 0.06, "half a second at that tilt: most of the way")
        for _ in 0..<750 { place = filter.take(reading(x: 0.3, y: -0.6)) }
        #expect(abs(place - SilverSheen.still) < 0.01, "held still at the new tilt for 25 s, it glides back")
        // Not a number changes nothing.
        #expect(filter.take(TiltReading(x: .nan, y: 0, time: clock + 1)) == place)
        #expect(filter.take(TiltReading(x: 0.3, y: -0.6, time: .nan)) == place)
    }

    /// The band follows by time: the same tilt for the same second ends in the same place at 30 or 60 readings a second,
    /// and a long gap between readings counts as a short step, never a jump.
    @Test func theBandFollowsByTimeNotByReadings() {
        func lean(rate: Double, seconds: Double) -> Double {
            var filter = SilverTiltFilter()
            _ = filter.take(TiltReading(x: 0, y: -0.6, time: 0))
            var place = SilverSheen.still
            for index in 1...Int(seconds * rate) {
                place = filter.take(TiltReading(x: 0.25, y: -0.65, time: Double(index) / rate))
            }
            return place
        }
        for seconds in [0.1, 0.3, 1.0, 3.0] {
            let thirty = lean(rate: 30, seconds: seconds), sixty = lean(rate: 60, seconds: seconds)
            #expect(abs(thirty - sixty) < 0.004, "after \(seconds) s: \(thirty) and \(sixty)")
        }
        var filter = SilverTiltFilter()
        _ = filter.take(TiltReading(x: 0, y: -0.6, time: 0))
        let gap = filter.take(TiltReading(x: 0.3, y: -0.8, time: 60))
        let target = SilverTiltFilter.place(tilt: 0.5)
        #expect(gap > SilverSheen.still && gap < SilverSheen.still + (target - SilverSheen.still) * 0.7,
                "a minute's gap moves it only one short step's share of the way")
    }

    /// Only moves large enough to draw are handed over; paused, a run takes no readings, and after the pause the next
    /// reading starts a new step. Once the sensor has started again, a reading of its earlier start is left out.
    @Test func aRunHandsOverOnlyMovesThatShow() throws {
        let run = TiltRun()
        run.resume(start: 1)
        #expect(run.take(TiltReading(x: 0, y: -0.6, time: 0), start: 1) == nil, "the first reading only rests")
        let moved = try #require(run.take(TiltReading(x: 0.3, y: -0.8, time: 0.033), start: 1))
        #expect(moved > SilverSheen.still)
        #expect(run.take(TiltReading(x: 0.3, y: -0.8, time: 0.0331), start: 1) == nil,
                "a tenth of a millisecond later: too small")
        run.pause()
        #expect(run.take(TiltReading(x: -0.9, y: 0, time: 1), start: 1) == nil
                && run.take(TiltReading(x: -0.9, y: 0, time: 1.03), start: 1) == nil,
                "paused: a late reading is not taken")
        run.resume(start: 2)
        #expect(run.take(TiltReading(x: -0.9, y: 0, time: 1.06), start: 1) == nil,
                "a reading of the start before the pause, on its way still, is not taken")
        #expect(run.take(TiltReading(x: 0.9, y: 0, time: 30), start: 2) == nil,
                "after a pause the first reading only sets the time")
        let next = try #require(run.take(TiltReading(x: 0.9, y: 0, time: 30.033), start: 2))
        #expect(next > moved, "on from where it was, the late readings left out")
    }

    // MARK: when the readings run

    @Test func stillKeepsTheBandStillAndTheReadingsOff() async throws {
        let sensor = TestSensor()
        let tilt = followingTilt(sensor)
        tilt.setting = .still
        #expect(!sensor.running && !tilt.follows && tilt.light.band == SilverSheen.still)
        #expect(!tilt.light.checksCovers, "Still: panels look for covers no more than they draw a moving band")
        tilt.setting = .moves
        #expect(sensor.running && tilt.follows && tilt.light.checksCovers)
        try await lean(sensor)
        #expect(tilt.light.band != SilverSheen.still)
        tilt.setting = .still
        #expect(!sensor.running && tilt.light.band == SilverSheen.still, "back to still at once")
    }

    @Test func reduceMotionKeepsTheBandStill() async throws {
        let sensor = TestSensor()
        let tilt = followingTilt(sensor)
        try await lean(sensor)
        #expect(tilt.light.band != SilverSheen.still)
        tilt.reduceMotion = true
        #expect(!sensor.running && tilt.light.band == SilverSheen.still)
        try await lean(sensor)
        #expect(tilt.light.band == SilverSheen.still, "a late reading moves nothing")
        tilt.reduceMotion = false
        #expect(sensor.running && sensor.starts == 2)
    }

    /// The app's lock is a window over the app, which stays active under it: no motion behind it.
    @Test func theLockStopsTheReadings() async throws {
        let sensor = TestSensor()
        let tilt = followingTilt(sensor)
        try await lean(sensor)
        tilt.locked = true
        #expect(!sensor.running && !tilt.follows && tilt.light.band == SilverSheen.still && !tilt.light.checksCovers)
        try await lean(sensor)
        #expect(tilt.light.band == SilverSheen.still, "a late reading moves nothing")
        tilt.locked = false
        #expect(sensor.running && sensor.starts == 2)
    }

    @Test func readingsStopWhenNoPanelCanBeSeen() async throws {
        let sensor = TestSensor()
        let tilt = SilverTilt(sensor: sensor)
        tilt.setting = .moves
        tilt.phase = .active
        #expect(!sensor.running, "no panel: no readings")
        tilt.light.panelCameIntoView()
        tilt.light.panelCameIntoView()
        #expect(sensor.running && sensor.starts == 1, "one start for any number of panels")
        try await lean(sensor)
        tilt.light.panelLeftView()
        #expect(sensor.running, "one panel still shows")
        tilt.light.panelLeftView()
        #expect(!sensor.running && tilt.light.band == SilverSheen.still)
        #expect(tilt.light.checksCovers, "a covered panel keeps looking, to come back when the cover goes")
        tilt.light.panelLeftView()
        #expect(tilt.light.panels == 0, "never below none")
        tilt.light.panelCameIntoView()
        #expect(sensor.running && sensor.starts == 2)
    }

    @Test func readingsStopInTheBackground() async throws {
        let sensor = TestSensor()
        let tilt = followingTilt(sensor)
        try await lean(sensor)
        tilt.phase = .background
        #expect(!sensor.running && tilt.light.band == SilverSheen.still)
        try await lean(sensor)
        #expect(tilt.light.band == SilverSheen.still)
        tilt.phase = .active
        #expect(sensor.running)
        sensor.send(x: 0.3, y: -0.8)
        sensor.send(x: 0.3, y: -0.8)
        try await landed()
        #expect(tilt.light.band == SilverSheen.still, "after a stop the first reading is the new rest")
    }

    /// Control Centre, Notification Centre or a Face ID prompt make the app inactive for a moment: the readings pause,
    /// the band stays where it was and goes on from there. Only a real stop settles it.
    @Test func aBriefInactivePhaseKeepsTheBand() async throws {
        let sensor = TestSensor()
        let tilt = followingTilt(sensor)
        try await lean(sensor)
        let band = tilt.light.band
        #expect(band > SilverSheen.still + 0.02)
        tilt.phase = .inactive
        #expect(!sensor.running && !tilt.follows && tilt.light.band == band, "paused where it was")
        try await lean(sensor)
        #expect(tilt.light.band == band, "a late reading moves nothing")
        tilt.phase = .active
        #expect(sensor.running && sensor.starts == 2)
        sensor.clock += 2                                // two seconds in Control Centre
        sensor.send(x: 0.3, y: -0.8)
        sensor.send(x: 0.3, y: -0.8)
        try await landed()
        #expect(abs(tilt.light.band - band) < 0.01, "it goes on from where it was: \(tilt.light.band), was \(band)")

        tilt.phase = .inactive
        tilt.phase = .background
        #expect(tilt.light.band == SilverSheen.still, "on to the background: settled")
        tilt.phase = .active
        sensor.send(x: 0.3, y: -0.8)
        sensor.send(x: 0.3, y: -0.8)
        try await landed()
        #expect(tilt.light.band == SilverSheen.still, "and it starts afresh")
    }

    /// A move handed to the main actor just before a brief pause, and a reading of the start before it that arrives
    /// late, land after the pause on nothing: the band stays where the pause left it until the new start's readings.
    @Test func nothingFromBeforeAPauseMovesTheBandAfterIt() async throws {
        let sensor = TestSensor()
        let tilt = followingTilt(sensor)
        try await lean(sensor)
        let earlier = try #require(sensor.take)
        let band = tilt.light.band
        sensor.send(x: -0.4, y: -0.4)                    // a move on its way to the main actor, not landed yet
        tilt.phase = .inactive
        tilt.phase = .active
        #expect(sensor.running && sensor.starts == 2)
        try await landed()
        #expect(tilt.light.band == band, "the move from before the pause did not land: \(tilt.light.band), was \(band)")
        earlier(TiltReading(x: -0.4, y: -0.4, time: sensor.clock + 0.01))
        earlier(TiltReading(x: -0.4, y: -0.4, time: sensor.clock + 0.04))
        try await landed()
        #expect(tilt.light.band == band, "nor a late reading of the start before it")
        sensor.send(x: -0.4, y: -0.4)
        sensor.send(x: -0.4, y: -0.4)
        sensor.send(x: -0.4, y: -0.4)
        try await landed()
        #expect(tilt.light.band != band, "the new start's readings move it")
    }

    /// DEBUG `-silverBand`: a band held at a place stays there whatever the conditions say, as no reading moves it.
    @Test(arguments: [SilverSheen.travel.lowerBound, SilverSheen.travel.upperBound])
    func aHeldBandStaysWhereItWasPut(place: Double) {
        let tilt = SilverTilt(sensor: NoTiltSensor(), rest: place)
        #expect(tilt.light.band == place)
        tilt.setting = .moves
        tilt.phase = .active
        tilt.light.panelCameIntoView()
        tilt.reduceMotion = true
        tilt.locked = true
        tilt.phase = .background
        tilt.setting = .still
        #expect(tilt.light.band == place && tilt.rest == place)
        #expect(SilverTilt(sensor: NoTiltSensor()).rest == SilverSheen.still, "without one: the still place")
    }

    @Test func whileInactiveNothingElseIsKept() async throws {
        let sensor = TestSensor()
        let tilt = followingTilt(sensor)
        try await lean(sensor)
        tilt.phase = .inactive
        tilt.setting = .still
        #expect(tilt.light.band == SilverSheen.still, "Still chosen: still at once, inactive or not")
    }

    @Test func withoutDeviceMotionTheBandIsStill() {
        let sensor = TestSensor()
        sensor.isAvailable = false
        let tilt = followingTilt(sensor)
        #expect(!sensor.running && sensor.starts == 0 && tilt.light.band == SilverSheen.still)
    }

    /// The sensor (the app's motion manager) is made only the first time a panel can follow the light.
    @Test func theSensorIsMadeOnlyWhenAPanelCanFollow() {
        var made = 0
        let sensor = TestSensor()
        func make() -> TestSensor {
            made += 1
            return sensor
        }
        let tilt = SilverTilt(sensor: make())
        tilt.setting = .moves
        tilt.phase = .active
        tilt.light.panelLeftView()
        #expect(made == 0, "no panel yet")
        tilt.light.panelCameIntoView()
        #expect(made == 1 && sensor.running)
        tilt.light.panelLeftView()
        tilt.light.panelCameIntoView()
        #expect(made == 1 && sensor.starts == 2, "made once")
    }

    /// Readings arrive on the sensor's own queue: they are filtered there and the band moves on the main actor.
    @Test func readingsFromAnotherQueueMoveTheBand() async throws {
        let sensor = TestSensor()
        let tilt = followingTilt(sensor)
        let take = try #require(sensor.take)
        await Task.detached {
            take(TiltReading(x: 0, y: -0.6, time: 0))
            for index in 1...20 { take(TiltReading(x: 0.3, y: -0.8, time: Double(index) / 30)) }
        }.value
        try await waitUntil("the band moved") { tilt.light.band > SilverSheen.still + 0.02 }
    }

    // MARK: the panel on screen

    /// A panel that follows the light counts itself while it shows; one with a band of its own never does, and one
    /// whose band or light changes while it shows moves its count along.
    @Test func aPanelTellsTheLightWhileItShows() async throws {
        let shown = Shown(light: SilverLight())
        let window = try show(PanelHost(shown: shown))
        defer { close(window) }
        try await waitUntil("the panel") { shown.light.panels == 1 }
        shown.band = 0.45
        try await waitUntil("a band of its own") { shown.light.panels == 0 }
        shown.band = nil
        try await waitUntil("following again") { shown.light.panels == 1 }
        let first = shown.light, other = SilverLight()
        shown.light = other
        try await waitUntil("the other light") { other.panels == 1 && first.panels == 0 }
        window.rootViewController = UIHostingController(rootView: Text(verbatim: "none"))
        try await waitUntil("the panel gone") { other.panels == 0 }
    }

    /// Under a sheet or a full screen cover the panel cannot be seen: no motion runs for it. A sheet dims it at once;
    /// a cover tells it nothing, so it finds out by looking again while the light could follow.
    @Test func aPanelUnderASheetOrACoverIsNotCounted() async throws {
        let shown = Shown(light: SilverLight())
        let window = try show(PanelHost(shown: shown))
        defer { close(window) }
        try await waitUntil("the panel") { shown.light.panels == 1 }
        shown.sheet = true
        try await waitUntil("under the sheet") {
            shown.light.panels == 0
        } state: {
            "tint \(window.rootViewController?.view.tintAdjustmentMode.rawValue ?? -1), presented "
                + "\(String(describing: window.rootViewController?.presentedViewController))"
        }
        shown.sheet = false
        try await waitUntil("the sheet gone") { shown.light.panels == 1 }
        shown.light.checksCovers = true
        shown.cover = true
        try await waitUntil("under the cover") {
            shown.light.panels == 0
        } state: {
            "style \(window.rootViewController?.presentedViewController?.modalPresentationStyle.rawValue ?? -1), "
                + "in a window \(window.rootViewController?.view.window != nil)"
        }
        shown.cover = false
        try await waitUntil("the cover gone") { shown.light.panels == 1 }
    }

    /// In a scroll view that keeps every row (no lazy stack), a panel scrolled out of view is not counted.
    @Test func aPanelScrolledAwayIsNotCounted() async throws {
        let light = SilverLight()
        let window = try show(ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 2_400)
                Text(verbatim: "panel").padding(40).silverPanel()
            }
        }
        .environment(\.silverLight, light))
        defer { close(window) }
        let scroll = try await scrollView(in: window)
        try await Task.sleep(for: .milliseconds(300))
        #expect(light.panels == 0, "below the screen")
        scroll.setContentOffset(CGPoint(x: 0, y: scroll.contentSize.height - scroll.bounds.height), animated: false)
        try await waitUntil("scrolled to it") { light.panels == 1 }
        scroll.setContentOffset(.zero, animated: false)
        try await waitUntil("scrolled away") { light.panels == 0 }
    }

    // MARK: the app's conditions

    @Test(arguments: [
        ["-redesignLook"], ["-lookSampler"],
        ["-redesignLook", "-sampleData"], ["-lookSampler", "-sampleData"],
    ])
    func theBandCanMoveInEachRedesignLaunch(arguments: [String]) async throws {
        let sensor = TestSensor()
        let tilt = SilverTilt(sensor: sensor)
        let defaults = PhoneTest.defaults()
        defaults.set(SilverLightSetting.moves.rawValue, forKey: SilverLightSetting.key)
        let window = try show(Text(verbatim: "panel").padding(40).silverPanel()
            .followsSilverLight(lock: nil) { tilt }
            .environment(\.appLook, AresiumLaunchLook.identity(arguments: arguments).look)
            .environment(\.showsRedesign, AresiumLaunchLook.showsRedesign(arguments: arguments))
            .environment(\.scenePhase, .active)
            .environment(\._accessibilityReduceMotion, false)
            .defaultAppStorage(defaults))
        defer { close(window) }
        try await waitUntil("the sensor to start") { sensor.running }
        guard sensor.running else { return }
        try await lean(sensor)
        #expect(tilt.light.band > SilverSheen.still)
    }

    /// The new look's root tells the tilt the stored setting (read leniently), Reduce Motion, the scene's phase and the
    /// lock, and keeps telling it as they change.
    @Test func theAppsConditionsReachTheTilt() async throws {
        let tilt = SilverTilt(sensor: TestSensor())
        let defaults = PhoneTest.defaults()
        let conditions = Conditions()
        let lock = AppLock(storage: MemoryLockStorage(LockState(code: LockCodeHash.make("482913", rounds: 1_000))),
                           marker: nil, authenticator: SampleAuthenticator(available: false, answer: .success),
                           widget: nil, rounds: 1_000)
        #expect(lock.isLocked)
        let window = try show(ConditionsHost(conditions: conditions, lock: lock, tilt: tilt).defaultAppStorage(defaults))
        defer { close(window) }
        try await waitUntil("told") { tilt.phase == .active && tilt.locked }
        #expect(tilt.setting == .still && !tilt.reduceMotion)
        defaults.set("moves", forKey: SilverLightSetting.key)
        try await waitUntil("Moves") { tilt.setting == .moves }
        defaults.set("sparkles", forKey: SilverLightSetting.key)
        try await waitUntil("unknown: Still") { tilt.setting == .still }
        conditions.reduceMotion = true
        try await waitUntil("Reduce Motion") { tilt.reduceMotion }
        conditions.phase = .inactive
        try await waitUntil("inactive") { tilt.phase == .inactive }
        #expect(await lock.enterCode("482913") == .right)
        try await waitUntil("unlocked") { !tilt.locked }
    }

    /// Today's look has no silver panels: its root makes no tilt and gives no light.
    @Test func todaysLookMakesNoTilt() async throws {
        var made = false
        let light = LightReader()
        let window = try show(LightReaderView(reader: light)
            .followsSilverLight(lock: nil) {
                made = true
                return SilverTilt(sensor: TestSensor())
            }
            .environment(\.appLook, .empire))
        defer { close(window) }
        try await waitUntil("shown") { light.read }
        #expect(!made && light.light == nil)
    }

    // MARK: hosting

    @Observable final class Shown {
        var light: SilverLight
        var band: Double?
        var sheet = false
        var cover = false
        init(light: SilverLight) { self.light = light }
    }

    private struct PanelHost: View {
        @Bindable var shown: Shown

        var body: some View {
            Text(verbatim: "panel").padding(40).silverPanel(band: shown.band)
                .environment(\.silverLight, shown.light)
                .sheet(isPresented: $shown.sheet) { Text(verbatim: "sheet") }
                .fullScreenCover(isPresented: $shown.cover) { Text(verbatim: "cover") }
        }
    }

    @Observable final class Conditions {
        var phase = ScenePhase.active
        var reduceMotion = false
    }

    /// The new look's root with the scene's phase and Reduce Motion the test sets.
    private struct ConditionsHost: View {
        let conditions: Conditions
        let lock: AppLock
        let tilt: SilverTilt

        var body: some View {
            Color.clear
                .followsSilverLight(lock: lock) { tilt }
                .environment(\.appLook, AresiumLaunchLook.identity(arguments: ["-redesignLook"]).look)
                .environment(\.showsRedesign, AresiumLaunchLook.showsRedesign(arguments: ["-redesignLook"]))
                .environment(\.scenePhase, conditions.phase)
                .environment(\._accessibilityReduceMotion, conditions.reduceMotion)
        }
    }

    @Observable final class LightReader {
        var read = false
        var light: SilverLight?
    }

    private struct LightReaderView: View {
        let reader: LightReader
        @Environment(\.silverLight) private var light

        var body: some View {
            Color.clear.onAppear {
                reader.light = light
                reader.read = true
            }
        }
    }

    private func show(_ view: some View) throws -> UIWindow {
        let window = UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first))
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        return window
    }

    private func close(_ window: UIWindow) {
        window.rootViewController?.dismiss(animated: false)
        window.isHidden = true
        window.rootViewController = nil
    }

    private func scrollView(in window: UIWindow) async throws -> UIScrollView {
        func find(_ view: UIView) -> UIScrollView? {
            view as? UIScrollView ?? view.subviews.lazy.compactMap(find).first
        }
        var found: UIScrollView?
        try await waitUntil("the scroll view") {
            found = find(window)
            return (found?.contentSize.height ?? 0) > 2_000
        }
        return try #require(found)
    }

    private func waitUntil(_ what: String, _ condition: () -> Bool,
                           state: () -> String = { "" }) async throws {
        let start = ContinuousClock.now
        while !condition() {
            guard ContinuousClock.now - start < .seconds(5) else {
                Issue.record("timed out waiting for \(what) \(state())")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
