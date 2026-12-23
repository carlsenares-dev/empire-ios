import Foundation
import Observation

nonisolated struct PaymentNameStep: Equatable, Sendable {
    let name: String
    let scope: PaymentNameScope

    static func payment(_ name: String) -> PaymentNameStep { PaymentNameStep(name: name, scope: .payment) }
    static func shop(_ name: String) -> PaymentNameStep { PaymentNameStep(name: name, scope: .shop) }
}

/// What Save in the rename window does with what was typed.
nonisolated enum RenameIntent: Equatable {
    /// Nothing changed (or nothing typed while the bank's name shows): Save is off.
    case nothing
    /// A new own name.
    case name(String)
    /// Back to the bank's name: the field emptied, the bank's name typed, or "Use the bank’s name".
    case bankName
}

nonisolated struct RenamePlan: Equatable {
    /// "Also the other payments from <bank name>?" (N on the first answer's button), with what each answer saves.
    struct Question: Equatable, Identifiable {
        let name: String
        /// The shop as its rows write it without a name of one's own (`PaymentRenameInfo.shownBankName`).
        let bankName: String
        /// N: the shop's other payments.
        let others: Int
        let all: [PaymentNameStep]
        let onlyThis: [PaymentNameStep]
        var id: String { name }
        /// The first answer's number: the shop's payments with this one.
        var allCount: Int { others + 1 }
    }

    /// "Use the bank’s name for all N+1 payments?": a shop's name that other payments show goes (All), or stays for
    /// them while this payment shows the bank's name (Only this one; nil where the bank's name cannot be kept).
    struct BankNameQuestion: Equatable, Identifiable {
        let shopName: String
        /// The shop as its rows write it without a name of one's own (`PaymentRenameInfo.shownBankName`).
        let bankName: String
        let count: Int
        let steps: [PaymentNameStep]
        let onlyThis: [PaymentNameStep]?
        var id: String { shopName }
    }

    enum Outcome: Equatable {
        case save([PaymentNameStep])
        case ask(Question)
        case confirmBankName(BankNameQuestion)
    }

    let info: PaymentRenameInfo

    /// What the field shows when it opens: the name the page shows.
    var start: String { info.ownName ?? info.bankDisplayName }

    /// Whether a new name asks about the shop's other payments (a merchant key and N > 0).
    var asksAboutOthers: Bool { info.canRenameShop && info.otherPaymentCount > 0 }

    func intent(_ typed: String) -> RenameIntent {
        let name = PaymentNames.normalized(typed)
        if name == PaymentNames.normalized(start) { return .nothing }
        if name.isEmpty || name == PaymentNames.keptBankName(info.bankName) {
            return info.ownName == nil ? .nothing : .bankName
        }
        return name == info.ownName ? .nothing : .name(name)
    }

    /// What Save (or "Use the bank’s name") does: save at once, or ask first. Nil when there is nothing to save.
    func outcome(_ intent: RenameIntent) -> Outcome? {
        switch intent {
        case .nothing:
            return nil
        case let .name(name):
            let onlyThis = [PaymentNameStep.payment(name)]
            guard asksAboutOthers else { return .save(onlyThis) }
            let all = [PaymentNameStep.shop(name)] + (info.paymentOwnName == nil ? [] : [.payment("")])
            return .ask(Question(name: name, bankName: info.shownBankName, others: info.otherPaymentCount, all: all,
                                 onlyThis: onlyThis))
        case .bankName:
            guard info.ownName != nil else { return nil }
            // A payment service's name from before stays for its other payments; this one keeps the bank's name.
            if info.namesOnlyService, info.shopOwnName != nil {
                return .save([.payment(PaymentNames.keptBankName(info.bankName))])
            }
            let shopName = info.canRenameShop ? info.shopOwnName : nil
            let steps = (info.paymentOwnName == nil ? [] : [PaymentNameStep.payment("")])
                + (shopName == nil ? [] : [.shop("")])
            if let shopName, info.otherPaymentCount > 0 {
                let kept = PaymentNames.keptBankName(info.bankName)
                return .confirmBankName(BankNameQuestion(shopName: shopName, bankName: info.shownBankName,
                                                         count: info.otherPaymentCount + 1, steps: steps,
                                                         onlyThis: kept.isEmpty ? nil : [.payment(kept)]))
            }
            return .save(steps)
        }
    }
}

