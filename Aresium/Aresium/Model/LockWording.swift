import Foundation

/// The lock screen's button for iOS's prompt: the key beside an own code, or the one button where Face ID is the whole
/// lock. It never promises a Face ID that iOS doesn't allow.
nonisolated enum LockUnlockButton: Equatable, Sendable {
    case faceID, touchID, opticID
    /// "Unlock" with an open lock: iOS asks for the iPhone's code.
    case plain

    /// The button to show, nil for none. With iOS's Face ID off, an own code is the only way in, so there is no key
    /// beside it; without one, the button opens the iPhone's code prompt.
    static func shown(faceID: Bool, hasCode: Bool, availability: LockAvailability) -> LockUnlockButton? {
        guard faceID else { return nil }
        if availability.isOffInIOS { return hasCode ? nil : .plain }
        return switch availability.biometry {
        case .faceID: .faceID
        case .touchID: .touchID
        case .opticID: .opticID
        case .none: .plain
        }
    }

    var symbol: String {
        switch self {
        case .faceID: "faceid"
        case .touchID: "touchid"
        case .opticID: "opticid"
        case .plain: "lock.open"
        }
    }

    func title(language: AppLanguage = .current) -> String {
        switch self {
        case .faceID: language.string("Unlock with Face ID")
        case .touchID: language.string("Unlock with Touch ID")
        case .opticID: language.string("Unlock with Optic ID")
        case .plain: language.string("Unlock")
        }
    }
}

/// The words of Settings → Lock.
nonisolated enum LockWording {
    /// iOS's switch stands in the way of the one here: it is on without effect, or, with an own code, can't be turned on
    /// (Face ID itself has to say yes then). Without a code it can: the iPhone's code answers.
    static func isOffInIOS(faceID: Bool, hasCode: Bool, availability: LockAvailability) -> Bool {
        availability.isOffInIOS && (faceID || hasCode)
    }

    /// The line under the Face ID switch: that iOS has it off, why it can't be turned on, or what else opens Aresium.
    static func faceIDLine(faceID: Bool, hasCode: Bool, availability: LockAvailability,
                           language: AppLanguage = .current) -> String {
        if isOffInIOS(faceID: faceID, hasCode: hasCode, availability: availability) { return language.string("Off in iOS") }
        if !faceID && !availability.canUseFaceID { return language.string("Needs an iPhone code") }
        return hasCode ? language.string("Or own code") : language.string("Or iPhone code")
    }
}
