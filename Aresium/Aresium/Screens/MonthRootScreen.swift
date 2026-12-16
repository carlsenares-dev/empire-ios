import SwiftUI

/// What the Month screen does that only its place knows: where its rows lead and its notices' actions, passed in by
/// the screen that shows it.
struct MonthRootActions {
    /// A row's page or a link's, pushed on the dashboard's stack.
    let open: (DashboardRoute) -> Void
    let chooseCategories: () -> Void
    let reviewPayments: () -> Void
    let openImports: () -> Void
    let openSettings: () -> Void
    /// The band at the end: Wine on, or off back to the appearance chosen before; nil: the band is only the word (Look
    /// around changes no setting).
    let band: (() -> Void)?
}

/// The Month screen: the month's name with the menu of months, the statement on the silver panel, the links and notes
/// under it, the notices, Expenses and Income, what was not counted, All payments, and the band at the very end.
/// Every figure comes from `DashboardStore.monthRoot`.
struct MonthRootScreen: View {
    let store: DashboardStore
    let paymentsToCheck: Int
    /// The import button's menu; nil while there is none (the bundled sample has its own action).
    let imports: ScreenHeader.Import?
    /// VoiceOver's drop point for files is the title's.
    var dropPoint = false
    /// The window shows Wine (the band's words say what a tap does).
    let wine: Bool
    /// Changes each time a link leads here (`DashboardCover.monthRootLinks`): the screen then shows its top.
    var toTop = 0
    let actions: MonthRootActions
    /// Look around's way out, "Done" at the top's start; nil in the person's own app.
    var leave: (() -> Void)? = nil
    @Environment(\.windowLook) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let root = store.monthRoot(paymentsToCheck: paymentsToCheck)
        ScrollViewReader { proxy in
            WordmarkScrollView {
                content(root, proxy: proxy)
                    .padding(.horizontal, LookSpace.margin)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(Self.top)
            } band: { width in
                band(width: width)
            }
            .refreshable { await store.reload() }
            .scrollBounceBehavior(.always)
            // The buttons stay at the top; what scrolls goes under them on the ground, fading out above it.
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    toolbar
                    LookStatus(store: store)
                }
                .background(alignment: .top) { HeaderGround() }
            }
            .onChange(of: toTop) { proxy.scrollTo(Self.top, anchor: .top) }
            #if DEBUG
            .task(id: store.dashboard == nil) {
                guard store.dashboard != nil else { return }
                // Screenshots: `-scrollToEnd` (the band), `-scrollToSection expenses|income`.
                try? await Task.sleep(for: .milliseconds(300))
                if LaunchArguments.current.contains("-scrollToEnd") { proxy.scrollToWordmark() }
                if let section = LaunchArguments.value("-scrollToSection") { proxy.scrollTo(section, anchor: .top) }
            }
            #endif
        }
        .foregroundStyle(AresiumColor.ink)
        .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
        // A container of its own, so its buttons keep their names (on the whole screen the name would replace theirs).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monthRoot")
    }

    /// The content's top, where a link shows the screen from.
    private static let top = "monthRootTop"

    // MARK: - the parts, top to bottom

    /// The root's own buttons: import and Settings, in steel at the top's end; in Look around "Done" at its start.
    private var toolbar: some View {
        HStack(spacing: 4) {
            if let leave {
                Button(action: leave) {
                    Text("Done", tableName: "Shared").aresiumType(.bodyStrong)
                        .padding(.horizontal, 12).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("endLookAround")
            }
            Spacer(minLength: 0)
            if let imports { ImportTray(imports: imports) }
            Button(action: actions.openSettings) {
                Image(systemName: "gearshape").font(.system(size: 19, weight: .medium))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Settings"))
        }
        .foregroundStyle(AresiumColor.steel)
        .padding(.horizontal, LookSpace.margin - 12)
    }

    @ViewBuilder private func content(_ root: MonthRoot, proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !root.title.isEmpty { title(root) }
            if let message = root.emptyMessage {
                LookText(message, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
            }
            if let caption = root.caption {
                LookText(caption, .note, ink: AresiumColor.ink2).padding(.top, 16)
                    .accessibilityIdentifier("monthCaption")
            }
            if let statement = root.statement {
                MonthStatement(figures: statement, running: root.running,
                               openIncome: { scroll(proxy, to: "income") },
                               openExpenses: { scroll(proxy, to: "expenses") })
                    .padding(.top, root.caption == nil ? 20 : 8)
            }
            links(root).padding(.top, 8)
            ForEach(root.paybackNotes) { note in
                LookText(note.text, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                    .accessibilityIdentifier("paybackNote-\(note.side.rawValue)")
            }
            if !root.notices.isEmpty {
                VStack(spacing: 12) {
                    ForEach(root.notices) { notice in
                        LookNotice(title: notice.title(), line: notice.line(), action: notice.action()) {
                            act(on: notice)
                        }
                        .accessibilityIdentifier(notice.id)
                    }
                }
                .padding(.top, 24)
            }
            if root.key != nil {
                expenses(root.expenses).id("expenses").padding(.top, LookSpace.section)
                income(root.income).id("income").padding(.top, LookSpace.section)
                notCounted(root)
                if root.showsAllPayments, let key = root.key {
                    LookLink(title: MonthRootWording.allPayments()) { actions.open(.allPayments(month: key)) }
                        .accessibilityIdentifier("allPayments")
                        .padding(.top, 24)
                }
            }
        }
    }

    /// The month's name in the Title style; with more than one month, the menu of them, newest first.
    @ViewBuilder private func title(_ root: MonthRoot) -> some View {
        let words = LookText(root.title, .title).fixedSize(horizontal: false, vertical: true)
            .modifier(FileDropPoint(on: dropPoint))
        if root.menu.isEmpty {
            words.accessibilityAddTraits(.isHeader)
        } else {
            Menu {
                if root.newest != nil {
                    Button { show { store.showNewestMonth() } } label: {
                        Label(MonthRootWording.newestMonth(), systemImage: "arrow.up.to.line")
                    }
                    .accessibilityIdentifier("newestMonth")
                    Divider()
                }
                ForEach(root.menu) { month in
                    Button { show { store.showCurrent(month: month.key) } } label: {
                        if month.key == root.key {
                            Label(month.title, systemImage: "checkmark")
                        } else {
                            Text(verbatim: month.title)
                        }
                    }
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    words
                    MenuMark()
                }
                .contentShape(Rectangle())
                .frame(minHeight: 44, alignment: .leading)
            }
            .buttonStyle(.plain)
            .menuOrder(.fixed)
            .accessibilityLabel(Text(verbatim: root.title))
            .accessibilityHint(Text("Choose a month"))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("monthMenu")
        }
    }

    /// Under the statement: the other month, the accounts; side by side while they fit. Where the engine's accounts
    /// check failed, "Accounts unavailable" in place of the link, as the Numbers screen says.
    @ViewBuilder private func links(_ root: MonthRoot) -> some View {
        let other = root.otherMonth.map { month in
            LookLink(title: month.title, fills: false) { show { store.showCurrent(month: month.key) } }
                .accessibilityIdentifier("otherMonth")
        }
        let accounts = root.key != nil && root.accounts != .none
        if other != nil || accounts {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 32) {
                    other.fixedSize()
                    if accounts { accountsLink(root).fixedSize() }
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: 0) {
                    other
                    if accounts { accountsLink(root) }
                }
            }
        }
    }

    @ViewBuilder private func accountsLink(_ root: MonthRoot) -> some View {
        if let key = root.key {
            switch root.accounts {
            case .month:
                LookLink(title: String(localized: "Accounts"), fills: false) { actions.open(.monthAccounts(month: key)) }
                    .accessibilityIdentifier("accountsLink")
            case .unavailable:
                LookText(String(localized: "Accounts unavailable"), ink: AresiumColor.ink2)
                    .frame(minHeight: 44, alignment: .leading)
                    .accessibilityIdentifier("accountsUnavailable")
            case .none:
                EmptyView()
            }
        }
    }

    @ViewBuilder private func expenses(_ section: MonthRoot.Section) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let empty = section.empty {
                // No category with money: the line, then Cash where there is cash, as today's list has it.
                LookSectionHead(String(localized: "Expenses")).padding(.bottom, 8)
                LookText(empty, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                if !section.rows.isEmpty {
                    LookTable(rows: section.rows.map(tableRow)) { open($0, in: section) }.padding(.top, 8)
                }
            } else {
                LookTable(rows: section.rows.map(tableRow), title: String(localized: "Expenses"),
                          shareHead: MonthRootWording.share(), amountHead: MonthRootWording.amount()) { open($0, in: section) }
            }
            if let note = section.note {
                LookText(note, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .accessibilityIdentifier("overlapNote")
            }
        }
    }

    @ViewBuilder private func income(_ section: MonthRoot.Section) -> some View {
        if let empty = section.empty {
            VStack(alignment: .leading, spacing: 8) {
                LookSectionHead(String(localized: "Income"))
                LookText(empty, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            LookTable(rows: section.rows.map(tableRow), title: String(localized: "Income")) { open($0, in: section) }
        }
    }

    @ViewBuilder private func notCounted(_ root: MonthRoot) -> some View {
        if let key = root.key, !root.notCounted.isEmpty || root.foreignCurrency != nil {
            LookTable(rows: notCountedRows(root), title: String(localized: "Not counted")) { row in
                switch row.id {
                case .foreignCurrency:
                    actions.open(store.foreignCurrencyRoute(month: key, side: .expenses))
                case let .list(name):
                    if let shown = root.notCounted.first(where: { $0.category.name == name }) {
                        actions.open(store.notCountedRoute(shown, month: key, side: .expenses))
                    }
                }
            }
            .padding(.top, LookSpace.section)
        }
    }

    /// A row of Not counted: a list of savings or own transfers by its category's name, or foreign currency, which no
    /// category's name can stand for.
    private enum NotCountedID: Hashable {
        case list(String)
        case foreignCurrency
    }

    /// Not counted's rows: savings and own transfers in ink 2 (they count in no total), then foreign currency with
    /// each currency's sum in its own currency.
    private func notCountedRows(_ root: MonthRoot) -> [LookTableRow<NotCountedID>] {
        var rows = root.notCounted.map { row in
            LookTableRow(id: NotCountedID.list(row.category.name), symbol: CategorySymbol.name(for: row.category.icon),
                         name: row.category.shownName, detail: row.caption(), amount: Money.total(row.amount),
                         amountInk: AresiumColor.ink2, identifier: "notCounted-\(row.meaning)")
        }
        if let foreign = root.foreignCurrency {
            let tile = ForeignCurrencyRow.tile()
            rows.append(LookTableRow(id: NotCountedID.foreignCurrency, symbol: CategorySymbol.name(for: tile.icon),
                                     name: ForeignCurrencyRow.title(), detail: ForeignCurrencyRow.caption(),
                                     amount: foreign.sums.map { $0.text() }.joined(separator: "\n"),
                                     amountInk: AresiumColor.ink2, identifier: "notCounted-foreignCurrency"))
        }
        return rows
    }

    /// The band: "ARESIUM" across the width in ink; a tap turns Wine on, or off again.
    @ViewBuilder private func band(width: CGFloat) -> some View {
        let word = WordmarkBand(word: "Aresium", width: width, fill: WordmarkBand.fill(ink: AresiumColor.ink.color(look)),
                                face: .sfPro)
        if let action = actions.band {
            Button(action: action) { word.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(wine ? "Turn Wine off" : "Turn Wine on"))
                .accessibilityIdentifier("band")
        } else {
            word.accessibilityIdentifier("band")
        }
    }

    // MARK: - actions

    private func tableRow(_ row: MonthRoot.Row) -> LookTableRow<MonthRoot.Row.ID> {
        LookTableRow(id: row.id, symbol: row.symbol, name: row.name, detail: row.detail, share: row.share,
                     amount: row.amount, identifier: row.identifier)
    }

    private func open(_ row: LookTableRow<MonthRoot.Row.ID>, in section: MonthRoot.Section) {
        if let shown = section.rows.first(where: { $0.id == row.id }) { actions.open(shown.route) }
    }

    private func act(on notice: MonthRoot.Notice) {
        switch notice {
        case .chooseCategories: actions.chooseCategories()
        case .paymentsToCheck: actions.reviewPayments()
        case .everyImportLeftOut: actions.openImports()
        }
    }

    /// Another month in place, its numbers changing at once (a fade with Reduce Motion).
    private func show(_ change: () -> Void) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.35)) { change() }
    }

    private func scroll(_ proxy: ScrollViewProxy, to id: String) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.35)) { proxy.scrollTo(id, anchor: .top) }
    }
}

