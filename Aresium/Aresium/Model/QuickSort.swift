import Foundation

/// One card: one name's Not sorted payments in one direction, over every month. A name's money in and money out are two
/// cards (a refund and a purchase at the same shop are different questions). A payment that names only a payment service
/// ("Klarna", "PayPal" without a seller) is a card of its own, since any shop can be behind it.
nonisolated struct QuickSortGroup: Identifiable, Equatable, Sendable {
    /// The name's group key (`Transaction.nameKey`) with the direction; for a payment on its own, its id with them.
    let id: String
    let nameKey: String
    let side: CategorySide
    /// The newest payment: its shown name is the card's title.
    let newest: Transaction
    let count: Int
    /// The payments' money, positive, in integer cents (as the lists add up).
    let cents: Int
    /// The first and the last payment's day (`YYYY-MM-DD`).
    let first: String
    let last: String
    /// Up to three of the payments' texts (Verwendungszweck), newest first: none repeated, none that only repeats the
    /// name.
    let examples: [String]
    let ids: Set<String>
    /// Whether sorting the card is remembered for its name: at least one of its payments teaches it.
    let teachesName: Bool
    /// One payment that names only a payment service: sorted alone, nothing is remembered.
    var isAlone: Bool { newest.namesOnlyService == true }

    var name: String { newest.place }
    /// One per name and direction, however many cards it has.
    var nameID: String { QuickSort.id(nameKey: nameKey, side: side) }
    /// Positive euros.
    var total: Double { Double(cents) / 100 }
    var signedTotal: Double { side == .income ? total : -total }

    static func == (lhs: QuickSortGroup, rhs: QuickSortGroup) -> Bool {
        lhs.id == rhs.id && lhs.ids == rhs.ids && lhs.cents == rhs.cents && lhs.examples == rhs.examples
            && lhs.name == rhs.name && lhs.teachesName == rhs.teachesName && lhs.first == rhs.first && lhs.last == rhs.last
    }
}

/// What a card's choice is made for: its payments still to sort, each with its money, its day and its name, and the names of
/// those left unsorted that go along. While this stays the same, the choice counts (`QuickSort.basis`).
nonisolated struct QuickSortBasis: Equatable, Sendable {
    /// A payment's name as the person gave it, else as its bank line has it.
    struct Name: Equatable, Sendable {
        let text: String
        let isOwn: Bool

        init(_ row: Transaction) {
            isOwn = row.isOwnName == true
            text = isOwn ? row.place : row.bankName ?? row.place
        }
    }
    struct Payment: Equatable, Sendable {
        let cents: Int
        let day: String
        let name: Name
    }
    let payments: [String: Payment]
    let left: [String: Name]
}