@MainActor @Observable
final class PaymentRenameModel {
    enum Work: Equatable { case save, bankName }

    /// The answers to "Use the bank’s name for all N+1 payments?".
    enum BankNameAnswer: Equatable { case all, onlyThis, cancel }

    let store: TransactionDetailStore
    var text: String
    private(set) var question: RenamePlan.Question?
    private(set) var bankNameQuestion: RenamePlan.BankNameQuestion?
    /// The button whose work runs (it shows the spinner, the others are greyed).
    private(set) var working: Work?
    /// A save went through: the field closes.
    private(set) var isDone = false

    init(store: TransactionDetailStore) {
        self.store = store
        text = store.renameInfo.map { RenamePlan(info: $0).start } ?? ""
    }

    var plan: RenamePlan? { store.renameInfo.map(RenamePlan.init) }
    var intent: RenameIntent { plan?.intent(text) ?? .nothing }
    var canSave: Bool { !store.isSaving && intent != .nothing }
    /// Something typed would be lost (Cancel asks first).
    var hasChanges: Bool { PaymentNames.normalized(text) != PaymentNames.normalized(plan?.start ?? "") }
    var asks: Bool { question != nil || bankNameQuestion != nil }

    /// The field keeps at most what a name can hold (60 characters, `PaymentNames.maximumLength`).
    func limitText() {
        if text.count > PaymentNames.maximumLength { text = String(text.prefix(PaymentNames.maximumLength)) }
    }

    /// Save (Return, Done or the bar's Save). Nothing changed: the field just closes, as Return in a name field does.
    func save() async {
        guard !store.isSaving else { return }
        guard let outcome = plan?.outcome(intent) else {
            if intent == .nothing { isDone = true }
            return
        }
        await carry(outcome, work: intent == .bankName ? .bankName : .save)
    }

    func useBankName() async {
        guard !store.isSaving, let outcome = plan?.outcome(.bankName) else { return }
        await carry(outcome, work: .bankName)
    }

    /// The answer to "Also the other payments from <bank name>?": taken at once, so a dismissal that follows answers
    /// nothing twice.
    func answer(all: Bool) async {
        guard let question else { return }
        self.question = nil
        await run(all ? question.all : question.onlyThis, work: .save)
    }

    func answerBankName(_ answer: BankNameAnswer) async {
        guard let bankNameQuestion else { return }
        self.bankNameQuestion = nil
        switch answer {
        case .all: await run(bankNameQuestion.steps, work: .bankName)
        case .onlyThis: if let steps = bankNameQuestion.onlyThis { await run(steps, work: .bankName) }
        case .cancel: break
        }
    }

    private func carry(_ outcome: RenamePlan.Outcome, work: Work) async {
        switch outcome {
        case let .save(steps): await run(steps, work: work)
        case let .ask(question): self.question = question
        case let .confirmBankName(question): bankNameQuestion = question
        }
    }

    private func run(_ steps: [PaymentNameStep], work: Work) async {
        working = work
        defer { working = nil }
        await store.rename(steps)
        if store.saveError == nil { isDone = true }
    }
}

// MARK: - the name's page

/// A name's page on the dashboard's stack (`DashboardRoute.name`): the group's key and the name as the line or row that
/// opened it showed it (a group without an own name joins bank lines spelt differently).
nonisolated struct PaymentNameRoute: Hashable, Sendable {
    let key: String
    let title: String

    /// After a payment opened from this page was renamed: the page to show instead, or nil to stay. The page follows
    /// the payment when its own name has no payments left (its whole shop renamed), or when the same name is now spelt
    /// differently; a payment renamed alone just leaves the page.
    func following(_ payment: Transaction?, groups: [String: PaymentNameGroup]?) -> PaymentNameRoute? {
        guard let payment, let key = payment.nameKey, let groups else { return nil }
        if groups[self.key] != nil {
            guard key == self.key, payment.isOwnName == true, payment.place != title else { return nil }
            return PaymentNameRoute(key: key, title: payment.place)
        }
        guard groups[key] != nil else { return nil }
        return PaymentNameRoute(key: key, title: payment.place)
    }
}

