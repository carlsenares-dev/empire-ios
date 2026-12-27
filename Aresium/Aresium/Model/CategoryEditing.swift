import Foundation

/// The result of typing a category name, shared by Settings and all three choosing windows.
nonisolated struct CategoryUse: Equatable, Sendable {
    enum Outcome: Equatable, Sendable { case made, existing, offered, ticked }
    let id: String
    let outcome: Outcome
    let alsoOffered: CategorySide?

    func message(name: String, language: AppLanguage = .current) -> String? {
        switch outcome {
        case .made: return nil
        case .existing: return language.string("\(name) is already in your list.")
        case .offered:
            return alsoOffered == .income ? language.string("\(name) is now offered for money in too.")
                                         : language.string("\(name) is now offered for money out too.")
        case .ticked:
            let line = language.string("\(name) is ticked.")
            guard let alsoOffered else { return line }
            return line + " " + (alsoOffered == .income ? language.string("Also for money in.")
                                                       : language.string("Also for money out."))
        }
    }
}

/// A row's delete/remove confirmation. The payment count includes manual choices, as unchoose resets those too.
nonisolated struct CategoryRemoval: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let count: Int
    /// The payments that have it only as an extra category.
    let extraCount: Int
    var hasJoinedReceipts = false
    let questionID = UUID()

    static func deletionLine(language: AppLanguage = .current) -> String {
        language.string("This deletes the category and what Aresium learned for it.")
    }
    var isCustom: Bool { ChosenCategory.isCustom(id) }

    /// What happens to the payments that have it only as an extra category; nil without any.
    static func extraLine(_ count: Int, language: AppLanguage = .current) -> String? {
        count > 0 ? language.string("\(count) payments are also in it and keep only their other categories.") : nil
    }

    func action(language: AppLanguage = .current) -> String {
        isCustom ? language.string("Delete") : language.string("Remove")
    }
    func title(language: AppLanguage = .current) -> String {
        isCustom ? language.string("Delete \(name)?") : language.string("Remove \(name)?")
    }
    func message(language: AppLanguage = .current) -> String {
        [isCustom ? Self.deletionLine(language: language) : nil,
         isCustom && hasJoinedReceipts ? language.string("Receipts joined to payments lose this category too.") : nil,
         count > 0 ? language.string("Its \(count) payments are sorted again. Those Aresium can’t sort go to Not sorted.") : nil,
         Self.extraLine(extraCount, language: language),
         isCustom ? nil : language.string("You can tick it again any time.")].compactMap(\.self).joined(separator: " ")
    }
}
