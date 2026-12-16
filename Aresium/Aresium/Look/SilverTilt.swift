import CoreMotion
import Synchronization
import SwiftUI

// The silver panels' light as a display setting: still (the default), or moving a little as the iPhone tilts, like a
// polished card catching the light. Device motion runs only while it can show: the setting says so, Reduce Motion is
// off, the app is active and not locked, a panel that follows the light can be seen and the iPhone has device motion.
// Otherwise it is stopped and every band is still, exactly where `SilverSheen.still` puts it; a brief pause of the app
// (Control Centre, a Face ID prompt) only pauses it, and the band stays where it was.

// MARK: - The setting

/// Settings → Display → Light on the silver card.
nonisolated enum SilverLightSetting: String, CaseIterable, Sendable {
    case still
    case moves

    /// Its defaults key; a display choice, kept outside the export.
    static let key = "aresium.silverLight"
    static let standard = SilverLightSetting.still

    /// The choice a stored value says; nothing stored, or anything unknown, is the default.
    init(stored value: String?) {
        self = value.flatMap(SilverLightSetting.init(rawValue:)) ?? .standard
    }

    /// The choice stored under `key` in `defaults`.
    static func stored(in defaults: UserDefaults) -> SilverLightSetting {
        SilverLightSetting(stored: defaults.object(forKey: key) as? String)
    }

    /// Its name on Settings → Display and on its page, in the app's language.
    var name: String {
        switch self {
        case .still: String(localized: "Still")
        case .moves: String(localized: "Moves when you tilt")
        }
    }

    /// Its name as the value of Settings → Display's row: short, so the row's title keeps to one line.
    var shortName: String {
        switch self {
        case .still: String(localized: "Still")
        case .moves: String(localized: LocalizedStringResource("Moves", locale: .appLanguage,
                                                               comment: "The light on the silver card follows the tilt"))
        }
    }
}

/// The stored choice as views read and change it: kept up to date as `AppStorage` keeps a value (the defaults in the
/// environment), read as `SilverLightSetting(stored:)` reads it, written as its raw value.
@propertyWrapper
struct StoredSilverLight: DynamicProperty {
    @AppStorage(SilverLightSetting.key) private var value: String?

    init() {}

    var wrappedValue: SilverLightSetting {
        get { SilverLightSetting(stored: value) }
        nonmutating set { value = newValue.rawValue }
    }

    var projectedValue: Binding<SilverLightSetting> {
        Binding(get: { wrappedValue }, set: { wrappedValue = $0 })
    }
}

// MARK: - From tilt to the band's place

/// How the iPhone is tilted, as device motion gives it: gravity in the iPhone's own frame, `x` across the screen to the
/// right and `y` up the screen, each between −1 and 1, and when it was read (seconds on the system's clock).
nonisolated struct TiltReading: Equatable, Sendable {
    var x: Double
    var y: Double
    var time: TimeInterval
}

