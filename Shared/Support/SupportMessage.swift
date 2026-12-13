import Foundation
import UIKit

enum SupportKind: String, CaseIterable, Identifiable, Sendable {
    case problem, idea, question, other

    var id: String { rawValue }

    /// The picker's words.
    var title: String {
        switch self {
        case .problem: String(localized: LocalizedStringResource("Problem", table: "Shared", locale: .appLanguage,
                                                                 comment: "Contact form: the kind of message"))
        case .idea: String(localized: LocalizedStringResource("Idea or wish", table: "Shared", locale: .appLanguage,
                                                              comment: "Contact form: the kind of message"))
        case .question: String(localized: LocalizedStringResource("Question", table: "Shared", locale: .appLanguage,
                                                                  comment: "Contact form: the kind of message"))
        case .other: String(localized: LocalizedStringResource("Something else", table: "Shared", locale: .appLanguage,
                                                               comment: "Contact form: the kind of message"))
        }
    }

    var symbol: String {
        switch self {
        case .problem: "exclamationmark.bubble"
        case .idea: "lightbulb"
        case .question: "questionmark.bubble"
        case .other: "ellipsis.bubble"
        }
    }

    /// The text box's placeholder: a short prompt that fits the kind.
    var placeholder: String {
        switch self {
        case .problem: String(localized: LocalizedStringResource("What happened, and what did you expect?",
                                                                 table: "Shared",
                                                                 locale: .appLanguage))
        case .idea: String(localized: LocalizedStringResource("What would make the app better for you?",
                                                              table: "Shared",
                                                              locale: .appLanguage))
        case .question: String(localized: LocalizedStringResource("What would you like to know?", table: "Shared",
                                                                  locale: .appLanguage))
        case .other: String(localized: LocalizedStringResource("What is it about?", table: "Shared",
                                                               locale: .appLanguage))
        }
    }
}

/// One message for "Contact & support", as the account server's `feedback` collection takes it
/// (`POST /api/collections/feedback/records`). Built only from a valid form: see `init`.
struct SupportMessage: Encodable, Equatable, Sendable {
    let user: String            // the account's id; the server accepts only the sender's own
    let app: String
    let kind: String
    let message: String
    let appVersion: String      // "1.0 (12)"
    let system: String          // "iOS 27.0 · iPhone"
    let language: String        // "en" or "de"

    enum CodingKeys: String, CodingKey {
        case user, app, kind, message, appVersion = "app_version", system, language
    }

    /// The server's limits. It counts characters as Unicode scalars, so an emoji may count as several.
    static let maxLength = 5000
    static let maxVersionLength = 40
    static let maxSystemLength = 80

    enum Invalid: Error, Equatable { case empty, tooLong, noAccount }

    /// The message as it is sent: without blank lines and spaces around it.
    static func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// How long the message is for the server's limit.
    static func length(_ text: String) -> Int { trimmed(text).unicodeScalars.count }

    /// - Parameters:
    ///   - token: the Empire login; the message names its account (`EmpireToken.accountID`), as the server requires.
    init(kind: SupportKind, text: String, token: String, app: EmpireAppIdentity, device: SupportDevice,
         language: AppLanguage = .current) throws(Invalid) {
        let message = Self.trimmed(text)
        guard !message.isEmpty else { throw .empty }
        guard message.unicodeScalars.count <= Self.maxLength else { throw .tooLong }
        guard let account = EmpireToken.accountID(token) else { throw .noAccount }
        user = account
        self.app = app.service
        self.kind = kind.rawValue
        self.message = message
        appVersion = String(device.appVersion.prefix(Self.maxVersionLength))
        system = String(device.system.prefix(Self.maxSystemLength))
        self.language = language.code
    }
}

struct ContactMessage: Encodable, Equatable, Sendable {
    let name: String
    let email: String
    let message: String
    let language: String
    let website: String

    static let maxLength = SupportMessage.maxLength
    static let maxNameLength = 100

    enum Invalid: Error, Equatable { case empty, tooLong, email, name }

    init(kind: SupportKind, text: String, email: String, name: String, app: EmpireAppIdentity, device: SupportDevice,
         language: AppLanguage = .current) throws(Invalid) {
        let written = SupportMessage.trimmed(text)
        guard !written.isEmpty else { throw .empty }
        let footer = Self.footer(kind: kind, app: app, device: device)
        guard written.unicodeScalars.count <= Self.maxTextLength(footer: footer) else { throw .tooLong }
        let email = AccountInput.trimmedEmail(email)
        guard AccountInput.looksLikeEmail(email) else { throw .email }
        let name = Self.sentName(name)
        guard !name.isEmpty else { throw .name }
        self.name = name
        self.email = email
        message = written + "\n\n" + footer
        self.language = language.code
        website = ""
    }

    /// The name as it is sent, "" when nothing is left of it: on one line (the server refuses control characters and
    /// line breaks in a name, so they become spaces), without spaces around it, and cut to the server's limit after
    /// the last whole character that fits.
    static func sentName(_ name: String) -> String {
        let oneLine = String(String.UnicodeScalarView(name.unicodeScalars.map { breaksLine($0) ? " " : $0 }))
        var kept = ""
        var scalars = 0
        for character in SupportMessage.trimmed(oneLine) {
            scalars += character.unicodeScalars.count
            guard scalars <= maxNameLength else { break }
            kept.append(character)
        }
        return SupportMessage.trimmed(kept)
    }

    /// What the server refuses in a name (accounts/pb_hooks/lib/contact.js `validate`): control characters, NEL and
    /// the line and paragraph separators.
    private static func breaksLine(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value < 0x20 || scalar.value == 0x7f || scalar.value == 0x85 || scalar.value == 0x2028
            || scalar.value == 0x2029
    }

    static func footer(kind: SupportKind, app: EmpireAppIdentity, device: SupportDevice) -> String {
        "— \(details(app: app, device: device)) · \(kind.englishName)"
    }

    static func details(app: EmpireAppIdentity, device: SupportDevice) -> String {
        "\(app.name) \(device.appVersion) · \(device.system)"
    }

    /// How long the written text may be, so that it and the footer stay within the server's limit.
    static func maxTextLength(footer: String) -> Int { maxLength - 2 - footer.unicodeScalars.count }
}

extension SupportKind {
    /// The topic as the `feedback` emails name it (accounts/pb_hooks/feedback.pb.js), for the contact message's footer.
    var englishName: String {
        switch self {
        case .problem: "Problem"
        case .idea: "Idea"
        case .question: "Question"
        case .other: "Other"
        }
    }
}

struct SupportDevice: Equatable, Sendable {
    let appVersion: String
    let system: String

    static var current: SupportDevice {
        SupportDevice(appVersion: appVersion(Bundle.main.infoDictionary),
                      system: system(name: UIDevice.current.systemName,
                                     version: ProcessInfo.processInfo.operatingSystemVersion,
                                     model: UIDevice.current.model))
    }

    /// "1.0 (12)": the marketing version and the build number.
    static func appVersion(_ info: [String: Any]?) -> String {
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        guard let build = info?["CFBundleVersion"] as? String, !build.isEmpty else { return version }
        return "\(version) (\(build))"
    }

    /// "iOS 27.0 · iPhone", or "iOS 27.0.1 · iPhone" with a bug-fix version.
    static func system(name: String, version: OperatingSystemVersion, model: String) -> String {
        var number = "\(version.majorVersion).\(version.minorVersion)"
        if version.patchVersion > 0 { number += ".\(version.patchVersion)" }
        return "\(name) \(number) · \(model)"
    }
}
