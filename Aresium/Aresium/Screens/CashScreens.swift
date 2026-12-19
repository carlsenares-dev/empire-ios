import SwiftUI

// MARK: - Add cash

struct CashEntryView: View {
    @Bindable var model: CashEntryModel
    let save: () async -> Void
    @FocusState private var typing: Box?
    private enum Box: String, Hashable { case amount, what }
    /// Where Done above the number pad is, so Save stays clear of it.
    @State private var doneTop: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var chosenDirection
    #if DEBUG
    /// Screenshots: `-openPaidFrom` opens Paid from at once.
    @State private var choosingSource = LaunchArguments.current.contains("-openPaidFrom")
    #else
    @State private var choosingSource = false
    #endif

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Spent | Received as a month's page switches its sides.
                    SideTabs(tabs: [SideTabs.Tab(side: .expenses, title: String(localized: "Spent")),
                                    SideTabs.Tab(side: .income, title: String(localized: "Received"))],
                             chosen: model.direction == .out ? .expenses : .income, namespace: chosenDirection,
                             reduceMotion: reduceMotion, identifier: "cashDirection", label: String(localized: "Spent or received")) { side in
                        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) {
                            model.direction = side == .expenses ? .out : .in
                        }
                    }
                    .padding(.top, 16)
                    Text(model.direction == .out ? "Cash you paid with, when there is no receipt to scan."
                                                 : "Cash you got that never came from your bank: a gift, money from selling something.")
                        .lookFont(13.5).foregroundStyle(AresiumColor.ink2).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4).padding(.top, 12)
                    VStack(spacing: 0) {
                        FieldRow(label: String(localized: "Amount")) {
                            HStack(spacing: 8) {
                                TextField("", text: $model.amountText,
                                          prompt: Text(verbatim: ReceiptAmount.field(0)).foregroundStyle(AresiumColor.muted))
                                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing).lookNumberFont(15)
                                    .accessibilityLabel(Text("Amount"))
                                    .focused($typing, equals: .amount)
                                    .fieldBox { typing = .amount }
                                    .frame(maxWidth: 150)
                                Text(verbatim: ReceiptAmount.euro).lookNumberFont(13, weight: .medium)
                                    .foregroundStyle(AresiumColor.muted)
                            }
                        }
                        SettingsDivider()
                        FieldRow(label: String(localized: "Date")) {
                            DayField(title: String(localized: "Date"), date: $model.date, range: ...Date.now)
                        }
                        SettingsDivider()
                        FieldRow(label: String(localized: "What")) {
                            TextField("", text: $model.what, prompt: Text(model.direction == .out ? "Where or what for"
                                                                                                   : "From whom or what for")
                                        .foregroundStyle(AresiumColor.muted))
                                .textInputAutocapitalization(.sentences)
                                .submitLabel(.done)
                                .accessibilityLabel(Text("What"))
                                .focused($typing, equals: .what)
                                .fieldBox { typing = .what }
                        }
                    }
                    .padding(.top, 20)
                    VStack(spacing: 0) {
                        CategoryMenuRow(selection: $model.category, choices: model.choices,
                                        newCategory: model.newCategory) { await model.createCategory() }
                    }
                    .padding(.top, 20)
                    if model.direction == .out {
                        VStack(spacing: 0) {
                            Button { choosingSource = true } label: {
                                SettingsRow(title: String(localized: "Paid from"), value: model.paidFromName)
                            }
                            .buttonStyle(SettingsRowStyle())
                        }
                        .padding(.top, 20)
                        FormNote(text: String(localized: "Automatic takes it from the latest withdrawal or cash received up to this day."))
                            .padding(.top, 10)
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            bottom.overlay(alignment: .top) { Rectangle().fill(AresiumColor.rowLine).frame(height: 1) }
                .clearOfKeyboardDone(doneTop)
        }
        .numberPadDone(typing == .amount, top: $doneTop) { typing = nil }
        .task(id: model.day) { await model.loadSources() }
        #if DEBUG
        .task {
            // Screenshots: `-typeIn amount|what` puts the cursor in that field once the window shows.
            // Several, comma-separated, move on every 2 s (as Return does).
            let fields = (LaunchArguments.value("-typeIn") ?? "").split(separator: ",").compactMap { Box(rawValue: String($0)) }
            for (index, field) in fields.enumerated() {
                try? await Task.sleep(for: .seconds(index == 0 ? 1 : 2))
                typing = field
            }
        }
        #endif
        .navigationDestination(isPresented: $choosingSource) {
            PaidFromList(sources: { model.sources }, day: model.day, selected: model.paidFrom) { model.paidFrom = $0 }
        }
    }

    private var bottom: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let problem = model.problem { FormProblem(text: problem) }
            else if let missing = model.hint {
                Label { Text(verbatim: missing) } icon: { Image(systemName: "exclamationmark.circle") }
                    .lookFont(13).foregroundStyle(AresiumColor.ink2).padding(.horizontal, 4)
            }
            Button {
                Task { await save() }
            } label: {
                BusyLabel(text: Text("Save"), busy: model.isSaving)
            }
            .buttonStyle(FormButtonStyle(accent: nil, busy: model.isSaving))
            .disabled(!model.canSave && !model.isSaving)
            .allowsHitTesting(!model.isSaving)
        }
        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 10)
    }
}