/// From tilt readings to the band's place. A tilt away from the way the iPhone rests moves the band along the panel's
/// diagonal; it nears the ends of the travel as the tilt grows and never passes them. The way it rests follows the
/// readings slowly, so held still in any position the band glides back to its still place. Both follow by the time
/// between readings, not by their count, so any reading rate gives the same motion.
nonisolated struct SilverTiltFilter: Sendable {
    /// The tilt (change in gravity, across the screen less up it) that takes the band about three quarters of the way
    /// to an end of its travel: about 20° either way.
    static let tiltForReach = 0.35
    /// The band's time constant: it covers about two thirds of the way to a new place in this time, so it glides
    /// rather than jumps (seconds).
    static let smoothing: TimeInterval = 0.1
    /// The resting position's time constant: held still, the band is back in about four seconds.
    static let settling: TimeInterval = 4
    /// The longest step a gap between two readings counts as, so the band never jumps after one.
    static let longestStep: TimeInterval = 0.1

    /// The band's place now.
    private(set) var place = SilverSheen.still
    /// The way the iPhone rests; the first reading until it has moved.
    private var rest: TiltReading?
    /// When the last reading was taken; nil at the start and after a pause.
    private var last: TimeInterval?

    /// The band's place for a tilt away from rest: still at none, the travel's ends approached on either side.
    static func place(tilt: Double) -> Double {
        guard tilt.isFinite else { return SilverSheen.still }
        let half = (SilverSheen.travel.upperBound - SilverSheen.travel.lowerBound) / 2
        return SilverSheen.inTravel(SilverSheen.still + half * tanh(tilt / tiltForReach))
    }

    /// Takes a reading and gives the band's new place; a reading that is not a number changes nothing, and the first
    /// one after the start or a pause only sets the time.
    mutating func take(_ reading: TiltReading) -> Double {
        guard reading.x.isFinite, reading.y.isFinite, reading.time.isFinite else { return place }
        let step = last.map { min(max(reading.time - $0, 0), Self.longestStep) } ?? 0
        last = reading.time
        let rest = rest ?? reading
        let tilt = (reading.x - rest.x) - (reading.y - rest.y)
        let settle = 1 - exp(-step / Self.settling)
        self.rest = TiltReading(x: rest.x + (reading.x - rest.x) * settle, y: rest.y + (reading.y - rest.y) * settle,
                                time: reading.time)
        place = SilverSheen.inTravel(place + (Self.place(tilt: tilt) - place) * (1 - exp(-step / Self.smoothing)))
        return place
    }

    /// After a pause: the band and the way the iPhone rests stay; the next reading starts a new step.
    mutating func resume() {
        last = nil
    }
}

/// One stretch of following, on the readings' own queue: the filter, and the place last handed to the main actor, so
/// only a move large enough to be drawn goes there. Kept through a pause, made new after a stop. Each start of the
/// sensor has its own number (`resume(start:)`): a reading of an earlier start, still on its way, is left out.
nonisolated final class TiltRun: Sendable {
    private struct State: Sendable {
        var filter = SilverTiltFilter()
        var handed = SilverSheen.still
        /// Paused: readings still on their way are left out.
        var paused = false
        /// The sensor's start whose readings count now.
        var start = 0
    }

    private let state = Mutex(State())

    /// Takes a reading of the sensor's `start`; the band's new place when it moved at least `SilverSheen.smallestMove`
    /// from the last one handed over, else nil (also while paused, and for a reading of an earlier start).
    func take(_ reading: TiltReading, start: Int) -> Double? {
        state.withLock { state in
            guard !state.paused, start == state.start else { return nil }
            let place = state.filter.take(reading)
            guard abs(place - state.handed) >= SilverSheen.smallestMove else { return nil }
            state.handed = place
            return place
        }
    }

    func pause() {
        state.withLock { $0.paused = true }
    }

    /// The sensor started again (`start`, its number), after a pause or for the first time: the band and the way the
    /// iPhone rests stay; the next reading starts a new step, and only readings of this start count.
    func resume(start: Int) {
        state.withLock { state in
            state.paused = false
            state.start = start
            state.filter.resume()
        }
    }
}

// MARK: - Where readings come from

/// Tilt readings: device motion on an iPhone; tests and DEBUG launches bring their own.
protocol TiltSensor: AnyObject {
    /// Whether this iPhone has device motion (the simulator has none).
    var isAvailable: Bool { get }
    /// Starts readings, handed over one at a time on a queue of the sensor's own, never the main one.
    func start(_ take: @escaping @Sendable (TiltReading) -> Void)
    func stop()
}

