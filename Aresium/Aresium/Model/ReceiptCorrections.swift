import Foundation

/// A shop-name correction: the shop as read (normalised, `ShopNames.key`) and the name the person typed for it. Also
/// its shape in an export (schema 3).
nonisolated struct ShopNameCorrection: Codable, Equatable, Sendable {
    /// The shop as the engine read it, normalised.
    let read: String
    /// The name the person typed.
    let name: String
}

/// The rules for shop-name corrections, pure so tests pin them.
nonisolated enum ShopNames {
    /// The shop as read, normalised so the same print read again finds it: lower case, letters and digits only
    /// ("MUSTERMARKT  LINDE." → "mustermarktlinde"). Empty when nothing of it is a letter or digit.
    static func key(_ read: String) -> String {
        String(read.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// What saving a receipt means for the corrections.
    enum Change: Equatable {
        /// The person typed another name for this read shop: remember it.
        case remember(ShopNameCorrection)
        /// The person kept the name exactly as read: a correction for it (from before) is dropped.
        case forget(read: String)
    }

    /// `read`: the shop as the engine read it (nil when none was read); `saved`: the name the receipt is saved with
    /// (nil when the person left it empty). Nothing changes without a read name, or when the person emptied the field
    /// (that says nothing about the right name).
    static func change(read: String?, saved: String?) -> Change? {
        guard let read = read?.trimmingCharacters(in: .whitespacesAndNewlines), !read.isEmpty else { return nil }
        let key = key(read)
        guard !key.isEmpty else { return nil }
        guard let saved = saved?.trimmingCharacters(in: .whitespacesAndNewlines), !saved.isEmpty else { return nil }
        return saved == read ? .forget(read: key) : .remember(ShopNameCorrection(read: key, name: saved))
    }
}
