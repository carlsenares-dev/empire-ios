import Foundation
import Observation

/// The state of the "Contact & support" form (`SupportSheet`): what is written, and how sending goes.
/// A signed-in sender uses account feedback. A contact sender can leave an email for replies.
/// In sample mode nothing is sent.
@MainActor @Observable
final class SupportForm {
    enum Sender { case login(EmpireSession), contact(EmpireAppIdentity) }
    enum Phase: Equatable { case writing, sending, sent, failed(SupportFailure) }

    var kind: SupportKind = .problem
    var text = ""
    /// Optional reply address and name for senders without a login.
    var email = ""
    var name = ""
    private(set) var phase: Phase = .writing

    @ObservationIgnored private let sender: Sender
    @ObservationIgnored private let sample: Bool
    @ObservationIgnored private let api: SupportAPI
    @ObservationIgnored private let device: () -> SupportDevice
    @ObservationIgnored private let language: AppLanguage
    @ObservationIgnored private let sampleDelay: Duration

    /// The text the form opened with (a place that opens it for one purpose starts it, "Suggest a shop: "); "" for an
    /// empty box.
    @ObservationIgnored let startText: String

    init(sender: Sender, sample: Bool = false, api: SupportAPI = SupportAPI(),
         device: @escaping () -> SupportDevice = { .current }, language: AppLanguage = .current,
         sampleDelay: Duration = .seconds(1.2), kind: SupportKind = .problem, text: String = "") {
        self.kind = kind
        self.text = text
        startText = text
        self.sender = sender
        self.sample = sample
        self.api = api
        self.device = device
        self.language = language
        self.sampleDelay = sampleDelay
    }

    var sendsWithoutLogin: Bool { if case .contact = sender { true } else { false } }

    /// The message's length against the server's limit (without a login, less the footer the message carries).
    var length: Int { SupportMessage.length(text) }
    var maxLength: Int {
        guard case .contact(let app) = sender else { return SupportMessage.maxLength }
        return ContactMessage.maxTextLength(footer: ContactMessage.footer(kind: kind, app: app, device: device()))
    }
    var isTooLong: Bool { length > maxLength }

    /// Something written beyond the starting text, within the limit and still to be sent.
    /// Any email entered is validated on Send (`SupportFailure.invalidEmail`).
    var canSend: Bool {
        guard (1...maxLength).contains(length), wroteSomething else { return false }
        return phase != .sending && phase != .sent
    }

    var sentDetails: String? {
        guard case .contact(let app) = sender else { return nil }
        let details = ContactMessage.details(app: app, device: device()).components(separatedBy: " · ")
        return (details + [language.name]).joined(separator: ", ")
    }

    var sentReplyLine: String {
        if sendsWithoutLogin, AccountInput.trimmedEmail(email).isEmpty {
            return language.string(LocalizedStringResource("Without an email there's no reply.", table: "Shared"))
        }
        return language.string(LocalizedStringResource("If it needs an answer, it comes by email.", table: "Shared"))
    }

    /// Closing would lose what was written (the form asks first); the text it opened with alone is not.
    var hasUnsentText: Bool { phase != .sent && !SupportMessage.trimmed(text).isEmpty && wroteSomething }

    /// The form opened with its text started (the text box then has the keyboard).
    var startsWithText: Bool { !startText.isEmpty }

    /// Something beyond the text the form opened with.
    private var wroteSomething: Bool { SupportMessage.trimmed(text) != SupportMessage.trimmed(startText) }

    var failure: SupportFailure? { if case .failed(let failure) = phase { failure } else { nil } }

    func send() async {
        guard canSend else { return }
        phase = .sending
        do {
            if sample {
                try await Task.sleep(for: sampleDelay)
            } else {
                try await sendToServer()
            }
            phase = .sent
        } catch {
            phase = .failed(SupportFailure(error))
        }
    }

    #if DEBUG
    /// Screenshots only (`SupportSheet`'s launch arguments): show a state without sending.
    func debugPhase(_ phase: Phase) { self.phase = phase }
    #endif

    private func sendToServer() async throws {
        switch sender {
        case .contact(let app):
            let message: ContactMessage
            do {
                message = try ContactMessage(kind: kind, text: text, email: email, name: name, app: app,
                                             device: device(), language: language)
            } catch .email {
                throw SupportFailure.invalidEmail
            } catch {
                throw SupportFailure.other
            }
            try await api.sendContact(message)
        case .login(let session):
            guard let token = session.token else { throw SupportFailure.loggedOut }
            let generation = session.generation
            let message: SupportMessage
            do {
                message = try SupportMessage(kind: kind, text: text, token: token, app: session.app, device: device(),
                                             language: language)
            } catch {
                throw SupportFailure.other
            }
            do {
                try await api.send(message, token: token)
            } catch HTTPError.unauthorized {
                session.handleAuthFailure(HTTPError.unauthorized, generation: generation, token: token)
                throw HTTPError.unauthorized
            }
        }
    }
}