/// Device motion through Core Motion, which asks no permission: gravity 30 times a second, on a queue of its own. The
/// band follows with a tenth of a second's smoothing, so more readings would not make it move any smoother.
final class DeviceTiltSensor: TiltSensor {
    static let interval: TimeInterval = 1.0 / 30
    private let manager = CMMotionManager()
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "Aresium silver light"
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInteractive
        return queue
    }()

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    func start(_ take: @escaping @Sendable (TiltReading) -> Void) {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = Self.interval
        manager.startDeviceMotionUpdates(to: queue, withHandler: Self.handler(take))
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
    }

    /// Core Motion's handler, made outside the main actor so it runs on the readings' queue as it is.
    nonisolated private static func handler(_ take: @escaping @Sendable (TiltReading) -> Void) -> CMDeviceMotionHandler {
        { motion, _ in
            guard let motion else { return }
            take(TiltReading(x: motion.gravity.x, y: motion.gravity.y, time: motion.timestamp))
        }
    }
}

// MARK: - The app's tilt

/// Starts and stops the readings for the panels' light and moves the light with them. Readings run only while the
/// setting is Moves when you tilt, Reduce Motion is off, the app is active and not locked, a panel that follows the
/// light can be seen and the sensor has readings to give. When the app is only briefly inactive they pause and the band
/// stays; when anything else ends they stop and the band is still again. While the light could follow, the panels also
/// look now and then whether a cover hides them (`SilverLight.checksCovers`). One for the app (`app`); its sensor (the
/// app's one motion manager) is made the first time a panel can follow.
final class SilverTilt {
    let light: SilverLight
    /// Where the band is whenever it does not follow: the still place (DEBUG `-silverBand`: the place it holds).
    let rest: Double
    private let makeSensor: () -> any TiltSensor
    private var made: (any TiltSensor)?
    /// The stretch of following now; kept through a pause.
    private var run: TiltRun?
    /// How often the sensor was started: each start's readings and moves carry its number, so none from before a pause
    /// or a stop lands after it.
    private var starts = 0
    /// Whether readings run now.
    private(set) var follows = false

    var setting = SilverLightSetting.standard { didSet { update() } }
    var reduceMotion = false { didSet { update() } }
    var phase = ScenePhase.background { didSet { update() } }
    /// The app's lock covers the screen (a window of its own: the app stays active under it).
    var locked = false { didSet { update() } }

    init(sensor: @autoclosure @escaping () -> any TiltSensor, rest: Double = SilverSheen.still, light: SilverLight? = nil) {
        makeSensor = sensor
        self.rest = SilverSheen.inTravel(rest)
        let light = light ?? SilverLight(band: self.rest)
        self.light = light
        light.panelsChanged = { [weak self] in self?.update() }
    }

    private var sensor: any TiltSensor {
        if let made { return made }
        let sensor = makeSensor()
        made = sensor
        return sensor
    }

    /// Whether the light should follow the tilt now.
    var shouldFollow: Bool { phase == .active && couldFollow }

    /// Everything but the app being in front lets it follow (the sensor asked last, so it is made only then).
    private var couldFollow: Bool {
        setting == .moves && !reduceMotion && !locked && light.panels > 0 && sensor.isAvailable
    }

    private func update() {
        let checksCovers = phase == .active && setting == .moves && !reduceMotion && !locked
        if light.checksCovers != checksCovers { light.checksCovers = checksCovers }
        if shouldFollow {
            guard !follows else { return }
            follows = true
            starts += 1
            let run = run ?? TiltRun()
            run.resume(start: starts)
            self.run = run
            sensor.start(Self.readings(for: run, start: starts, to: self))
            return
        }
        if follows {
            follows = false
            sensor.stop()
        }
        if phase == .inactive, couldFollow {                // briefly inactive: paused, the band stays
            run?.pause()
            return
        }
        run = nil
        light.move(to: rest)
    }

    /// What the sensor calls with each reading of its start `start`, on its own queue: the run's filter there, the band's
    /// moves handed to the main actor.
    nonisolated private static func readings(for run: TiltRun, start: Int,
                                             to tilt: SilverTilt) -> @Sendable (TiltReading) -> Void {
        { [weak tilt] reading in
            guard let place = run.take(reading, start: start) else { return }
            Task { @MainActor [weak tilt] in tilt?.show(place, of: run, start: start) }
        }
    }