struct CashEntrySheet: View {
    let model: CashEntryModel
    let saved: (LedgerReceipt) async -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CashEntryView(model: model) {
                guard let entry = await model.save() else { return }
                dismiss()
                await saved(entry)
            }
            .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
            .settingsRowsOnWall()                                   // its fields as rows on the wall, no grouped boxes
            .navigationTitle(model.editing == nil ? Text("Add cash") : Text("Edit entry"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    DiscardingCancel(asks: model.hasChanges,
                                     question: model.editing == nil ? Text("Discard this entry?") : Text("Discard your changes?")) {
                        dismiss()
                    }
                    .disabled(model.isSaving)
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .tint(AresiumColor.ink)
        .presentationBackground(AresiumColor.ground)
        .interactiveDismissDisabled(model.hasChanges)
        .task {
            await model.load()
            #if DEBUG
            // Screenshots: `-cashAmount <text>` types an amount, as if typed (Cancel then asks).
            if let amount = LaunchArguments.value("-cashAmount"), model.amountText.isEmpty { model.amountText = amount }
            #endif
        }
    }
}

extension View {
    /// Import → Add cash: the window while `entry` is set; `saved` after Save.
    func cashEntry(_ entry: Binding<CashEntryModel?>, saved: @escaping (LedgerReceipt) async -> Void) -> some View {
        modifier(CashEntryPresenter(entry: entry, saved: saved))
    }
}

private struct CashEntryPresenter: ViewModifier {
    @Binding var entry: CashEntryModel?
    let saved: (LedgerReceipt) async -> Void

