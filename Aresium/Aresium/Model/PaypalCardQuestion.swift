import Foundation

/// The same question can be opened from an import result or from Month.
nonisolated struct PaypalCardQuestion: Equatable, Sendable {
    enum Choice: Equatable, Sendable {
        case account(String)
        case no
        case later
    }

    struct Account: Equatable, Identifiable, Sendable {
        let candidate: PaypalCard
        let name: String
        var id: String { candidate.account }

        /// "Card bill: €500.00 on 5 Nov": its latest one that would count less.
        func billLine(currency: HomeCurrency, now: Date = .now, language: AppLanguage = .current) -> String {
            let (amount, day) = bill(currency: currency, now: now, language: language)
            return language.string("Card bill: \(amount) on \(day)")
        }

        fileprivate func bill(currency: HomeCurrency, now: Date, language: AppLanguage) -> (amount: String, day: String) {
            (Money.precise(Double(candidate.bill.cents) / 100, currency: currency, language: language),
             PaybackWording.day(candidate.bill.day, now: now, language: language))
        }
    }

    let accounts: [Account]
    let currency: HomeCurrency
    /// The accounts and bill on screen came from this ledger revision.
    let revision: LedgerRevision?

    var choices: [Choice] { accounts.map { .account($0.id) } + [.no, .later] }
    var single: Account? { accounts.count == 1 ? accounts.first : nil }

    init?(dashboard: Dashboard, answer: CardPurchaseAnswer?, language: AppLanguage = .current) {
        let state = PaypalCardSetting(dashboard: dashboard, answer: answer, language: language)
        guard state.answer == nil, !state.accounts.isEmpty else { return nil }
        accounts = state.accounts
        currency = dashboard.homeCurrency
        revision = dashboard.ledgerRevision
    }

    /// Over it: what may count twice, with one account how many purchases.
    func heading(language: AppLanguage = .current) -> String {
        guard let single else { return Self.monthLine(language: language) }
        return language.string("\(single.candidate.purchases) PayPal purchases may count twice")
    }

    /// Why, and with one account one of its bills. The files don't say that the purchases are on that one.
    func reason(now: Date = .now, language: AppLanguage = .current) -> String {
        guard let single else { return language.string("You paid them by card, and the card’s bill counts too.") }
        let (amount, day) = single.bill(currency: currency, now: now, language: language)
        return language.string("You paid them by card, and the card’s bill counts too, for example \(amount) on \(day) from “\(single.name)”.")
    }

    func question(language: AppLanguage = .current) -> String {
        guard let single else { return Self.whichAccount(language: language) }
        return language.string("Are all cards you use at PayPal paid from “\(single.name)”?")
    }

    /// What an answer does, and when No is the right one. With several accounts No says that itself (`noDetail`).
    func notes(language: AppLanguage = .current) -> [String] {
        guard single != nil else { return [language.string("Its card bills then count without these purchases.")] }
        return [language.string("Yes: the card bills count without these purchases."),
                language.string("No: if another account pays too, or you also import the card’s own file.")]
    }

    func title(for choice: Choice, language: AppLanguage = .current) -> String {
        switch choice {
        case let .account(id):
            single != nil ? language.string("Yes, count them once") : accounts.first { $0.id == id }?.name ?? id
        case .no: single != nil ? language.string("No") : Self.noAccount(language: language)
        case .later: language.string("Later")
        }
    }

    // MARK: the words Month and the setting share

    static func monthLine(language: AppLanguage = .current) -> String {
        language.string("PayPal purchases may count twice")
    }

    static func whichAccount(language: AppLanguage = .current) -> String {
        language.string("Which account pays for all cards you use at PayPal?")
    }

    static func noAccount(language: AppLanguage = .current) -> String { language.string("Another account, or several") }

    static func noDetail(language: AppLanguage = .current) -> String {
        language.string("Also if you import the card’s own file")
    }
}

