import LocalAuthentication
import SwiftUI
import Testing
import UIKit
@testable import Aresium

/// iOS doesn't let Aresium use Face ID (switched off in iOS's settings): what the lock knows of it, what Settings → Lock
/// says, what the lock screen offers, and that the same things open it as before.
@MainActor
@Suite(.serialized)
struct LockFaceIDOffTests {
    /// What iOS can answer about Face ID on an iPhone that has a code.
    enum Phone: CaseIterable {
        case allowed, offInIOS, notEnrolled, lockedOut, noBiometry

        func availability(_ kind: Biometry = .faceID) -> LockAvailability {
            switch self {
            case .allowed: LockAvailability(biometry: kind, biometryError: nil, canUseFaceID: true)
            case .offInIOS: LockAvailability(biometry: kind, biometryError: .biometryNotAvailable, canUseFaceID: true)
            case .notEnrolled: LockAvailability(biometry: kind, biometryError: .biometryNotEnrolled, canUseFaceID: true)
            case .lockedOut: LockAvailability(biometry: kind, biometryError: .biometryLockout, canUseFaceID: true)
            case .noBiometry: LockAvailability(biometry: .none, biometryError: .biometryNotAvailable, canUseFaceID: true)
            }
        }
    }

    // MARK: what iOS answers

    @Test(arguments: [Biometry.faceID, .touchID, .opticID])
    func onlyNotAvailableOnAPhoneThatHasItIsOffInIOS(kind: Biometry) {
        #expect(Phone.offInIOS.availability(kind).isOffInIOS)
        for phone in Phone.allCases where phone != .offInIOS {
            #expect(!phone.availability(kind).isOffInIOS, "\(phone)")
        }
        // No code on the iPhone: Face ID can't be used either, but that isn't iOS's switch for Aresium.
        let noCode = LockAvailability(biometry: kind, biometryError: .passcodeNotSet, canUseFaceID: false)
        #expect(!noCode.isOffInIOS && !noCode.canUseFaceID)
        // The kind and whether the switch can be turned on are passed on as iOS gave them.
        #expect(Phone.offInIOS.availability(kind).biometry == kind && Phone.offInIOS.availability(kind).canUseFaceID)
    }

    // MARK: Settings → Lock