    func body(content: Content) -> some View {
        content.sheet(item: $entry) { model in CashEntrySheet(model: model, saved: saved) }
    }
}

// MARK: - Paid from

/// Paid from: Automatic, or one withdrawal or cash received on or before the day, newest first, each with what it still
/// holds. A tap chooses and goes back.
struct PaidFromList: View {
    /// The choices, read as the list draws (so it follows its model as it loads); nil while they load.
    let sources: () -> [CashSource]?
    /// The payment's day: sources more than `CashPage.lookbackDays` before it wait behind "Show older".
    let day: String
    let selected: String?
    let choose: (String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showsOlder = false

    var body: some View {
        let sources = sources()
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                FormNote(text: String(localized: "Where this cash came from. Automatic takes it from the latest withdrawal or cash received up to this day."))
                    .padding(.top, 16)
                if let sources {
                    let groups = CashPage.split(sources, before: day, selected: selected)
                    SettingsSection(String(localized: "Paid from")) {
                        row(id: nil, title: CashWording.choice(nil), line: nil)
                        ForEach(groups.recent) { source in
                            SettingsDivider()
                            sourceRow(source)
                        }
                        if !groups.older.isEmpty {
                            if showsOlder {
                                ForEach(groups.older) { source in
                                    SettingsDivider()
                                    sourceRow(source)
                                }
                            } else {
                                SettingsDivider()
                                Button { showsOlder = true } label: {
                                    HStack {
                                        Text("Show older").lookFont(15, weight: .medium).foregroundStyle(AresiumColor.ink2)
                                        Spacer()
                                        Text(verbatim: "\(groups.older.count)").lookNumberFont(13).foregroundStyle(AresiumColor.muted)
                                    }
                                    .frame(minHeight: 50).padding(.horizontal, 16).contentShape(Rectangle())
                                }
                                .buttonStyle(SettingsRowStyle())
                            }
                        }
                    }
                    if sources.isEmpty {
                        Text("No withdrawal or cash received on or before this day yet.")
                            .lookFont(13.5).foregroundStyle(AresiumColor.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4).padding(.top, 14)
                    }
                } else {
                    ProgressView().tint(AresiumColor.ink2).frame(maxWidth: .infinity).padding(30)
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
        .settingsRowsOnWall()                                   // its choices as rows on the wall, as the cash page's
        .navigationTitle(Text("Paid from")).navigationBarTitleDisplayMode(.inline)
    }

    private func sourceRow(_ source: CashSource) -> some View {
        row(id: source.id, title: CashWording.choice(source),
            line: [source.place, CashWording.left(source.left)].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    private func row(id: String?, title: String, line: String?) -> some View {
        Button {
            choose(id)
            dismiss()
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title).lookFont(15, weight: .medium).foregroundStyle(AresiumColor.ink)
                    if let line {
                        Text(verbatim: line).lookFont(12.5).foregroundStyle(AresiumColor.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 12)
                if id == selected {
                    Image(systemName: "checkmark").scaledFont(14, weight: .semibold).foregroundStyle(AresiumColor.ink)
                }
            }
            .frame(minHeight: line == nil ? 50 : 58).padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsRowStyle())
        .accessibilityAddTraits(id == selected ? .isSelected : [])
    }
}

// MARK: - the Cash page

/// What the Cash page opens besides its rows' pages: Add cash, or the page of a movement the dashboard lists nowhere.
private enum CashSheet: Identifiable {
    case receipt(String)
    case add(ReceiptDirection)

    var id: String {
        switch self {
        case .receipt(let id): "receipt:" + id
        case .add(let direction): "add:" + direction.rawValue
        }
    }
}

struct CashScreen: View {
    let month: String
    let store: DashboardStore
    let palette: Palette
    let band: AresiumBand
    /// The rows' long press and swipe (`DashboardStack.shortcuts`): off while the tour holds the screen.
    var shortcuts = true
    /// Shows a name's page on the dashboard's stack: a row's swipe or long press, a page's "All from <name>" (once the
    /// page has closed).
    var pick: (DashboardRoute) -> Void = { _ in }
    @State private var sheet: CashSheet?
    /// The row whose page is open (`paymentListSheets`).
    @State private var opened: Transaction?
    @State private var menu = PaymentRowMenu()
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var page: CashPage? { store.dashboard?.cash.map(CashPage.init) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    let movements = page?.movements(in: month) ?? []
                    if movements.isEmpty {
                        EmptyMessage(text: String(localized: "No cash this month."), palette: palette)
                        Text("Withdrawals from your bank, cash you received and what you paid with it show here.")
                            .lookFont(13.5).foregroundStyle(AresiumColor.ink2).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.top, -14)
                        buttons.padding(.top, 22)
                    } else {
                        numbers(page?.month(month) ?? .none)
                        buttons.padding(.top, 18)
                        let lines = store.cashRows(movements)
                        #if DEBUG
                        let swiped = lines.debugSwipe()
                        #else
                        let swiped: (id: String, points: CGFloat)? = nil
                        #endif
                        let days = lines.map { String($0.movement.date.prefix(10)) }
                        LazyVStack(spacing: 0) {
                            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                                if let day = PaymentDays.heading(at: index, days: days) {
                                    PaymentDayHeading(date: day).padding(.top, index == 0 ? 0 : 12)
                                }
                                if let transaction = line.transaction {
                                    PaymentRow(transaction: transaction, store: store, menu: menu, shortcuts: shortcuts,
                                               allFrom: pick, shownAt: swiped?.id == line.id ? swiped?.points : nil,
                                               open: { opened = $0 }) {
                                        CashMovementRow(movement: line.movement, page: page, palette: palette)
                                    }
                                } else {
                                    Button { open(line) } label: {
                                        CashMovementRow(movement: line.movement, page: page, palette: palette)
                                    }
                                    .buttonStyle(LookPressStyle())
                                }
                            }
                        }
                        .padding(.top, 14)
                    }
                }
                .padding(.horizontal, LookSpace.margin).padding(.top, 6)
            }
            .refreshable { await store.reload() }.scrollBounceBehavior(.always)
            .closesRowSwipe($menu.openRow)
        }
        .paymentListSheets(menu, store: store, palette: palette, selection: $opened, pick: pick)
        .sheet(item: $sheet) { sheet in
            if let phone = store.phone {
                switch sheet {
                case .receipt(let id):
                    ReceiptPageSheet(model: ReceiptPageModel(id: id, phone: phone) {
                        await store.reloadAfterTransactionChange()
                    }, palette: palette)
                case .add(let direction):
                    CashEntrySheet(model: CashEntryModel(direction: direction, phone: phone,
                                                         today: Self.day(in: month))) { _ in
                        await store.reloadAfterTransactionChange()
                    }
                }
            }
        }
        #if DEBUG
        .task {
            // Screenshots: `-addCash spent|received` opens Add cash from the page; `-cashOpen <text>` the movement whose
            // place contains the text.
            switch LaunchArguments.value("-addCash") {
            case "spent": sheet = .add(.out)
            case "received": sheet = .add(.in)
            default: break
            }
            if let text = LaunchArguments.value("-cashOpen") {
                for _ in 0..<40 where store.dashboard == nil { try? await Task.sleep(for: .milliseconds(100)) }
                if let line = store.cashRows(page?.movements(in: month) ?? [])
                    .first(where: { $0.movement.place.localizedCaseInsensitiveContains(text) }) {
                    open(line)
                }
            }
        }
        #endif
    }

    /// The month's numbers: the part of the withdrawals without a receipt first (in the withdrawals' category too) as the page's total
    /// (`ChromeTotal`), then withdrawn, received and spent, on the wall.
    private func numbers(_ tally: CashMonth) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ChromeTotal(amount: Money.precise(tally.unaccounted), caption: CashWording.unaccounted(),
                        reduceMotion: reduceMotion)
            LookText(String(localized: "The part of the withdrawals that no receipt or entry covers: still in your wallet, or spent without a receipt."), .note, ink: AresiumColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                                      : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
            // Whenever the figure is not just the withdrawn amount (`CashMonth.showsBreakdown`): cash came in or went
            // out, or a later month's receipt covers part of the withdrawal.
            if tally.showsBreakdown {
                layout {
                    stat(CashWording.withdrawn(), tally.withdrawn)
                    stat(CashWording.received(), tally.received)
                    stat(CashWording.spent(), tally.spent)
                }
                .padding(.top, 16)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func stat(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LookText(label, .note, ink: AresiumColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
            LookText(Money.precise(value), .bodyStrong).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Add spending and Add received cash: plain steel words side by side, one above the other where both do not fit.
    private var buttons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 24) { addSpending; addReceived; Spacer(minLength: 0) }
            VStack(alignment: .leading, spacing: 0) { addSpending; addReceived }
        }
        .buttonStyle(CashWordStyle())
        .disabled(store.phone == nil)
    }

    private var addSpending: some View {
        Button { sheet = .add(.out) } label: { Label("Add spending", systemImage: "minus") }
    }

    private var addReceived: some View {
        Button { sheet = .add(.in) } label: { Label("Add received cash", systemImage: "plus") }
    }

    /// A row's page: the dashboard row's (a withdrawal's payment page, a receipt's or entry's page), else the receipt's.
    private func open(_ line: CashMovementLine) {
        if let transaction = line.transaction { opened = transaction }
        else if line.movement.kind != .withdrawal { sheet = .receipt(line.movement.id) }
    }

    /// A new entry from a month's page starts on that month's last day up to today.
    static func day(in month: String, today: Date = .now) -> Date {
        guard let first = ReceiptDay.date(month + "-01"),
              let next = ReceiptDay.calendar.date(byAdding: .month, value: 1, to: first),
              let last = ReceiptDay.calendar.date(byAdding: .day, value: -1, to: next) else { return today }
        return min(last, today)
    }
}

