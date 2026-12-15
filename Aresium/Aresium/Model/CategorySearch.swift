import Foundation

nonisolated enum CategorySearch {
    /// The change window shows the field from this many categories on; fewer are seen at a glance.
    static let leastInWindow = 12

    /// What was typed, without the spaces around it; empty: no search.
    static func typed(_ query: String) -> String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The typed text in the language's own quotation marks: “Beekeeping”, „Bienenzucht“.
    static func quoted(_ text: String, language: AppLanguage = .current) -> String {
        (language.locale.quotationBeginDelimiter ?? "“") + text + (language.locale.quotationEndDelimiter ?? "”")
    }

    static func matches(_ query: String, shown: String, id: String?, catalog: CategoryCatalog?) -> Bool {
        if NameSearch.matches(query, names: [shown]) { return true }
        guard let original = id.flatMap({ catalog?.category($0)?.name }) else { return false }
        return NameSearch.matches(query, names: [original.en, original.de], wordStarts: true)
    }

    static func prompt(language: AppLanguage = .current) -> String { language.string("Search categories") }

    static func noMatch(_ query: String, language: AppLanguage = .current) -> String {
        language.string("No category found for “\(typed(query))”.")
    }
}

/// A category the dashboard counts money in, on one side, found by a search.
struct CategoryMatch: Identifiable {
    let category: Category
    let side: DashboardSide
    /// Every month's total on that side.
    let total: Double
    var id: String { side.rawValue + ":" + category.name }
}

extension DashboardStore {
    /// The dashboard's categories with money on a side (every month's, as History lists them; expenses first, then
    /// income, each largest first) whose shown name, original name or name in the other language matches, as the
    /// pickers find them (`CategorySearch.matches`). Nothing while nothing is typed.
    func searchCategories(_ query: String, language: AppLanguage = .current) -> [CategoryMatch] {
        let typed = CategorySearch.typed(query)
        guard !typed.isEmpty else { return [] }
        let list = phone.flatMap { phone in
            phone.catalog.map { PhoneCategoryList(catalog: $0, chosen: phone.summary.chosen, language: language) }
        }
        return DashboardSide.allCases.flatMap { side in
            rows(side: side, scope: .overview).filter { row in
                CategorySearch.matches(typed, shown: CategoryName.shown(row.category.name, language: language),
                                       id: list?.id(named: row.category.name), catalog: list?.catalog)
            }.map { CategoryMatch(category: $0.category, side: side, total: $0.total) }
        }
    }
}
