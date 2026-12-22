import SwiftUI

// MARK: - The Accounts tab

/// The Accounts tab's root under its large title: today's total over the accounts as the big chrome number (or that
/// there is none), the graph of the total at each month's end, and the accounts as plain rows, each with today's
/// balance and the way to its page; an account without a balance offers to enter one. Accounts in another currency than
/// the home one are in none of it and named under the graph. Every figure comes from
/// `DashboardStore.accountsTab`.
struct AccountsScreen: View {
    let store: DashboardStore
    let open: (DashboardRoute) -> Void
    let typeBalance: (_ accountID: String, _ purpose: TypedBalanceModel.Purpose) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LookStatus(store: store).padding(.horizontal, LookSpace.margin - 4)
                if let tab = store.accountsTab() {
                    content(tab)
                } else if store.dashboard != nil {
                    Text("Accounts unavailable").font(.system(.body)).foregroundStyle(AresiumColor.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 20).padding(.top, 12)
                        .accessibilityIdentifier("accountsUnavailable")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, LookSpace.section)
        }
        .refreshable { await store.reload() }
        .scrollBounceBehavior(.always)
        .foregroundStyle(AresiumColor.ink)
        .background { AresiumWall() }
        #if DEBUG
        .task(id: store.dashboard == nil) {
            // Screenshots: `-openBankAccount <name>` opens that account's page.
            guard let name = LaunchArguments.value("-openBankAccount"),
                  let row = store.accountsTab()?.rows.first(where: { $0.name == name }) else { return }
            open(.account(row.id))
        }
        #endif
    }

    @ViewBuilder private func content(_ tab: AccountsTab) -> some View {
        VStack(spacing: 6) {
            if let total = tab.total {
                Text("Today on your accounts").font(.system(.subheadline, weight: .medium))
                    .foregroundStyle(AresiumColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .wrapsBetweenWords()
                PageFigure(amount: total)
            } else {
                // No total (the engine gives none): one line in the figure's place, how many balances are known
                // ("2 of 3 known"), or that none is.
                Text(verbatim: tab.known ?? String(localized: "No balance"))
                    .font(.system(.title2, weight: .semibold)).foregroundStyle(AresiumColor.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .wrapsBetweenWords()
            }
        }
        .accessibilityElement(children: .ignore)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(Text("Today on your accounts"))
        .accessibilityValue(Text(verbatim: [tab.total ?? tab.known ?? String(localized: "No balance"), tab.day]
                                    .compactMap { $0 }.joined(separator: ", ")))
        .accessibilityIdentifier("accountsTotal")
        .padding(.horizontal, 20).padding(.top, 12)
        if !tab.graph.points.isEmpty {
            ChromeGraph(graph: tab.graph, identifier: "accountsGraph").padding(.horizontal, 20).padding(.top, 20)
        }
        if let without = tab.without {
            Text(verbatim: without).font(.system(.footnote)).foregroundStyle(AresiumColor.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .wrapsBetweenWords()
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20).padding(.top, 10)
                .accessibilityIdentifier("accountsWithout")
        }
        VStack(spacing: 0) {
            ForEach(Array(tab.rows.enumerated()), id: \.element.id) { index, row in
                // Today's balance, entered: the sheet on today.
                AccountRow(row: row, lined: index > 0, open: { open(.account(row.id)) },
                           typeBalance: { typeBalance(row.id, .enter(day: nil)) })
            }
        }
        .padding(.horizontal, 20).padding(.top, 14)
    }
}

/// An account on the Accounts tab: its name and today's balance with a chevron, the whole row the way to its page; a
/// hairline over every row but the first. Without a balance, in its place the one action that enters one.
private struct AccountRow: View {
    let row: AccountsTab.Row
    let lined: Bool
    let open: () -> Void
    let typeBalance: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        HStack(spacing: 10) {
            layout {
                Text(verbatim: row.name).font(.system(.body))
                    .fixedSize(horizontal: false, vertical: true)
                    .wrapsBetweenWords()
                    .frame(maxWidth: typeSize.isAccessibilitySize ? nil : .infinity, alignment: .leading)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                if let balance = row.balance {
                    Text(verbatim: balance).font(.system(.body, weight: .medium)).monospacedDigit()
                        .fixedSize()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                } else {
                    // Its words stay on one line beside the name; a long name wraps instead.
                    enterBalance.layoutPriority(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").scaledFont(11, weight: .bold)
                .foregroundStyle(AresiumColor.rowChevron)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 56)
        .background {
            // The row's own button under its words, so "Enter balance" on it stays a button of its own.
            Button(action: open) { Rectangle().fill(.clear).contentShape(Rectangle()) }
                .buttonStyle(LookPressStyle())
                .accessibilityLabel(Text(verbatim: row.spoken))
                .accessibilityIdentifier("account-\(row.id)")
        }
        .overlay(alignment: .top) {
            if lined {
                Rectangle().fill(AresiumColor.rowLine).frame(height: 0.5).accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var enterBalance: some View {
        Button(action: typeBalance) {
            Text("Enter balance").font(.system(.body, weight: .medium)).foregroundStyle(AresiumColor.link)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: [row.name, String(localized: "Enter balance")].joined(separator: ", ")))
        .accessibilityIdentifier("enterBalance-\(row.id)")
    }
}

// MARK: - An account's page

/// One account over the months (`DashboardStore.accountPage`): its name at the top with Edit where it has a typed
/// balance; its balance at the chosen month's end as a smaller chrome number with when that is, the month's change and
/// where the balance comes from; the graph of its balance at each month's end with the month marked; and the months to
/// choose from with its balance at each one's end. Choosing a month (in the list or on the graph) changes the page in
/// place.
struct AccountPageScreen: View {
    let id: String
    let store: DashboardStore
    /// The typed-balance sheet for an account: to edit the saved balance, or to enter one for a day.
    let typeBalance: (_ accountID: String, _ purpose: TypedBalanceModel.Purpose) -> Void
    let back: () -> Void
    /// The month the page shows; nil: today's (`accountPage`).
    @State private var month: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var chosenMonth

    init(id: String, month: String?, store: DashboardStore,
         typeBalance: @escaping (_ accountID: String, _ purpose: TypedBalanceModel.Purpose) -> Void,
         back: @escaping () -> Void) {
        self.id = id
        self.store = store
        self.typeBalance = typeBalance
        self.back = back
        _month = State(initialValue: month)
    }

    var body: some View {
        if let page = store.accountPage(id, month: month) {
            ChromePage(title: page.name, action: edit(page), store: store, back: back) {
                content(page)
            }
            .sensoryFeedback(.selection, trigger: page.month)
        } else {
            ChromePage(title: store.dashboard?.accountNames[id] ?? String(localized: "Account"), store: store,
                       back: back) {
                Text("Accounts unavailable").font(.system(.body)).foregroundStyle(AresiumColor.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20).padding(.top, 40)
            }
        }
    }

    /// Edit, for an account with a typed balance: the sheet on the saved balance, where it is changed or removed.
    private func edit(_ page: BankAccountPage) -> ChromePageAction? {
        guard page.editsTypedBalance else { return nil }
        return ChromePageAction(title: String(localized: "Edit"), identifier: "editBalance") { typeBalance(id, .edit) }
    }

    private func content(_ page: BankAccountPage) -> some View {
        VStack(spacing: 0) {
            AccountFigure(page: page, reduceMotion: reduceMotion).padding(.top, 16)
            if page.offersBalanceEntry {
                // The chosen month's balance, typed: the sheet's date on the month's end.
                Button { typeBalance(id, .enter(day: page.balanceDay)) } label: {
                    QuietLink(title: String(localized: "Enter balance"), ink: AresiumColor.link)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("enterBalance")
            }
            if !page.graph.points.isEmpty {
                ChromeGraph(graph: page.graph, choose: { index in
                    if page.keys.indices.contains(index) { choose(page.keys[index]) }
                }, identifier: "accountGraph")
                .padding(.horizontal, 20).padding(.top, 22)
            }
            if !page.months.isEmpty {
                Text("Months").font(.system(.title2, weight: .bold)).tracking(-0.2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 36).padding(.top, 34).padding(.bottom, 8)
                MonthList(months: page.months, chosen: page.month, namespace: chosenMonth, identifier: "accountMonths") {
                    choose($0)
                }
                .padding(.top, 6).padding(.horizontal, 20)
                if let day = page.earlierBalanceDay {
                    // The month before the first known balance: once typed, the list goes on to that month.
                    Button { typeBalance(id, .enter(day: day)) } label: {
                        Text("Enter earlier balance").font(.system(.body, weight: .medium))
                            .foregroundStyle(AresiumColor.link)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(LookPressStyle())
                    .padding(.horizontal, 36).padding(.top, 4)
                    .accessibilityIdentifier("enterEarlierBalance")
                }
            }
        }
    }

    private func choose(_ key: String) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) { month = key }
    }
}

/// The chosen month's balance as a smaller chrome number (no sign above 0) and one line, when it is ("End of November
/// 2026", "Today"); without a balance, that there is none.
private struct AccountFigure: View {
    let page: BankAccountPage
    let reduceMotion: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    var body: some View {
        VStack(spacing: 6) {
            Group {
                if let balance = page.balance {
                    ViewThatFits(in: .horizontal) {
                        ForEach([1.0, 0.8, 0.62, 0.48], id: \.self) { step in
                            ChromeFigure(hero: MonthRoot.Hero(balance), size: 60 * min(scale, 1.3) * step,
                                         reduceMotion: reduceMotion)
                        }
                    }
                } else {
                    Text("No balance").font(.system(.title, weight: .semibold)).foregroundStyle(AresiumColor.muted)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 20)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: page.when))
            .accessibilityValue(Text(verbatim: page.balance ?? String(localized: "No balance")))
            .accessibilityIdentifier("accountBalance")
            if !page.listsChosenMonth {      // else the chosen row of the month list below names it, with the balance
                Text(verbatim: page.when).font(.system(.body, weight: .medium)).foregroundStyle(AresiumColor.label)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .wrapsBetweenWords()
                    .padding(.horizontal, 20).padding(.top, 6)
                    .accessibilityHidden(true)
            }
        }
    }
}