nonisolated enum QuickSort {
    /// A payment the cards go through: Not sorted, in the home currency, no cash a receipt accounts for, and not one the
    /// person left unsorted.
    static func isToSort(_ row: Transaction) -> Bool { isUnsorted(row) && row.leftUnsorted != true }

    private static func isUnsorted(_ row: Transaction) -> Bool {
        row.categoryName == CategoryName.uncategorised && row.coveredBy == nil && !row.isForeignCurrency
    }

    /// `ids`: only of these payments.
    static func groups(in dashboard: Dashboard, of ids: Set<String>? = nil) -> [QuickSortGroup] {
        var grouped: [String: [(offset: Int, row: Transaction)]] = [:]
        for (offset, row) in dashboard.transactions.enumerated() where ids?.contains(row.id) != false && isToSort(row) {
            guard let key = row.nameKey else { continue }
            let id = id(nameKey: key, side: CategorySide(amount: row.amount))
            grouped[row.namesOnlyService == true ? id + "\u{1F}" + row.id : id, default: []].append((offset, row))
        }
        return grouped.map { id, entries in
            // Newest first; on one day the dashboard's later row first, as a name's page lists them.
            let rows = entries.sorted { $0.row.date == $1.row.date ? $0.offset > $1.offset : $0.row.date > $1.row.date }
                .map(\.row)
            let newest = rows[0]
            let cents = rows.reduce(0) { $0 + Int((abs($1.countedAmount) * 100).rounded()) }
            return QuickSortGroup(id: id, nameKey: newest.nameKey ?? "", side: CategorySide(amount: newest.amount),
                                  newest: newest, count: rows.count, cents: cents, first: rows[rows.count - 1].date,
                                  last: newest.date, examples: examples(rows, name: newest.place),
                                  ids: Set(rows.map(\.id)),
                                  teachesName: rows.contains { !dashboard.teachesNothingIds.contains($0.id) })
        }
        .sorted(by: ranked)
    }

    /// Biggest first: more payments, then more money, then the newer last payment, then the key.
    static func ranked(_ first: QuickSortGroup, _ second: QuickSortGroup) -> Bool {
        if first.count != second.count { return first.count > second.count }
        if first.cents != second.cents { return first.cents > second.cents }
        if first.last != second.last { return first.last > second.last }
        return first.id < second.id
    }

    static func id(nameKey: String, side: CategorySide) -> String { nameKey + "\u{1F}" + side.rawValue }

    /// The payments' texts as example lines: spaces tidied, newest first, at most `limit`, each once (ignoring case and
    /// accents), and none that only repeats the shown name or the bank's (a text that repeats it says nothing new, as
    /// on the payment's page).
    static func examples(_ rows: [Transaction], name: String, limit: Int = 3) -> [String] {
        var seen: Set<String> = [fold(name)]
        var lines: [String] = []
        for row in rows {
            guard let text = row.purpose.map(tidy), !text.isEmpty else { continue }
            let folded = fold(text)
            guard folded != fold(row.bankName ?? ""), seen.insert(folded).inserted else { continue }
            lines.append(text)
            if lines.count == limit { break }
        }
        return lines
    }

    /// Whether the shop's other payments a choice reaches may go along with the card: only when each of them would be on it
    /// if it were made now (`groups`), so none in another currency. A newcomer's spelling can count the card's own payments to
    /// another shop than the card shows, or to two: then it doesn't go along and waits for a card of its own.
    static func takesFollowUp(_ ids: Set<String>, of group: QuickSortGroup, in dashboard: Dashboard?) -> Bool {
        guard !ids.isEmpty, let dashboard else { return false }
        let same = Set(dashboard.transactions.filter {
            $0.nameKey == group.nameKey && CategorySide(amount: $0.amount) == group.side && isToSort($0)
        }.map(\.id))
        return ids.isSubset(of: same)
    }

    /// The payments of the card's name and direction that were left unsorted, over every month: sorting the card takes
    /// them along. None for a payment on its own, and none that names only a payment service.
    static func left(with group: QuickSortGroup, in dashboard: Dashboard?) -> Set<String> {
        guard !group.isAlone, let dashboard else { return [] }
        return Set(dashboard.transactions.filter {
            $0.leftUnsorted == true && isUnsorted($0) && $0.namesOnlyService != true
                && $0.nameKey == group.nameKey && CategorySide(amount: $0.amount) == group.side
        }.map(\.id))
    }

    static func suggestion(for ids: Set<String>, side: CategorySide, fits: [String: String], list: PhoneCategoryList,
                           linked: Set<String> = []) -> String? {
        let allowsTransfers = ids.isDisjoint(with: linked)
        var counts: [String: Int] = [:]
        for id in ids {
            guard let category = fits[id], offers(category, side: side, list: list) else { continue }
            guard allowsTransfers || !list.isTransfer(category) else { continue }
            counts[category, default: 0] += 1
        }
        guard let most = counts.values.max() else { return nil }
        let order = list.catalog.defaults.map(\.id) + list.sortingIDs
        return order.first { counts[$0] == most }
    }

    private static func offers(_ id: String, side: CategorySide, list: PhoneCategoryList) -> Bool {
        if list.isTransfer(id) || list.side(of: id) == side { return true }
        return list.isListed(id) ? list.hasOtherSide(id) : ChosenCategory.startsWithOtherSide(id)
    }

    /// A group as its payments are in this dashboard, for its card's turn: `groups` are the dashboard's. One whose payments all
    /// have another name by now comes under that. Nil: nothing of it is to sort any more.
    static func live(_ group: QuickSortGroup, among groups: [QuickSortGroup], in dashboard: Dashboard?) -> QuickSortGroup? {
        groups.first { $0.id == group.id } ?? dashboard.flatMap { self.groups(in: $0, of: group.ids).first }
    }

    /// What a card with these payments, and these left unsorted going along, is about in this dashboard: a card still shows what
    /// is there while it is as when the card was made. Only the card's own payments are looked at, by the names they have
    /// themselves. The name a shop shows is its newest bank line's (`PaymentNames.bankNames`) and its grouping depends on every
    /// spelling there is (`ShopIdentities`), so a payment that comes in with another one can change both for all of them.
    static func basis(of ids: Set<String>, left: Set<String>, in dashboard: Dashboard?) -> QuickSortBasis {
        var payments: [String: QuickSortBasis.Payment] = [:], leftNames: [String: QuickSortBasis.Name] = [:]
        for row in dashboard?.transactions ?? [] where isUnsorted(row) {
            if ids.contains(row.id), row.leftUnsorted != true {
                payments[row.id] = .init(cents: Int((row.countedAmount * 100).rounded()), day: row.date, name: .init(row))
            } else if left.contains(row.id), row.leftUnsorted == true {
                leftNames[row.id] = .init(row)
            }
        }
        return QuickSortBasis(payments: payments, left: leftNames)
    }

    private static func tidy(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func fold(_ text: String) -> String {
        tidy(text).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
}

/// What is still without a category once the cards are through.
nonisolated enum QuickSortRest: Equatable, Sendable {
    /// Payments the cards would show again (skipped ones, new ones).
    case toSort
    /// Only payments no card is about: those left unsorted, or in another currency.
    case unsorted
    case nothing

    init(tally: QuickSortTally, dashboard: Dashboard?) {
        if tally.payments > 0 {
            self = .toSort
        } else {
            let unsorted = dashboard?.transactions.contains {
                $0.categoryName == CategoryName.uncategorised && $0.coveredBy == nil
            }
            self = unsorted == true ? .unsorted : .nothing
        }
    }
}

/// How much there is to go through: the offer's and the card's numbers. Payments left unsorted are not in it.
nonisolated struct QuickSortTally: Equatable, Sendable {
    /// Names, each direction counted on its own.
    let names: Int
    let payments: Int
    /// Some name has more than one card, because its payments are sorted one at a time (`QuickSortGroup.isAlone`).
    let splitsNames: Bool

    init(_ groups: [QuickSortGroup]) {
        names = Set(groups.map(\.nameID)).count
        payments = groups.reduce(0) { $0 + $1.count }
        splitsNames = groups.count > names
    }
}

extension DashboardStore {
    var quickSortGroups: [QuickSortGroup] { currentQuickSort?.groups ?? [] }

    var quickSortTally: QuickSortTally { currentQuickSort?.tally ?? QuickSortTally([]) }

    private var currentQuickSort: QuickSortCache? {
        builtQuickSort.revision == revision && dashboard != nil ? builtQuickSort : nil
    }

    /// What Quick sort has to go through now: the Month screen's line and Not sorted's card show it. Nil: nothing, or not
    /// yet (no category chosen; an import runs, whose payments are still being sorted).
    var quickSortNow: QuickSortTally? {
        guard !waitsForCategories, !isImporting() else { return nil }
        let tally = quickSortTally
        return tally.payments > 0 ? tally : nil
    }

    /// Not sorted's list of a month has the card that opens Quick sort.
    func offersQuickSort(on route: DashboardRoute) -> Bool {
        route.isCategoryList && route.category == CategoryName.uncategorised && quickSortNow != nil
    }
}

/// The groups built for one dashboard (`DashboardStore.revision`), counted once: the Month screen asks for the tally at
/// every redraw.
nonisolated struct QuickSortCache: Sendable {
    let revision: Int
    let groups: [QuickSortGroup]
    let tally: QuickSortTally

    init(revision: Int = -1, groups: [QuickSortGroup] = []) {
        self.revision = revision
        self.groups = groups
        tally = QuickSortTally(groups)
    }

    /// Off the main thread: the dashboard's rows are only read.
    static func build(_ dashboard: Dashboard) async -> [QuickSortGroup] {
        await Task.detached(priority: .userInitiated) { QuickSort.groups(in: dashboard) }.value
    }
}

// MARK: - the offer after an import

nonisolated enum QuickSortOffer {
    nonisolated struct Moment: Equatable {
        /// An import added payments and its offer was not answered (`ImportStore.offersQuickSort`).
        var pending = false
        /// What there is to go through now.
        var tally = QuickSortTally([])
        var tour = false
        var locked = false
        /// Files are read, imported or waiting (`ImportStore.isBusy`).
        var importing = false
        /// The category picker after an import (`ImportStore.asksForCategories`).
        var picker = false
        /// The import's result (or another line of the app's) shows in the offer's place.
        var result = false
        /// Another window of the app is open, the quick sort's own flow included.
        var window = false
        var categories = false
    }

    static func shows(_ moment: Moment) -> Bool {
        moment.pending && moment.tally.payments > 0 && !moment.tour && !moment.locked && !moment.importing
            && !moment.picker && !moment.result && !moment.window && !moment.categories
    }

    /// The import left nothing to go through (or that was done since): the offer is over, so it never shows later for
    /// payments a later change left Not sorted without an import.
    static func expires(_ moment: Moment, dashboardShown: Bool) -> Bool {
        moment.pending && dashboardShown && moment.tally.payments == 0 && !moment.importing && !moment.picker
    }
}

extension QuickSortOffer.Moment {
    /// The moment as the app's state has it; the screen adds the tour, the lock and its other windows.
    @MainActor init(imports: ImportStore, store: DashboardStore, tour: Bool, locked: Bool, window: Bool) {
        self.init(pending: imports.offersQuickSort, tally: store.quickSortTally, tour: tour, locked: locked,
                  importing: imports.isBusy, picker: imports.asksForCategories, result: imports.banner != nil,
                  window: window, categories: store.waitsForCategories)
    }
}

// MARK: - words

/// The quick sort's words in the app's language (English here, German in the catalog). The app calls whoever a payment
/// is with its name (the name's page, Search names), so the cards are names, not payees: a payee is only who you pay.
nonisolated enum QuickSortWording {
    /// The offer's question: "34 payments not sorted".
    static func offerTitle(_ tally: QuickSortTally, language: AppLanguage = .current) -> String {
        language.string("\(tally.payments) payments not sorted")
    }

    /// The Month screen's line: "34 not sorted".
    static func monthLine(_ tally: QuickSortTally, language: AppLanguage = .current) -> String {
        language.string("\(tally.payments) not sorted")
    }

    /// The offer's line: "From 12 names. One tap sorts all payments of a name." The second sentence only where it holds.
    static func offerLine(_ tally: QuickSortTally, language: AppLanguage = .current) -> String {
        let start = from(tally.names, language: language) + "."
        return tally.splitsNames ? start : start + " " + language.string("One tap sorts all payments of a name.")
    }

    /// "From 12 names".
    static func from(_ names: Int, language: AppLanguage = .current) -> String {
        language.string("From \(names) names")
    }

    static func goThrough(language: AppLanguage = .current) -> String { language.string("Go through") }
    static func later(language: AppLanguage = .current) -> String { language.string("Later") }

    /// The card on Not sorted's list: "Sort one name at a time".
    static func cardTitle(language: AppLanguage = .current) -> String { language.string("Sort one name at a time") }

    /// Its line, a list of facts: "12 names, 150 payments, all months".
    static func cardLine(_ tally: QuickSortTally, language: AppLanguage = .current) -> String {
        [names(tally.names, language: language), SelectionWording.payments(tally.payments, language: language),
         language.string("all months")].joined(separator: ", ")
    }

    static func names(_ count: Int, language: AppLanguage = .current) -> String {
        language.string("\(count) names")
    }

    /// The flow's progress under its title: "3 of 12, 41 sorted".
    static func progress(card: Int, of count: Int, sorted: Int, language: AppLanguage = .current) -> String {
        let place = language.string("\(card) of \(count)")
        guard sorted > 0 else { return place }
        return place + ", " + language.string("\(sorted) sorted")
    }

    /// The card's direction: "Money out" / "Money in".
    static func side(_ side: CategorySide, language: AppLanguage = .current) -> String {
        side == .income ? language.string("Money in") : language.string("Money out")
    }

    static func line(_ group: QuickSortGroup, language: AppLanguage = .current) -> String {
        SelectionWording.payments(group.count, language: language) + ", "
            + range(first: group.first, last: group.last, language: language)
    }

    /// The line over the tiles: what one tap does. `left`: the name's payments left unsorted that go along. `alone`: only
    /// this payment. `remembers`: the name is remembered too.
    static func tapLine(_ count: Int, left: Int = 0, alone: Bool, remembers: Bool, language: AppLanguage = .current) -> String {
        if alone { return language.string("Sort only this payment.") }
        if left > 0 {
            let others = language.string("the \(left) left unsorted")
            return remembers ? language.string("Sort all \(count) and \(others), and remember the name.")
                : language.string("Sort all \(count) and \(others).")
        }
        return remembers ? language.string("Sort all \(count) and remember the name.")
            : language.string("Sort all \(count) payments.")
    }

    /// The day of a payment on its own (all a bare "PayPal" can be looked up by), else the months of a group's payments,
    /// as the other month ranges write them (`DayWording.months`).
    static func range(first: String, last: String, language: AppLanguage = .current) -> String {
        guard let day = ReceiptDay.date(first), ReceiptDay.date(last) != nil else { return first }
        if first == last { return DayWording.short(day, language: language) }
        return DayWording.months(String(first.prefix(7)), String(last.prefix(7)), language: language)
    }

    /// VoiceOver reads a card as one: the name, the direction, how many, the money, the months and the example lines.
    static func spoken(_ group: QuickSortGroup, title: String, language: AppLanguage = .current) -> String {
        ([title, side(group.side, language: language), SelectionWording.payments(group.count, language: language),
          Money.transaction(group.signedTotal, language: language),
          range(first: group.first, last: group.last, language: language)] + group.examples).joined(separator: ", ")
    }

    static func skip(language: AppLanguage = .current) -> String { language.string("Skip") }
    static func leave(language: AppLanguage = .current) -> String { language.string("Leave unsorted") }

    /// VoiceOver says how many payments the button is about: "Leave unsorted, 3 payments".
    static func spokenLeave(_ count: Int, language: AppLanguage = .current) -> String {
        leave(language: language) + ", " + SelectionWording.payments(count, language: language)
    }

    /// The heading over the payments left unsorted on Not sorted's list.
    static func leftHeading(language: AppLanguage = .current) -> String { language.string("Left unsorted") }

    /// The end's title: "84 payments sorted", or "Nothing sorted".
    static func summaryTitle(sorted payments: Int, language: AppLanguage = .current) -> String {
        payments == 0 ? language.string("Nothing sorted") : language.string("\(payments) payments sorted")
    }

    /// The end's line: "From 9 names, 3 skipped, 5 left unsorted" (the names and the skipped are cards, the left ones
    /// payments), with a sentence once there is nothing more to go through.
    static func summaryLine(names: Int, skipped: Int, leftUnsorted: Int = 0, rest: QuickSortRest,
                            language: AppLanguage = .current) -> String {
        var parts: [String] = []
        if names > 0 { parts.append(from(names, language: language)) }
        if skipped > 0 { parts.append(language.string("\(skipped) skipped")) }
        if leftUnsorted > 0 { parts.append(language.string("\(leftUnsorted) left unsorted")) }
        let line = parts.joined(separator: ", ")
        let sentence: String
        switch rest {
        case .toSort: return line
        case .unsorted: sentence = language.string("Nothing more to go through.")
        case .nothing: sentence = language.string("Everything is sorted.")
        }
        return line.isEmpty ? sentence : line + ". " + sentence
    }
}