nonisolated struct NamePageStep: Equatable {
    /// The name the page and the pages of it below follow; nil: it stays.
    var follow: PaymentNameRoute?
    /// A month's page goes back one page: the month has no payments of the name left.
    var back = false

    /// `month`: a name's month page (nil: the name's page, which never goes back by itself; it says when the name has
    /// no payments left). Without a dashboard (it is loading) nothing moves.
    init(after payment: Transaction?, route: PaymentNameRoute, month: String?, groups: [String: PaymentNameGroup]?) {
        guard let groups else { return }
        follow = route.following(payment, groups: groups)
        guard let month else { return }
        let shown = follow ?? route
        back = groups[shown.key]?.rows.contains { $0.month == month } != true
    }

    init(follow: PaymentNameRoute? = nil, back: Bool = false) {
        self.follow = follow
        self.back = back
    }
}

/// The names a dashboard built again moved, wherever the change was made (a payment or a whole shop renamed, from any
/// list or a selection, a receipt's shop changed, a rename undone): for each name of the dashboard before whose payments
/// go by another name or spelling now, or that has a month without payments of it left, one of its payments as it is
/// now. The name's pages follow that payment (`DashboardPlace.follow(_:in:)`), as a page follows a payment opened on it.
nonisolated struct NameMoves: Equatable {
    /// Counts the dashboards that moved names: the same moves twice are two.
    var number = 0
    /// A payment of each name that moved, by the name's key on the dashboard before.
    var payments: [String: String] = [:]

    /// What became of the names of `old` on `new`. Only a name gone, spelt otherwise or with fewer payments is looked at
    /// more closely.
    static func payments(from old: [String: PaymentNameGroup]?, to new: Dashboard) -> [String: String] {
        guard let old, let groups = new.nameGroups else { return [:] }
        var moved: [String: String] = [:]
        var gone: [String: String] = [:]                                // a payment of a name gone → the name's key
        for (key, before) in old {
            guard let now = groups[key] else {
                for row in before.allRows where gone[row.id] == nil { gone[row.id] = key }
                continue
            }
            guard let newest = now.allRows.first else { continue }
            let respelt = before.allRows.first?.place != newest.place
            let monthLeft = before.rows.count != now.rows.count
                && !Set(before.rows.map(\.month)).isSubset(of: now.rows.map(\.month))
            if respelt || monthLeft { moved[key] = newest.id }
        }
        guard !gone.isEmpty else { return moved }
        for payment in new.transactions {
            guard let key = gone[payment.id], moved[key] == nil, let now = payment.nameKey, groups[now] != nil else { continue }
            moved[key] = payment.id
        }
        return moved
    }
}

extension PaymentNameRoute {
    /// The name page's header: the name as its payment rows write it (`MerchantNameRule.shown` by the name's newest
    /// payment), not the bank's text the route carries; the title as it is when the name has no payment left.
    func shownTitle(newest: Transaction?) -> String {
        newest.map { MerchantNameRule.shown(title, of: $0) } ?? title
    }
}

extension PaymentNameGroup {
    /// The name's newest payment, counted or not: the one its page header and Search name it by.
    var newestPayment: Transaction? { rows.first ?? notCounted.first }
}

