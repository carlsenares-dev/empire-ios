import Foundation

enum SearchWords {
    static let maxCount = 5
    static let lengths = 2...100

    /// What makes two words the same to the server: case, accents, width and runs of spaces do not count ("Lunèro
    /// Windrad" = "lunero  WINDRAD"), as its `casefold` of the NFKD form without combining marks.
    static func key(_ word: String) -> String {
        word.decomposedStringWithCompatibilityMapping
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The word among `words` that `word` repeats, as it is written there; nil when it is new.
    static func repeated(_ word: String, in words: [String]) -> String? {
        let key = key(word)
        return words.first { Self.key($0) == key }
    }

    static func title(_ words: [String]) -> String? {
        guard let first = words.first else { return nil }
        return words.count > 1 ? "\(first) + \(words.count - 1)" : first
    }


    static var refusalFields: Set<String> {
        Set(["search.query", "search.more_queries"] + (0..<(maxCount - 1)).map { "search.more_queries[\($0)]" })
    }

    static func isWordsField(_ field: String?) -> Bool {
        guard let field else { return false }
        return field == "search.query" || field == "search.more_queries" || wordIndex(field: field) != nil
    }

    static func wordIndex(field: String) -> Int? {
        if field == "search.query" { return 0 }
        let prefix = "search.more_queries[", suffix = "]"
        guard field.hasPrefix(prefix), field.hasSuffix(suffix) else { return nil }
        let number = field.dropFirst(prefix.count).dropLast(suffix.count)
        guard !number.isEmpty, number.allSatisfy({ $0.isASCII && $0.isNumber }), let index = Int(number) else { return nil }
        return index + 1
    }

    static func refusalLine(_ message: String, field: String, words: [String], language: AppLanguage = .current) -> String {
        guard let index = wordIndex(field: field), words.indices.contains(index) else { return message }
        let word = words[index]
        return (language == .german ? "„\(word)“" : "“\(word)”") + ": " + message
    }
}
