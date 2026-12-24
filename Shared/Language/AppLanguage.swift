import Foundation
import Synchronization

nonisolated enum AppLanguage: String, Sendable {
    case english = "en", german = "de"

    /// The language the app shows now: the one iOS started it in, until Settings → Language switches it (`show(_:)`).
    static var current: AppLanguage { scoped ?? shown.withLock { $0 } }

    /// The language iOS started this process in: the bundle's best match for the user's languages.
    static let launched = from(Bundle.main.preferredLocalizations)

    /// From now on the app's texts, formats and requests use this language. Called by `AppRoot`, which then
    /// builds every view again so nothing keeps a text of the old language, and by a widget following its app.
    static func show(_ language: AppLanguage) { shown.withLock { $0 = language } }

    /// Tests: the language `current` gives inside `AppLanguage.$scoped.withValue(.german) { … }`, for that code only
    /// (tests run side by side; `show` would change it for all of them). The apps never set it.
    @TaskLocal static var scoped: AppLanguage?

    /// Tests: the region `locale` reads instead of the phone's, as `scoped`. The apps never set it.
    @TaskLocal static var scopedRegion: Locale.Region?

    private static let shown = Mutex(launched)

    static func from(_ localizations: [String]) -> AppLanguage {
        localizations.first.map { $0.hasPrefix("de") ? .german : .english } ?? .english
    }

    /// How the language writes dates, times and numbers. English writes American dates where the phone's region is the
    /// United States ("November 20, 2026", "3:00 PM") and British ones in every other region; German is the same
    /// everywhere. Numbers are the same in both kinds of English. Read each time, never kept: the region can change
    /// while the app runs.
    var locale: Locale {
        guard self == .english, (Self.scopedRegion ?? Locale.current.region) == .unitedStates else { return currencyLocale }
        return Locale(identifier: "en_US")
    }

    /// For amounts with a currency's sign (`.currency(code:)`): the same in every region. The American locale alone
    /// would write "$5.00" and "¥5" where all others have "US$5.00" and "JP¥5".
    var currencyLocale: Locale { Locale(identifier: self == .german ? "de_DE" : "en_GB") }

    /// The request header's value: exactly "en" or "de".
    var code: String { rawValue }
}

extension String {
    /// `String(localized: "…")` in the language the app shows now (`AppLanguage.current`), numbers in its locale.
    /// Declared in the apps' own module with only the key, so every plain `String(localized: "…")` calls this one
    /// instead of Foundation's, which keeps the language iOS started the app in. Xcode still finds the key (it reads
    /// the `String.LocalizationValue`), but would not see a table or comment here: those calls name a
    /// `LocalizedStringResource` (see `AppLanguage`).
    nonisolated init(localized key: String.LocalizationValue) {
        self = AppLanguage.current.string(LocalizedStringResource(key))
    }
}

extension Locale {
    /// The locale of the language the app shows now (`AppLanguage.current.locale`); in a `LocalizedStringResource` it
    /// picks the language's strings: `String(localized: LocalizedStringResource("…", table: "Shared",
    /// locale: .appLanguage))`.
    nonisolated static var appLanguage: Locale { AppLanguage.current.locale }
}

extension URLRequest {
    /// The request with the app's language, unless the caller already chose one.
    nonisolated func withLanguage(_ language: AppLanguage = .current) -> URLRequest {
        guard value(forHTTPHeaderField: "Accept-Language") == nil else { return self }
        var request = self
        request.setValue(language.code, forHTTPHeaderField: "Accept-Language")
        return request
    }
}

extension AppLanguage {
    /// A string from the app's String Catalog in this language. Code that builds text outside SwiftUI takes the language
    /// as a parameter (default `.current`) and looks its words up here, so tests can ask for either language. A table:
    /// `language.string(LocalizedStringResource("…", table: "Shared"))`.
    nonisolated func string(_ key: LocalizedStringResource) -> String {
        var key = key
        key.locale = locale
        return String(localized: key)
    }
}
