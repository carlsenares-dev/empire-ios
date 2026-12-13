import Foundation


extension Match {
    /// The AI's warnings as the page's notes "To check" ("Floor not stated", "Rent may be cold rent"): each once, without
    /// empty ones, in the server's order.
    var checks: [String] {
        var seen = Set<String>()
        return warnings.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}

extension Listing {
    func previewLine(language: AppLanguage = .current) -> String? {
        guard descriptionPartial, !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return language.string("Only a preview. The whole text is on \(sourceName).")
    }
}

/// The buttons under a listing, the main one first: Open on the site (in the accent fill), and for a flat the
/// application text as the second, quiet one (it only gives the text to copy; Arestemis never sends it). A thing has no
/// application, a watched page's change and a price alarm open their page or shop.
enum ListingButton: Equatable, Hashable {
    /// "Open on ImmoScout24": a flat's or a thing's listing on its site.
    case openOnSite(String)
    /// A watched page's change: the page.
    case openPage
    /// A price monitor's alarm: the product in its shop.
    case openInShop
    /// A flat's application text, to copy into the site.
    case applicationText

    /// The buttons of a listing of this kind, the main one first; `site` is the server's name for the site.
    static func buttons(for kind: SearchKind, site: String) -> [ListingButton] {
        switch kind {
        case .flat: [.openOnSite(site), .applicationText]
        case .item: [.openOnSite(site)]
        case .watch: [.openPage]
        case .price: [.openInShop]
        }
    }

    /// The main button opens the listing; the application text is the quiet second one.
    var isMain: Bool { self != .applicationText }

    /// Whether it opens the listing's address.
    var opensListing: Bool { self != .applicationText }

    /// A small mark before the words, for the quiet button only.
    var symbol: String? { self == .applicationText ? "doc.text" : nil }

    func title(language: AppLanguage = .current) -> String {
        switch self {
        case .openOnSite(let site): language.string("Open on \(site)")
        case .openPage: language.string("Open page")
        case .openInShop: language.string("Open in shop")
        case .applicationText: language.string("Application text")
        }
    }
}

enum FavoriteStar: Equatable {
    case off, on

    /// Nil for a state that shows no star.
    init?(_ state: MatchState) {
        switch state {
        case .new: self = .off
        case .saved: self = .on
        case .applied, .dismissed: return nil
        }
    }

    var symbol: String { self == .on ? "star.fill" : "star" }

    /// The state a tap sets: a favorite, or new again (read stays read).
    var next: MatchState { self == .on ? .new : .saved }

    /// What VoiceOver says a tap does: "Favorite" / "Favorit", "Remove from favorites" / "Kein Favorit mehr".
    func action(language: AppLanguage = .current) -> String {
        self == .on ? language.string("Remove from favorites") : language.string("Favorite")
    }
}