nonisolated struct NamePage {
    struct MonthAmount: Identifiable {
        let month: Month
        /// The name's main side this month: the bar, and the graph's point.
        let total: Double
        /// Money the other way this month (a refund among purchases); the row writes it only when `total` is 0.
        let other: Double
        /// The month's payments of the name, by day as a category's month list has them (`Transaction.listOrder`).
        let rows: [TransactionRow]
        var id: String { month.key }
    }

    let count: Int
    let moneyOut: Double
    let moneyIn: Double
    /// The bars and the graph show money out (else money in).
    let spends: Bool
    /// The months with a payment of the name, oldest first; a month without any has no row.
    let months: [MonthAmount]
    let chart: [ChartPoint]
    /// The category most of the payments are in: the rows' icon.
    let category: Category
    /// Every counted payment of the name is in `category`: the graph takes its colour (v3).
    let inOneCategory: Bool
    /// The months of its payments, "Apr – Dec 2026" (`DayWording.months`).
    let range: String
    let notCounted: [NotCountedPayment]

    init(group: PaymentNameGroup, dashboard: Dashboard, catalog: CategoryCatalog? = nil, language: AppLanguage = .current) {
        count = group.count
        moneyOut = group.moneyOut
        moneyIn = group.moneyIn
        let spends = group.spends
        self.spends = spends
        let amount = { (amounts: PaymentNameAmounts?) in (spends ? amounts?.moneyOut : amounts?.moneyIn) ?? 0 }
        let other = { (amounts: PaymentNameAmounts?) in (spends ? amounts?.moneyIn : amounts?.moneyOut) ?? 0 }
        // The rows are newest first (on one day in the dashboard's order); the stable sort gives each month the order
        // of a category's month list, which sorts the dashboard's rows the same way.
        var byMonth: [String: [Transaction]] = [:]
        for row in group.rows { byMonth[row.month, default: []].append(row) }
        months = dashboard.months.compactMap { month in
            guard let rows = byMonth[month.key] else { return nil }
            return MonthAmount(month: month, total: amount(group.months[month.key]), other: other(group.months[month.key]),
                               rows: rows.sorted(by: Transaction.listOrder).map { TransactionRow(transaction: $0, tagged: false) })
        }
        let eligible = Set(dashboard.barMonths.map(\.key))
        let values = dashboard.months.map { month in
            eligible.contains(month.key) ? amount(group.months[month.key]) : nil
        }
        chart = ChartBalances.points(values) { index, value, segment in
            let month = dashboard.months[index]
            return ChartPoint(index: index, label: month.shortTitle(language), value: value,
                              title: month.title(language), running: month.partial, segment: segment)
        }
        category = Self.mostCommonCategory(group.rows, spends: spends, dashboard: dashboard, catalog: catalog)
        inOneCategory = !group.rows.isEmpty && Set(group.rows.map { Self.categoryName($0, spends: spends) }).count == 1
        let dated = group.rows.isEmpty ? group.notCounted : group.rows
        let first = dated.last.map(\.month), last = dated.first.map(\.month)
        range = first.flatMap { first in last.map { DayWording.months(first, $0, language: language) } } ?? ""
        let looks = Dictionary(dashboard.categories.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        notCounted = group.notCounted.compactMap { row in
            looks[row.categoryName].map { NotCountedPayment(transaction: row, category: $0) }
        }
    }

    /// A month of the name (`YYYY-MM`), nil when it has no payment of the name.
    func month(_ key: String) -> MonthAmount? { months.first { $0.month.key == key } }

    /// The category most of the rows are in (ties: the newest row's), as the dashboard knows it.
    private static func mostCommonCategory(_ rows: [Transaction], spends: Bool, dashboard: Dashboard,
                                           catalog: CategoryCatalog?) -> Category {
        let names = rows.map { categoryName($0, spends: spends) }
        var counts: [String: Int] = [:]
        for name in names { counts[name, default: 0] += 1 }
        let top = counts.values.max() ?? 0
        let chosen = names.first { counts[$0] == top }        // the rows are newest first: a tie goes to the newest
        let known = (dashboard.categories + dashboard.incomeBuckets).first { $0.name == chosen }
        let look = CategoryCatalog.fallbackLook(named: chosen, in: catalog)
        return known ?? Category(name: chosen ?? "", icon: look.icon, color: look.color, kind: spends ? .spend : .income)
    }

    /// The category a payment of the name counts in, on the side the name's page shows.
    private static func categoryName(_ row: Transaction, spends: Bool) -> String {
        spends ? row.categoryName : row.incomeBuckets.first ?? row.categoryName
    }
}

extension PaymentNameGroup {
    nonisolated var spends: Bool {
        if moneyOut != moneyIn { return moneyOut > moneyIn }
        let out = rows.reduce(0) { $0 + max(0, -$1.amount) }, incoming = rows.reduce(0) { $0 + max(0, $1.amount) }
        return out >= incoming
    }
}

/// The words of the name's page and the "All from" line, in the app's language.
/// Where a link to a name's payments leads: from a list of one month where the name has two or more payments, the name
/// in that month (its months one tap further); else the name over every month.
enum NameLink {
    static func route(_ name: PaymentNameRoute, month: String?, paymentsInMonth: Int) -> DashboardRoute {
        guard let month, paymentsInMonth > 1 else { return DashboardRoute(name: name) }
        return DashboardRoute(name: name, month: month)
    }
}

nonisolated enum NameWording {
    static func allFrom(_ name: String, language: AppLanguage = .current) -> String {
        language.string("All from \(name)")
    }

    /// "All from REWE in December" for a link to the name in one month (with the year where it is not `thisYear`);
    /// without a month, "All from REWE".
    static func allFrom(_ name: String, month: String?, thisYear: Int = Calendar.current.component(.year, from: .now),
                        language: AppLanguage = .current) -> String {
        guard let month else { return allFrom(name, language: language) }
        let monthName = CurrentMonthWording.monthName(month, language: language)
        let shown = Int(month.prefix(4)) == thisYear ? monthName : "\(monthName) \(month.prefix(4))"
        return language.string("All from \(name) in \(shown)")
    }

    static func summary(count: Int, moneyOut: Double, moneyIn: Double, spends: Bool = true,
                        language: AppLanguage = .current) -> String {
        var parts = [language.string("\(count) payments")]
        if moneyOut > 0 || (moneyIn == 0 && spends) {
            parts.append(language.string("\(Money.precise(moneyOut, language: language)) spent"))
        }
        if moneyIn > 0 || (moneyOut == 0 && !spends) {
            parts.append(language.string("\(Money.precise(moneyIn, language: language)) received"))
        }
        return parts.joined(separator: ", ")
    }

    static func summary(_ group: PaymentNameGroup, language: AppLanguage = .current) -> String {
        guard group.count > 0 else {
            return language.string("\(group.notCounted.count) payments") + ", " + language.string("not counted")
        }
        let counted = summary(count: group.count, moneyOut: group.moneyOut, moneyIn: group.moneyIn, spends: group.spends,
                              language: language)
        return group.notCounted.isEmpty ? counted
            : counted + ", " + language.string("\(group.notCounted.count) not counted")
    }

    static func otherSide(_ amount: Double, spends: Bool, language: AppLanguage = .current) -> String {
        (spends ? "+" : "−") + Money.total(amount, language: language)
    }

    static func pageLine(count: Int, range: String, language: AppLanguage = .current) -> String {
        [language.string("\(count) payments"), range].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

#if DEBUG
extension PhoneSample {
    /// Screenshots (`-sampleNames`): the bakery named for its shop ("Corner bakery", all its payments, future ones too)
    /// and the newest restaurant visit named alone ("Anna's birthday"). Made up, like the sample's payments.
    static func addNames(_ phone: PhoneBackend) async throws {
        let payments = try await phone.ledger.countedPayments().rows.sorted { $0.bookingDate > $1.bookingDate }
        if let bakery = payments.first(where: { $0.place.localizedCaseInsensitiveContains("Baeckerei") }) {
            _ = try await phone.rename(id: bakery.id, name: "Corner bakery", scope: .shop)
        }
        if let dinner = payments.first(where: { $0.place.localizedCaseInsensitiveContains("Restaurant") }) {
            _ = try await phone.rename(id: dinner.id, name: "Anna's birthday", scope: .payment)
        }
    }
}
#endif

extension DashboardRoute {
    init(name: PaymentNameRoute) {
        self.init(category: "", side: .expenses, name: name)
    }

    /// A name's page over the months, marking the month it was opened from (`fromMonth`).
    init(name: PaymentNameRoute, from month: String?) {
        self.init(category: "", side: .expenses, name: name, fromMonth: month)
    }

    init(name: PaymentNameRoute, month: String) {
        self.init(category: "", side: .expenses, month: month, name: name)
    }
}

/// The name's pages built since the dashboard last changed (`DashboardStore.namePage`).
struct NamePageCache {
    var revision = -1
    var pages: [String: NamePage] = [:]
}

extension DashboardStore {
    func namePage(_ key: String) -> NamePage? {
        guard let dashboard, let group = dashboard.nameGroups?[key] else { return nil }
        if builtNamePages.revision != revision { builtNamePages = NamePageCache(revision: revision) }
        if let page = builtNamePages.pages[key] { return page }
        let page = NamePage(group: group, dashboard: dashboard, catalog: phone?.catalog)
        builtNamePages.pages[key] = page
        return page
    }
}