/// The ground under the Month screen's buttons: the page's own ground up to the screen's top edge, then a short fade
/// to clear, so a row scrolled under the buttons goes out of sight softly, with no bar or line. A plain gradient: no
/// mask, no shadow, no material.
private struct HeaderGround: View {
    @Environment(\.windowLook) private var look
    /// How far below the buttons the fade reaches.
    private static let fade: CGFloat = 16

    var body: some View {
        let ground = AresiumColor.ground.color(look)
        VStack(spacing: 0) {
            Rectangle().fill(ground)
            LinearGradient(colors: [ground, ground.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.fade)
        }
        .padding(.bottom, -Self.fade)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The menu's mark beside the title: a chevron in ink 3, a mark only.
private struct MenuMark: View {
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 17

    var body: some View {
        Image(systemName: "chevron.down").font(.system(size: min(size, 34), weight: .bold))
            .foregroundStyle(AresiumColor.ink3)
            .accessibilityHidden(true)
    }
}

/// The import button: the tray, its menu (Choose file, Scan receipt, …); a spinner while an import runs. The bundled
/// sample has no menu, only the action that says it cannot import.
private struct ImportTray: View {
    let imports: ScreenHeader.Import

    var body: some View {
        Group {
            if let choices = imports.choices {
                ImportMenu(choices: choices) { icon }
                    .buttonStyle(.plain)
                    .accessibilityLabel(imports.store.isBusy ? Text("Importing bank files") : Text("Import"))
            } else {
                Button { imports.store.showSampleUnavailable() } label: { icon }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Import bank files"))
            }
        }
        .disabled(imports.store.isBusy)
        .accessibilityIdentifier("importButton")
    }

    private var icon: some View {
        Group {
            if imports.store.isBusy { ProgressView().tint(AresiumColor.steel) }
            else { Image(systemName: "tray.and.arrow.down").font(.system(size: 19, weight: .medium)) }
        }
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
}

/// The statement on the silver panel: Income and Expenses (a tap shows their section), the rule that means "sum", the
/// result as the one large figure. While the month runs: no rule, and the result as a row like the others. At the
/// accessibility sizes the labels go above their amounts.
struct MonthStatement: View {
    let figures: StatementFigures
    let running: Bool
    let openIncome: () -> Void
    let openExpenses: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: openIncome) { line(String(localized: "Income"), figures.income) }
                .buttonStyle(LookPressStyle(pressed: Self.pressed))
                .accessibilityIdentifier("statementIncome")
            Button(action: openExpenses) { line(String(localized: "Expenses"), figures.expenses) }
                .buttonStyle(LookPressStyle(pressed: Self.pressed))
                .accessibilityIdentifier("statementExpenses")
            if running {
                line(String(localized: "Result"), figures.result)
                    .accessibilityIdentifier("statementResult")
            } else {
                Rectangle().fill(AresiumColor.ink).frame(height: 1.5).padding(.vertical, 6).accessibilityHidden(true)
                result.accessibilityIdentifier("statementResult")
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .silverPanel()
    }

    /// The pressed row on the panel: a veil of ink, which shows on every part of the sheen.
    private static let pressed = AnyShapeStyle(AresiumColor.ink.opacity(0.08))

    private func line(_ label: String, _ amount: String) -> some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    LookText(label, ink: AresiumColor.ink2OnSilver)
                    LookText(amount, .bodyStrong)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    LookText(label, ink: AresiumColor.ink2OnSilver)
                    Spacer(minLength: 12)
                    LookText(amount, .bodyStrong).contentTransition(.numericText())
                }
                .frame(minHeight: 44)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// "Result" and the figure on one line while they fit; the figure under its label when they don't; in the Title
    /// style where even the figure alone is wider than the panel (a long amount at a large text size). The words never
    /// shrink to fit.
    private var result: some View {
        let label = LookText(String(localized: "Result"), .bodyStrong)
        let figure = LookText(figures.result, .figure).contentTransition(.numericText()).fixedSize()
        return ViewThatFits(in: .horizontal) {
            if !typeSize.isAccessibilitySize {
                HStack(alignment: .firstTextBaseline) {
                    label
                    Spacer(minLength: 12)
                    figure
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                label
                figure
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                label
                LookText(figures.result, .title).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }
}

/// The Month screen's words that have no other home (pure, so tests pin them).
enum MonthRootWording {
    /// The link to the month's payments by day.
    static func allPayments(language: AppLanguage = .current) -> String {
        language.string(LocalizedStringResource("All payments of the month", defaultValue: "All payments"))
    }

    static func newestMonth(language: AppLanguage = .current) -> String { language.string("Newest month") }

    /// The share column's head.
    static func share(language: AppLanguage = .current) -> String { language.string("Share") }

    /// The amount column's head.
    static func amount(language: AppLanguage = .current) -> String { language.string("Amount") }
}