#if DEBUG
extension Array where Element == CashMovementLine {
    /// Screenshots: `-sampleSwipe <points> -swipeRow <text>` on the Cash page: the first movement with a dashboard row
    /// whose place contains the text, and how far left it shows.
    func debugSwipe() -> (id: String, points: CGFloat)? {
        guard let points = LaunchArguments.value("-sampleSwipe").flatMap(Double.init) else { return nil }
        let text = LaunchArguments.value("-swipeRow") ?? ""
        guard let line = first(where: {
            $0.transaction != nil && (text.isEmpty || $0.movement.place.localizedCaseInsensitiveContains(text))
        }) else { return nil }
        return (line.id, CGFloat(points))
    }
}
#endif

/// A word that adds to the page (Add spending): steel, no box, 44 pt to tap, faded while pressed or off.
private struct CashWordStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Word(configuration: configuration)
    }

    private struct Word: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(.system(.body, weight: .medium))
                .foregroundStyle(enabled ? AresiumColor.steel : AresiumColor.dim)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .opacity(configuration.isPressed ? 0.5 : 1)
        }
    }
}

/// One movement of the wallet as the payment rows (`LookPaymentLabel`): the cash symbol, where (or what), its kind and
/// category, what a source still holds or where a payment came from, and the amount from the wallet's side in ink. The
/// list's day headings give the day; VoiceOver reads the row as one, the day included (`PaymentRowSpeech`).
struct CashMovementRow: View {
    let movement: CashMovement
    let page: CashPage?
    let palette: Palette
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var symbolDrop: CGFloat = 6

