import Foundation

nonisolated struct NameSearchResult: Identifiable, Equatable {
    let key: String
    let shownName: String
    var matchedName: String?
    let count: Int
    let moneyOut: Double
    let moneyIn: Double
    let newestDate: String
    /// The newest payment's category, as named by the dashboard.
    let categoryName: String
    /// Only payments in Own transfers or Savings & investing: the money is neither spent nor received.
    var notCounted = false
    var id: String { key }
}

extension NameSearchResult {
    /// A name as a result without a match yet; nil for a name without any payment.
    nonisolated init?(key: String, group: PaymentNameGroup) {
        let notCounted = group.rows.isEmpty
        let rows = notCounted ? group.notCounted : group.rows
        guard let newest = rows.first else { return nil }
        let amounts = notCounted ? group.notCountedAmounts : group.amounts
        self.init(key: key, shownName: newest.place, matchedName: nil, count: rows.count, moneyOut: amounts.moneyOut,
                  moneyIn: amounts.moneyIn, newestDate: newest.date, categoryName: newest.categoryName,
                  notCounted: notCounted)
    }
}

nonisolated enum NameSearch {
    static func results(for query: String, in groups: [String: PaymentNameGroup]) -> [NameSearchResult] {
        Index(groups: groups).results(for: query)
    }

    struct Matches {
        let rows: [NameSearchResult]
        let count: Int
        let total: ListTotal?

        init(_ all: [NameSearchResult]) {
            rows = Array(all.prefix(50))
            count = all.count
            total = NameSearch.total(all, shown: rows.count)
        }

        func limitLine(language: AppLanguage = .current) -> String? {
            count > rows.count ? language.string("\(rows.count) of \(count) names shown") : nil
        }
    }

    /// Fold once per dashboard; keystrokes only compare already folded names. No dependency on a store or a view.
    struct Index {
        private struct Name {
            let original: String
            let folded: String
            /// Everything in it a person can type (`NameSearch.typed`): emoji and punctuation too.
            let typed: String
            let words: [String]
            let letters: [[Character]]

            init(_ original: String) {
                self.original = original
                folded = NameSearch.fold(original)
                typed = NameSearch.typed(original)
                words = folded.split(separator: " ").map(String.init)
                letters = words.map(Array.init)
            }
        }

        private struct Entry {
            let result: NameSearchResult
            let names: [Name] // The shown name first, then the other spellings, newest first.
        }
        private let entries: [Entry]

        init(groups: [String: PaymentNameGroup]) {
            entries = groups.compactMap { key, group in
                guard let result = NameSearchResult(key: key, group: group) else { return nil }
                var seen = Set<String>()
                let spellings = [result.shownName] + (group.names ?? [])
                    + group.allRows.flatMap { [$0.place, $0.bankName].compactMap { $0 } }
                let names = spellings.compactMap { spelling -> Name? in
                    let name = Name(spelling)
                    guard !name.typed.isEmpty, seen.insert(name.typed).inserted else { return nil }
                    return name
                }
                return Entry(result: result, names: names)
            }
        }

        func results(for query: String) -> [NameSearchResult] { matches(for: query).rows }

        func matches(for query: String) -> Matches {
            let folded = NameSearch.fold(query)
            let typed = NameSearch.typed(query)
            guard !typed.isEmpty else { return Matches([]) }
            // Letters and digits match as words, with spelling slack; what else was typed (emoji, punctuation) matches
            // as typed, so a name of only emoji or punctuation is found too.
            let hasWords = !folded.isEmpty
            let asTyped = typed != folded
            let words = folded.split(separator: " ").map(String.init)
            let letters = words.map(Array.init)
            var hits: [(result: NameSearchResult, tier: Int, shown: Bool)] = []
            for entry in entries {
                var best: (tier: Int, shown: Bool, name: String)?
                for name in entry.names {
                    let tier: Int
                    if (hasWords && name.folded == folded) || (asTyped && name.typed == typed) { tier = 1 }
                    else if (hasWords && name.folded.hasPrefix(folded)) || (asTyped && name.typed.hasPrefix(typed)) { tier = 2 }
                    else if hasWords && (best?.tier ?? 6) > 3 && words.allSatisfy({ word in name.words.contains { $0.hasPrefix(word) } }) { tier = 3 }
                    else if (best?.tier ?? 6) > 4 && ((hasWords && words.allSatisfy({ name.folded.contains($0) }))
                        || (asTyped && name.typed.contains(typed))) { tier = 4 }
                    else if hasWords && best == nil && words.indices.allSatisfy({ index in
                        name.folded.contains(words[index]) || (letters[index].count >= 4 && name.letters.contains {
                            NameSearch.oneEdit(letters[index], $0)
                        })
                    }) { tier = 5 }
                    else { continue }
                    let shown = name.original == entry.result.shownName
                    if best == nil || tier < best!.tier || (tier == best!.tier && shown && !best!.shown) {
                        best = (tier, shown, name.original)
                    }
                    if tier == 1 && shown { break }
                }
                guard let best else { continue }
                var result = entry.result
                result.matchedName = best.shown ? nil : best.name
                hits.append((result, best.tier, best.shown))
            }
            hits.sort {
                if $0.tier != $1.tier { return $0.tier < $1.tier }
                if $0.shown != $1.shown { return $0.shown }
                if $0.result.count != $1.result.count { return $0.result.count > $1.result.count }
                if $0.result.newestDate != $1.result.newestDate { return $0.result.newestDate > $1.result.newestDate }
                return $0.result.key < $1.result.key
            }
            return Matches(hits.map(\.result))
        }
    }

    /// The same spelling and fuzzy matching rules, without the normal name search's 50-group cap. `wordStarts`: a word
    /// typed must start a word of the name, not only be somewhere in it.
    static func matches(_ query: String, names: [String], wordStarts: Bool = false) -> Bool {
        let folded = fold(query)
        let typed = Self.typed(query)
        guard !typed.isEmpty else { return false }
        let words = folded.split(separator: " ").map(String.init)
        let letters = words.map(Array.init)
        return names.contains { original in
            if typed != folded {
                let name = Self.typed(original)
                if wordStarts ? name.hasPrefix(typed) || name.contains(" " + typed) : name.contains(typed) { return true }
            }
            guard !folded.isEmpty else { return false }
            let name = fold(original)
            let nameWords = name.split(separator: " ")
            func has(_ word: String) -> Bool {
                wordStarts ? nameWords.contains { $0.hasPrefix(word) } : name.contains(word)
            }
            if words.allSatisfy(has) { return true }
            let nameLetters = nameWords.map { Array($0) }
            return words.indices.allSatisfy { index in
                has(words[index]) || (letters[index].count >= 4 && nameLetters.contains {
                    oneEdit(letters[index], $0)
                })
            }
        }
    }

    private static func fold(_ name: String) -> String {
        let folded = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "ß", with: "ss")
        // Format characters (zero-width ones, direction marks) are invisible and nobody types them: they go.
        return String(folded.unicodeScalars.compactMap { scalar -> Character? in
            if CharacterSet.alphanumerics.contains(scalar) { return Character(scalar) }
            return scalar.properties.generalCategory == .format ? nil : " "
        })
        .split(separator: " ").joined(separator: " ")
    }

    /// Everything a person can type, folded as `fold` folds letters: emoji, punctuation and symbols stay; each run of
    /// white space is one space; control and format characters (zero-width ones, direction marks, the joiner inside an
    /// emoji) and emoji variation selectors go, so "❤" finds "❤️".
    private static func typed(_ name: String) -> String {
        let folded = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "ß", with: "ss")
        var kept = String.UnicodeScalarView()
        for scalar in folded.unicodeScalars {
            if scalar.properties.isWhitespace { kept.append(" "); continue }
            switch scalar.properties.generalCategory {
            case .control, .format: continue
            default: if !scalar.properties.isVariationSelector { kept.append(scalar) }
            }
        }
        return String(kept).split(separator: " ").joined(separator: " ")
    }

    /// Levenshtein distance at most one, in linear time; a transposition is two edits.
    private static func oneEdit(_ query: [Character], _ word: [Character]) -> Bool {
        guard abs(query.count - word.count) <= 1 else { return false }
        var q = 0, w = 0, edits = 0
        while q < query.count && w < word.count {
            if query[q] == word[w] { q += 1; w += 1; continue }
            edits += 1
            if edits > 1 { return false }
            if query.count >= word.count { q += 1 }
            if word.count >= query.count { w += 1 }
        }
        return edits + (query.count - q) + (word.count - w) <= 1
    }
}

struct NameSearchCache {
    var revision = -1
    var index = NameSearch.Index(groups: [:])
}

extension DashboardStore {
    /// Phone mode only. The index is rebuilt on the first search after a new dashboard, then reused per keystroke.
    func searchNames(_ query: String) -> [NameSearchResult] {
        searchMatches(query).rows
    }

    func searchMatches(_ query: String) -> NameSearch.Matches {
        guard let groups = dashboard?.nameGroups else { return NameSearch.Matches([]) }
        if builtNameSearch.revision != revision {
            builtNameSearch = NameSearchCache(revision: revision, index: NameSearch.Index(groups: groups))
        }
        return builtNameSearch.index.matches(for: query)
    }
}
