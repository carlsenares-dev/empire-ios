import Foundation
import Observation

/// Settings → Currency: what the app adds up in, asked about once and then changed. Payments keep their currency; only
/// which of them count changes.
@MainActor @Observable
final class CurrencyChoiceModel {
    struct Question: Equatable, Sendable {
        /// The currency tapped, and the one the app adds up in until then.
        let new: HomeCurrency
        let old: HomeCurrency
    }

    /// The tapped currency, until the person answers.
    private(set) var question: Question?
    /// The change under way. The list takes no taps until the numbers are there again.
    private(set) var changing: HomeCurrency?
    /// The last change was not saved.
    private(set) var problem: String?
    /// The store's own currencies that can be chosen, the one most of its amounts are in first.
    private var stored: [String] = []
    @ObservationIgnored private let dashboard: DashboardStore

    init(dashboard: DashboardStore) { self.dashboard = dashboard }

    var home: HomeCurrency { dashboard.home }
    var currencies: [String] { HomeCurrency.all.map(\.code) }
    /// The current one, the region's, then the store's others.
    var suggested: [String] {
        var seen: Set<String> = []
        return ([home.code, HomeProposal.current.code] + stored).filter { seen.insert($0).inserted }
    }

    var asks: Bool {
        get { question != nil }
        set { if !newValue { question = nil } }
    }

    /// Without the store's own currencies the list is only shorter by its suggestions.
    func load() async {
        guard let phone = dashboard.phone, let codes = try? await phone.ledger.homeCodes() else { return }
        stored = codes
    }

    /// A tap in the list: asks, unless it is the current one.
    func pick(_ code: String) {
        guard changing == nil, let new = HomeCurrency(code), new != home else { return }
        problem = nil
        question = Question(new: new, old: home)
    }

    /// The answer yes to `answered`, which the alert hands back: it may be closed already. The work is its own task:
    /// leaving the page, Settings or the app doesn't end it.
    @discardableResult
    func confirm(_ answered: Question) -> Task<Void, Never>? {
        guard changing == nil else { return nil }
        question = nil
        let new = answered.new
        changing = new
        return Task {
            defer { changing = nil }
            do { try await dashboard.changeHome(to: new) }
            catch { problem = CurrencyChoiceWording.problem() }
        }
    }
}

nonisolated enum CurrencyChoiceWording {
    /// The longest name that fits beside "Currency" in Settings.
    static let longestName = 20

    /// Settings' row: "Euro · €"; the code where the currency has no sign of its own, and for a name too long for the row.
    static func value(_ home: HomeCurrency, language: AppLanguage = .current) -> String {
        let name = home.name(language: language), symbol = home.symbol(language: language)
        if name.count <= longestName { return "\(name) · \(symbol)" }
        return symbol == home.code ? home.code : "\(home.code) · \(symbol)"
    }

    static func title(_ question: CurrencyChoiceModel.Question, language: AppLanguage = .current) -> String {
        language.string("Add up in \(question.new.code)?")
    }

    /// `old`: what no longer counts, so a change back to euros names the currency that is left.
    static func message(_ question: CurrencyChoiceModel.Question, language: AppLanguage = .current) -> String {
        language.string("Totals then count payments in \(question.new.code) only. Payments in other currencies, \(question.old.code) included, stay listed under Foreign currency. Nothing is converted.")
    }

    static func confirm(_ question: CurrencyChoiceModel.Question, language: AppLanguage = .current) -> String {
        language.string(LocalizedStringResource("Button: add up in %@", defaultValue: "Add up in \(question.new.code)"))
    }

    static func problem(language: AppLanguage = .current) -> String { language.string("The currency was not changed.") }

    /// The quiet note at the end of the list.
    static func note(language: AppLanguage = .current) -> String {
        language.string("Aresium adds up payments in this currency and never converts. Others are listed under Foreign currency.")
    }
}
