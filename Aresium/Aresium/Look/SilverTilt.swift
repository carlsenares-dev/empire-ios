import CoreMotion
import SwiftUI

// The silver panels' light as a display setting: still (the default), or moving a little as the iPhone tilts, like a
// polished card catching the light. Device motion runs only while it can show: the setting says so, Reduce Motion is
// off, the app is active, a panel that follows the light is on screen and the iPhone has device motion. Otherwise it is
// stopped and every band is still, exactly where `SilverSheen.still` puts it.

// MARK: - The setting

/// Settings → Display → Light on the silver card.
nonisolated enum SilverLightSetting: String, CaseIterable, Sendable {
    case still
    case moves

    /// Its defaults key; a display choice, kept outside the export.
    static let key = "aresium.silverLight"
    static let standard = SilverLightSetting.still

    /// The choice stored under `key` in `defaults`; nothing stored, or anything unknown, is the default.
    static func stored(in defaults: UserDefaults) -> SilverLightSetting {
        defaults.string(forKey: key).flatMap(SilverLightSetting.init(rawValue:)) ?? standard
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

// MARK: - From tilt to the band's place

/// How the iPhone is tilted, as device motion gives it: gravity in the iPhone's own frame, `x` across the screen to the
/// right and `y` up the screen, each between −1 and 1.
nonisolated struct TiltReading: Equatable, Sendable {
    var x: Double
    var y: Double
}

/// From tilt readings to the band's place. A tilt away from the way the iPhone rests moves the band along the panel's
/// diagonal; it nears the ends of the travel as the tilt grows and never passes them. The way it rests follows the
/// readings slowly, so held still in any position the band glides back to its still place. Each reading moves the band
/// only part of the way, so it glides rather than jumps.
nonisolated struct SilverTiltFilter: Sendable {
    /// The tilt (change in gravity, across the screen less up it) that takes the band about three quarters of the way
    /// to an end of its travel: about 20° either way.
    static let tiltForReach = 0.35
    /// The share of the way to its new place the band moves with each reading: at 60 readings a second it settles in
    /// about a tenth of a second.
    static let smoothing = 0.15
    /// The share of the way to the tilt now that the resting position moves with each reading: about four seconds.
    static let settling = 0.004

    /// The band's place now.
    private(set) var place = SilverSheen.still
    /// The way the iPhone rests; the first reading until it has moved.
    private var rest: TiltReading?

    /// The band's place for a tilt away from rest: still at none, the travel's ends approached on either side.
    static func place(tilt: Double) -> Double {
        guard tilt.isFinite else { return SilverSheen.still }
        let half = (SilverSheen.travel.upperBound - SilverSheen.travel.lowerBound) / 2
        return SilverSheen.inTravel(SilverSheen.still + half * tanh(tilt / tiltForReach))
    }

    /// Takes a reading and gives the band's new place; a reading that is not a number changes nothing.
    mutating func take(_ reading: TiltReading) -> Double {
        guard reading.x.isFinite, reading.y.isFinite else { return place }
        let rest = rest ?? reading
        let tilt = (reading.x - rest.x) - (reading.y - rest.y)
        self.rest = TiltReading(x: rest.x + (reading.x - rest.x) * Self.settling,
                                y: rest.y + (reading.y - rest.y) * Self.settling)
        place = SilverSheen.inTravel(place + (Self.place(tilt: tilt) - place) * Self.smoothing)
        return place
    }
}

// MARK: - Where readings come from

/// Tilt readings: device motion on an iPhone; tests and DEBUG launches bring their own.
protocol TiltSensor: AnyObject {
    /// Whether this iPhone has device motion (the simulator has none).
    var isAvailable: Bool { get }
    /// Starts readings, handed over on the main actor.
    func start(_ take: @escaping @MainActor @Sendable (TiltReading) -> Void)
    func stop()
}

/// Device motion through Core Motion, which asks no permission: gravity 60 times a second, on the main queue.
final class DeviceTiltSensor: TiltSensor {
    private let manager = CMMotionManager()

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    func start(_ take: @escaping @MainActor @Sendable (TiltReading) -> Void) {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60
        manager.startDeviceMotionUpdates(to: .main) { motion, _ in
            guard let gravity = motion?.gravity else { return }
            let reading = TiltReading(x: gravity.x, y: gravity.y)
            MainActor.assumeIsolated { take(reading) }
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
    }
}

// MARK: - The app's tilt

/// Starts and stops the readings for the panels' light and moves the light with them. Readings run only while the
/// setting is Moves when you tilt, Reduce Motion is off, the app is active, a panel that follows the light is on screen
/// and the sensor has readings to give; when any of these ends they stop and the band is still again. One for the app
/// (`app`), with the app's one motion manager.
final class SilverTilt {
    let light: SilverLight
    private let sensor: any TiltSensor
    private var filter = SilverTiltFilter()
    /// Whether readings run now.
    private(set) var follows = false

    var setting = SilverLightSetting.standard { didSet { update() } }
    var reduceMotion = false { didSet { update() } }
    var active = false { didSet { update() } }

    init(sensor: any TiltSensor, light: SilverLight = SilverLight()) {
        self.sensor = sensor
        self.light = light
        light.panelsChanged = { [weak self] in self?.update() }
    }

    /// Whether the light should follow the tilt now.
    var shouldFollow: Bool {
        setting == .moves && !reduceMotion && active && light.panels > 0 && sensor.isAvailable
    }

    private func update() {
        if shouldFollow, !follows {
            follows = true
            filter = SilverTiltFilter()
            sensor.start { [weak self] reading in self?.take(reading) }
        } else if !shouldFollow, follows {
            follows = false
            sensor.stop()
            light.move(to: SilverSheen.still)
        }
    }

    private func take(_ reading: TiltReading) {
        guard follows else { return }
        light.move(to: filter.take(reading))
    }

    /// The app's: device motion; DEBUG `-silverBand start|end|<place>` holds every following band at the start or end of
    /// its travel or at a place (for screenshots), `-silverSweep` sways the light by itself (where there is no device
    /// motion, to see and measure a moving band).
    static let app: SilverTilt = {
        #if DEBUG
        if let value = LaunchArguments.value("-silverBand") {
            let place = switch value {
            case "start": SilverSheen.travel.lowerBound
            case "end": SilverSheen.travel.upperBound
            default: Double(value) ?? SilverSheen.still
            }
            return SilverTilt(sensor: NoTiltSensor(), light: SilverLight(band: place))
        }
        if LaunchArguments.current.contains("-silverSweep") { return SilverTilt(sensor: SweepTiltSensor()) }
        #endif
        return SilverTilt(sensor: DeviceTiltSensor())
    }()
}

extension View {
    /// The app's light for the silver panels below, kept told of the setting, Reduce Motion and whether the app is active.
    func followsSilverLight(_ tilt: SilverTilt = .app) -> some View {
        modifier(FollowsSilverLight(tilt: tilt))
    }
}

private struct FollowsSilverLight: ViewModifier {
    let tilt: SilverTilt
    @AppStorage(SilverLightSetting.key) private var setting = SilverLightSetting.standard
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .environment(\.silverLight, tilt.light)
            .onChange(of: setting, initial: true) { _, setting in tilt.setting = setting }
            .onChange(of: reduceMotion, initial: true) { _, reduced in tilt.reduceMotion = reduced }
            .onChange(of: phase, initial: true) { _, phase in tilt.active = phase == .active }
    }
}

#if DEBUG
/// A sensor without readings: the band stays where it was put.
final class NoTiltSensor: TiltSensor {
    var isAvailable: Bool { false }
    func start(_ take: @escaping @MainActor @Sendable (TiltReading) -> Void) {}
    func stop() {}
}

/// DEBUG `-silverSweep`: a tilt that sways slowly by itself, 60 readings a second.
final class SweepTiltSensor: TiltSensor {
    private var task: Task<Void, Never>?

    var isAvailable: Bool { true }

    func start(_ take: @escaping @MainActor @Sendable (TiltReading) -> Void) {
        task?.cancel()
        task = Task { @MainActor in
            let clock = ContinuousClock()
            let start = clock.now
            while !Task.isCancelled {
                let seconds = (clock.now - start) / .seconds(1)
                take(TiltReading(x: 0.3 * sin(seconds * 1.2), y: -0.6 + 0.15 * sin(seconds * 0.7)))
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
#endif