nonisolated struct PaypalCardSetting: Equatable, Sendable {
    let accounts: [PaypalCardQuestion.Account]
    let answer: CardPurchaseAnswer?
    let selectedAccountName: String?
    let currency: HomeCurrency
    let revision: LedgerRevision?

    var isVisible: Bool { answer != nil || !accounts.isEmpty }

    init(dashboard: Dashboard, answer: CardPurchaseAnswer?, language: AppLanguage = .current) {
        let names = dashboard.accountNames
        let known = CardPurchaseAnswer.Accounts(stored: names.keys, counting: dashboard.countingAccounts)
        self.answer = answer?.kept(with: known)
        selectedAccountName = self.answer?.accountID.flatMap { names[$0] }
        currency = dashboard.homeCurrency
        revision = dashboard.ledgerRevision
        accounts = (dashboard.paypalCard ?? []).compactMap { candidate in
            guard known.stored.contains(candidate.account), let name = names[candidate.account],
                  candidate.purchases > 0, candidate.cents > 0, candidate.bill.cents > 0 else { return nil }
            return PaypalCardQuestion.Account(candidate: candidate, name: name)
        }.sorted { left, right in
            let order = left.name.compare(right.name, options: [.caseInsensitive], locale: language.locale)
            return order == .orderedSame ? left.id < right.id : order == .orderedAscending
        }
    }

    /// What the row says under its name.
    func state(language: AppLanguage = .current) -> String {
        if let selectedAccountName { return language.string("Paid from “\(selectedAccountName)”") }
        return answer == .no ? language.string("Off: the card bill counts in full")
            : language.string("Not answered: the card bill counts in full")
    }

    struct Option: Equatable, Identifiable, Sendable {
        /// nil: another account, or several.
        let account: String?
        let title: String
        var detail: String? = nil
        let isChosen: Bool
        var id: String { account ?? "" }
        var choice: PaypalCardQuestion.Choice { account.map { .account($0) } ?? .no }
    }

    /// The accounts with a card bill, the chosen one also without, and none.
    func options(now: Date = .now, language: AppLanguage = .current) -> [Option] {
        var options = accounts.map {
            Option(account: $0.id, title: $0.name, detail: $0.billLine(currency: currency, now: now, language: language),
                   isChosen: $0.id == answer?.accountID)
        }
        if let id = answer?.accountID, let selectedAccountName, !accounts.contains(where: { $0.id == id }) {
            options.insert(Option(account: id, title: selectedAccountName, isChosen: true), at: 0)
        }
        return options + [Option(account: nil, title: PaypalCardQuestion.noAccount(language: language),
                                 detail: PaypalCardQuestion.noDetail(language: language), isChosen: answer == .no)]
    }

    static func title(language: AppLanguage = .current) -> String { language.string("PayPal purchases by card") }

    static func explanation(language: AppLanguage = .current) -> String {
        language.string("If you choose an account, its card bills count without what you paid by card at PayPal. Otherwise both count in full.")
    }
}

nonisolated enum PaypalCardAnswerError: LocalizedError {
    case changed

    var errorDescription: String? { String(localized: "The data changed. Please answer again.") }
}

extension DashboardStore {
    var paypalCardQuestion: PaypalCardQuestion? {
        guard !isSample, let phone, let dashboard else { return nil }
        return PaypalCardQuestion(dashboard: dashboard, answer: phone.cardPurchaseAnswer)
    }

    var paypalCardSetting: PaypalCardSetting? {
        guard !isSample, let phone, let dashboard else { return nil }
        let setting = PaypalCardSetting(dashboard: dashboard, answer: phone.cardPurchaseAnswer)
        return setting.isVisible ? setting : nil
    }

    /// An answer to numbers that changed meanwhile isn't taken: the new ones come on screen, so it can be given again.
    func answerPaypalCard(_ choice: PaypalCardQuestion.Choice, matching revision: LedgerRevision?) async throws {
        let id: String?
        switch choice {
        case .later: return
        case .no: id = nil
        case let .account(account): id = account
        }
        guard let phone else { throw PaypalCardAnswerError.changed }
        do {
            guard let revision, revision == currentLedgerRevision else { throw BatchChangeError.changed }
            try await phone.answerCardPurchases(paidFrom: id, matching: revision)
        } catch BatchChangeError.changed {
            if phone === self.phone { await reloadAfterTransactionChange() }
            throw PaypalCardAnswerError.changed
        }
        guard phone === self.phone else { return }
        await reloadAfterTransactionChange()
    }
}