    var body: some View {
        let large = typeSize.isAccessibilitySize
        let drop = symbolDrop
        HStack(alignment: large ? .top : .firstTextBaseline, spacing: 12) {
            LookSymbol(name: "banknote")
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + drop }
            VStack(alignment: .leading, spacing: 2) {
                LookText(CashWording.title(movement)).lineLimit(large ? 3 : 1)
                LookText(line, .note, ink: AresiumColor.ink2).lineLimit(large ? 4 : 1)
                if let second {
                    // "Aus dem erhaltenen Bargeld vom 3. Okt." needs a second line on a narrow iPhone.
                    LookText(second, .note, ink: AresiumColor.ink2).lineLimit(large ? 4 : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if large { amount.padding(.top, 2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !large { amount }
        }
        .padding(.vertical, large ? 12 : 8)
        .frame(minHeight: LookSpace.row)
        .rowGround()            // the swipe slides the row over its actions
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: PaymentRowSpeech.label(
            title: CashWording.title(movement), day: DayPageWording.title(String(movement.date.prefix(10))),
            line: [line, second].compactMap { $0 }.joined(separator: ", "), marks: [],
            amount: Money.transaction(movement.amount))))
    }

    /// Its kind and category (`CashWording.line`).
    private var line: String { CashWording.line(movement.kind, category: movement.category) }

    /// A source: what it still holds; a payment out: where it came from.
    private var second: String? {
        if movement.isSource { return movement.left.map { CashWording.left($0) } }
        return page.flatMap { CashWording.paidFrom(movement, in: $0) }
    }

    private var amount: some View {
        LookText(Money.transaction(movement.amount), .bodyStrong).monospacedDigit().fixedSize()
    }
}

/// The Cash page in Overview: the months with cash, newest first, each with what is not accounted for.
struct CashMonthsScreen: View {
    let store: DashboardStore
    let palette: Palette
    let band: AresiumBand
    let pick: (DashboardRoute) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    let page = store.dashboard?.cash.map(CashPage.init)
                    ForEach(page?.monthKeys ?? [], id: \.self) { key in
                        Button { pick(DashboardRoute(category: "", side: .expenses, month: key, cash: true)) } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(verbatim: store.monthTitle(key)).lookFont(14.5, weight: .semibold)
                                    Text(verbatim: CashRowWording.monthLine(page?.month(key) ?? .none))
                                        .lookFont(12.5).foregroundStyle(AresiumColor.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "chevron.right").scaledFont(11, weight: .medium)
                                    .foregroundStyle(AresiumColor.muted)
                            }
                            .foregroundStyle(AresiumColor.ink).padding(.horizontal, 12).padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if page?.monthKeys.isEmpty ?? true {
                        EmptyMessage(text: String(localized: "No cash yet."), palette: palette)
                    }
                }
                .padding(.horizontal, 12).padding(.top, 8)
            }
            .refreshable { await store.reload() }.scrollBounceBehavior(.always)
        }
    }
}

/// The dashboard's row to the Cash page: below the categories, only when there is any cash movement; it counts in no
/// total, so it shows no amount column, only what is not accounted for in its line.
struct CashRow: View {
    let store: DashboardStore
    let palette: Palette
    /// The page's months: a month's (Current, a month's page) or every month's (Overview).
    let scope: DashboardScope

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "wallet.bifold").scaledFont(17, weight: .medium).foregroundStyle(AresiumColor.ink2)
                .frame(width: 36, height: 36)
                .background(AresiumColor.fill, in: RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Cash").font(Font.system(.subheadline, weight: .medium))
                Text(verbatim: CashRowWording.line(unaccounted: store.cashUnaccounted(scope)))
                    .font(Font.system(.footnote)).foregroundStyle(AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").scaledFont(12, weight: .semibold).foregroundStyle(AresiumColor.muted)
        }
        .foregroundStyle(AresiumColor.ink).padding(.horizontal, Spacing.inner).padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