    @Test func theLineSaysOffInIOSWhereItStandsInTheWay() {
        func line(_ phone: Phone, on: Bool = true, code: Bool = false, _ language: AppLanguage = .english) -> String {
            LockWording.faceIDLine(faceID: on, hasCode: code, availability: phone.availability(), language: language)
        }
        for code in [false, true] {
            #expect(line(.offInIOS, code: code) == "Off in iOS")
            #expect(line(.offInIOS, code: code, .german) == "In iOS aus")
        }
        for phone in Phone.allCases {
            if phone != .offInIOS {
                #expect(line(phone) == "Or iPhone code" && line(phone, code: true) == "Or own code", "\(phone)")
                #expect(line(phone, .german) == "Oder iPhone-Code" && line(phone, code: true, .german) == "Oder eigener Code",
                        "\(phone)")
            }
            // The switch off: without a code the iPhone's code turns it on whatever iOS says; with one only Face ID can.
            #expect(line(phone, on: false) == "Or iPhone code", "\(phone), the switch off")
            #expect(line(phone, on: false, code: true) == (phone == .offInIOS ? "Off in iOS" : "Or own code"),
                    "\(phone), the switch off, with a code")
        }
        let noCode = LockAvailability(biometry: .faceID, biometryError: .passcodeNotSet, canUseFaceID: false)
        #expect(LockWording.faceIDLine(faceID: false, hasCode: false, availability: noCode, language: .english)
                == "Needs an iPhone code")
        #expect(LockWording.faceIDLine(faceID: false, hasCode: false, availability: noCode, language: .german)
                == "Braucht einen iPhone-Code")
    }

    @Test func settingsLeadsToIOSSettingsUntilIOSAllowsIt() async throws {
        let iPhone = Authenticator(Phone.offInIOS.availability())
        let lock = lock(LockState(faceID: true), iPhone)
        var opened: [URL] = []
        let shown = try Shown(NavigationStack { LockSettingsSection(lock: lock) }
            .environment(\.openURL, OpenURLAction { opened.append($0); return .handled }))
        defer { shown.close() }
        try await shown.wait("the line and the way there") {
            shown.control("Off in iOS") != nil && shown.control("Allow in iOS Settings") != nil
        }
        _ = shown.control("Allow in iOS Settings")?.accessibilityActivate()
        try await shown.wait("iOS's settings") { !opened.isEmpty }
        #expect(opened.map(\.absoluteString) == [UIApplication.openSettingsURLString])
        #expect(lock.faceID, "the switch keeps what was chosen")

        // Allowed there, back in the app.
        iPhone.value = Phone.allowed.availability()
        lock.becameActive()
        try await shown.wait("the usual line") {
            shown.control("Or iPhone code") != nil && shown.control("Off in iOS") == nil
                && shown.control("Allow in iOS Settings") == nil
        }
    }

    /// With an own code only Face ID itself can turn the switch on, so it stays off, and the way to iOS's settings shows.
    @Test func withACodeTheSwitchThatStaysOffSaysWhy() async throws {
        let iPhone = Authenticator(Phone.offInIOS.availability(), answer: .unavailable(noIPhoneCode: false))
        let lock = lock(LockTest.coded(faceID: false), iPhone)
        await lock.refreshAvailability()
        #expect(await !lock.setFaceID(true) && !lock.faceID)
        #expect(iPhone.asked == [.biometrics])
        let shown = try Shown(NavigationStack { LockSettingsSection(lock: lock) })
        defer { shown.close() }
        try await shown.wait("the line and the way there") {
            shown.control("Off in iOS") != nil && shown.control("Allow in iOS Settings") != nil
        }

        // Without a code the iPhone's code turns it on, so nothing stands in the way before.
        let open = self.lock(LockState(), Authenticator(Phone.offInIOS.availability(), answer: .success))
        await open.refreshAvailability()
        #expect(!open.isFaceIDOffInIOS)
        #expect(await open.setFaceID(true) && open.isFaceIDOffInIOS)
    }

    // MARK: the lock screen

    @Test func theLockScreenPromisesNoFaceIDThatIOSDoesNotAllow() {
        func button(_ phone: Phone, _ kind: Biometry = .faceID, on: Bool = true, code: Bool) -> LockUnlockButton? {
            .shown(faceID: on, hasCode: code, availability: phone.availability(kind))
        }
        let kinds: [(Biometry, LockUnlockButton)] = [(.faceID, .faceID), (.touchID, .touchID), (.opticID, .opticID)]
        for (kind, named) in kinds {
            #expect(button(.offInIOS, kind, code: true) == nil, "\(kind): no key that does nothing")
            #expect(button(.offInIOS, kind, code: false) == .plain, "\(kind): the iPhone's code still opens it")
            for phone in [Phone.allowed, .notEnrolled, .lockedOut] {
                #expect(button(phone, kind, code: true) == named && button(phone, kind, code: false) == named, "\(kind), \(phone)")
            }
        }
        #expect(button(.noBiometry, code: true) == .plain && button(.noBiometry, code: false) == .plain)
        for phone in Phone.allCases { #expect(button(phone, on: false, code: true) == nil, "\(phone), Face ID off here") }
    }

    @Test func theButtonsWordsAndMarks() {
        let expected: [(LockUnlockButton, String, String, String)] = [
            (.faceID, "faceid", "Unlock with Face ID", "Mit Face ID entsperren"),
            (.touchID, "touchid", "Unlock with Touch ID", "Mit Touch ID entsperren"),
            (.opticID, "opticid", "Unlock with Optic ID", "Mit Optic ID entsperren"),
            (.plain, "lock.open", "Unlock", "Entsperren"),
        ]
        for (button, symbol, english, german) in expected {
            #expect(button.symbol == symbol && UIImage(systemName: symbol) != nil)
            #expect(button.title(language: .english) == english && button.title(language: .german) == german)
        }
    }

    @Test func theLockScreenFollowsIOS() async throws {
        // With an own code: the key beside it goes and comes back.
        let iPhone = Authenticator(Phone.allowed.availability())
        let coded = lock(LockTest.coded(faceID: true), iPhone)
        let codeScreen = try Shown(LockScreen(lock: coded) {})
        defer { codeScreen.close() }
        try await codeScreen.wait("the Face ID key") { codeScreen.control("Unlock with Face ID") != nil }
        iPhone.value = Phone.offInIOS.availability()
        await coded.refreshAvailability()
        try await codeScreen.wait("no key") { codeScreen.control("Unlock") == nil && codeScreen.control("5") != nil }

        // Face ID alone: a plain button that still asks iOS, which takes the iPhone's code.
        let alone = lock(LockState(faceID: true), Authenticator(Phone.offInIOS.availability(), answer: .success))
        let buttonScreen = try Shown(LockScreen(lock: alone) {})
        defer { buttonScreen.close() }
        await alone.refreshAvailability()
        try await buttonScreen.wait("the plain button") {
            buttonScreen.control("Unlock")?.accessibilityLabel == "Unlock"
        }
        _ = buttonScreen.control("Unlock")?.accessibilityActivate()
        try await buttonScreen.wait("Aresium to open") { !alone.isLocked }
    }

    // MARK: what opens the lock stays the same

    @Test func whatOpensTheLockDoesNotDependOnIt() async {
        for phone in [Phone.allowed, .offInIOS] {
            // Face ID alone: iOS is asked with the iPhone's code as fallback, and its yes opens.
            let first = Authenticator(phone.availability(), answer: .success)
            let alone = lock(LockState(faceID: true), first)
            await alone.refreshAvailability()
            await alone.unlockWithBiometrics()
            #expect(first.asked == [.biometricsOrIPhoneCode] && !alone.isLocked, "\(phone)")

            // With an own code: only Face ID or that code; iOS's "not possible" opens nothing.
            let second = Authenticator(phone.availability(), answer: .unavailable(noIPhoneCode: false))
            let coded = lock(LockTest.coded(faceID: true), second)
            await coded.refreshAvailability()
            await coded.unlockWithBiometrics()
            #expect(second.asked == [.biometrics] && coded.isLocked && coded.knowledge == .on, "\(phone)")
            #expect(await coded.enterCode("654321") == .wrong)
            #expect(coded.isLocked && coded.wrong.count == 1, "\(phone)")
            #expect(await coded.enterCode(LockTest.code) == .right)
            #expect(!coded.isLocked, "\(phone)")
        }
    }

    // MARK: the sample

    @Test func theSampleSwitchTurnsItOffInIOS() async {
        let arguments = ["-samplePhone", "-sampleLock", "faceID"]
        let usual = AppLock.forLaunch(arguments: arguments)
        await usual.refreshAvailability()
        #expect(!usual.isFaceIDOffInIOS && usual.unlockButton == .faceID)
        let off = AppLock.forLaunch(arguments: arguments + ["-sampleFaceIDOff"])
        await off.refreshAvailability()
        #expect(off.isFaceIDOffInIOS && off.unlockButton == .plain)
    }

    // MARK: helpers

    private func lock(_ state: LockState, _ authenticator: Authenticator) -> AppLock {
        LockTest.lock(MemoryLockStorage(state), authenticator: authenticator)
    }

    /// An iPhone whose iOS settings the test changes, keeping what Aresium asked it.
    @MainActor private final class Authenticator: LockAuthenticator {
        var value: LockAvailability
        private let answer: LockAuthResult
        private(set) var asked: [LockPolicy] = []
        var biometry: Biometry { value.biometry }

        init(_ value: LockAvailability, answer: LockAuthResult = .cancelled) {
            self.value = value
            self.answer = answer
        }

        func canEvaluate(_ policy: LockPolicy) -> Bool { value.canUseFaceID }
        func availability() async -> LockAvailability { value }
        func authenticate(_ policy: LockPolicy, reason: String) async -> LockAuthResult {
            asked.append(policy)
            return answer
        }
    }

    /// A view alone in a window, its controls found by what they are called, as VoiceOver finds them.
    @MainActor private final class Shown {
        private let window: UIWindow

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

        /// The control called that, or with that in its name.
        func control(_ name: String) -> NSObject? {
            var parts: [NSObject] = []
            func collect(_ node: NSObject) {
                if node.isAccessibilityElement { parts.append(node) }
                ((node.accessibilityElements as? [NSObject]) ?? (node as? UIView)?.subviews ?? []).forEach(collect)
            }
            window.rootViewController.map { collect($0.view) }
            return parts.first { $0.accessibilityLabel == name } ?? parts.first { $0.accessibilityLabel?.contains(name) == true }
        }

        func wait(_ what: String, _ condition: () -> Bool) async throws {
            let start = ContinuousClock.now
            while !condition() {
                try #require(ContinuousClock.now - start < .seconds(ShownApp.patience), "waited for \(what)")
                try await Task.sleep(for: .milliseconds(4))
            }
        }
    }
}