    /// A move of the band, unless the run it came from has stopped or paused since (a move of an earlier start).
    private func show(_ place: Double, of run: TiltRun, start: Int) {
        guard follows, run === self.run, start == starts else { return }
        light.move(to: place)
    }

    /// The app's, made the first time the new look asks for it: device motion; DEBUG `-silverBand start|end|<place>`
    /// holds every following band at the start or end of its travel or at a place (for screenshots), `-silverSweep`
    /// sways the light by itself (where there is no device motion, to see and measure a moving band).
    static let app: SilverTilt = {
        #if DEBUG
        if let value = LaunchArguments.value("-silverBand") {
            let place = switch value {
            case "start": SilverSheen.travel.lowerBound
            case "end": SilverSheen.travel.upperBound
            default: Double(value) ?? SilverSheen.still
            }
            return SilverTilt(sensor: NoTiltSensor(), rest: place)
        }
        if LaunchArguments.current.contains("-silverSweep") { return SilverTilt(sensor: SweepTiltSensor()) }
        #endif
        return SilverTilt(sensor: DeviceTiltSensor())
    }()
}

extension View {
    /// In the new look, the app's light for the silver panels below, kept told of the setting, Reduce Motion, the
    /// scene's phase and the app's lock. Today's look has no such panels: there no light and no tilt are made.
    func followsSilverLight(lock: AppLock?, tilt: @escaping () -> SilverTilt = { .app }) -> some View {
        modifier(FollowsSilverLight(lock: lock, tilt: tilt))
    }
}

private struct FollowsSilverLight: ViewModifier {
    let lock: AppLock?
    let tilt: () -> SilverTilt
    @Environment(\.showsRedesign) private var redesign

    @ViewBuilder func body(content: Content) -> some View {
        if redesign {
            content.modifier(TellsSilverTilt(tilt: tilt(), locked: lock?.isLocked ?? false))
        } else {
            content
        }
    }
}

private struct TellsSilverTilt: ViewModifier {
    let tilt: SilverTilt
    let locked: Bool
    @StoredSilverLight private var setting
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .environment(\.silverLight, tilt.light)
            .onChange(of: setting, initial: true) { _, setting in tilt.setting = setting }
            .onChange(of: reduceMotion, initial: true) { _, reduced in tilt.reduceMotion = reduced }
            .onChange(of: phase, initial: true) { _, phase in tilt.phase = phase }
            .onChange(of: locked, initial: true) { _, locked in tilt.locked = locked }
    }
}

#if DEBUG
/// A sensor without readings: the band stays where it was put.
final class NoTiltSensor: TiltSensor {
    var isAvailable: Bool { false }
    func start(_ take: @escaping @Sendable (TiltReading) -> Void) {}
    func stop() {}
}

/// DEBUG `-silverSweep`: a tilt that sways slowly by itself, as often as the device's readings and on a queue of its
/// own as they are.
final class SweepTiltSensor: TiltSensor {
    private var timer: DispatchSourceTimer?

    var isAvailable: Bool { true }

    func start(_ take: @escaping @Sendable (TiltReading) -> Void) {
        timer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "Aresium silver sweep"))
        timer.schedule(deadline: .now(), repeating: DeviceTiltSensor.interval)
        timer.setEventHandler(handler: Self.sway(take, from: ProcessInfo.processInfo.systemUptime))
        timer.resume()
        self.timer = timer
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    nonisolated private static func sway(_ take: @escaping @Sendable (TiltReading) -> Void,
                                         from start: TimeInterval) -> @Sendable () -> Void {
        {
            let now = ProcessInfo.processInfo.systemUptime
            let seconds = now - start
            take(TiltReading(x: 0.3 * sin(seconds * 1.2), y: -0.6 + 0.15 * sin(seconds * 0.7), time: now))
        }
    }
}
#endif
