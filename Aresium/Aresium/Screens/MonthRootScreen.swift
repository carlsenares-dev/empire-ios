import SwiftUI

/// What the Month screen does that only its place knows: where its cards and links lead and its notices' actions,
/// passed in by the screen that shows it.
struct MonthRootActions {
    /// A card's page or a link's, pushed on the dashboard's stack.
    let open: (DashboardRoute) -> Void
    let chooseCategories: () -> Void
    let reviewPayments: () -> Void
    let openImports: () -> Void
    var seeCountedTwice: () -> Void = {}
    let openSettings: () -> Void
    /// The line for the payments not sorted opens Quick sort; nil: no line (in the tour, and while the offer after an
    /// import waits for its answer).
    let sortPayments: (() -> Void)?
    /// The band at the end: Wine on, or off back to the appearance chosen before; nil: the band is only the word (Look
    /// around changes no setting).
    let band: (() -> Void)?
}

/// The Month screen: the gear, the name and the import at the top; the month's result as the big chrome number with
/// the month's name under it; the cards for Income and Expenses; the notices; the line for the payments not sorted;
/// the months to choose from by year, the chosen one on a clear glass capsule; the band at the very end. Every figure
/// comes from `DashboardStore.monthRoot`, the line's number from Quick sort (`quickSortNow`).
struct MonthRootScreen: View {
    let store: DashboardStore
    let paymentsToCheck: Int
    /// The import button's menu; nil while there is none (the bundled sample has its own action).
    let imports: ImportTray.Contents?
    /// VoiceOver's drop point for files is the name's at the top.
    var dropPoint = false
    /// The window shows Wine (the band's words say what a tap does).
    let wine: Bool
    /// Changes each time a link leads here (`DashboardCover.monthRootLinks`): the screen then shows its top.
    var toTop = 0
    let actions: MonthRootActions
    /// Look around's way out, "Done" at the top's start; nil in the person's own app.
    var leave: (() -> Void)? = nil
    /// The line that opens the question about PayPal purchases paid by card may show (never while an import runs or its result asks
    /// the same).
    var allowsPaypalCardQuestion = false
    @State private var showsPaypalCardQuestion = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var chosenMonth
    /// The year a tap opened in the month list (`YearList`): 0: every year closed; nil: the chosen month's (or the newest).
    @State private var openedYear: Int?

    var body: some View {
        let root = store.monthRoot(paymentsToCheck: paymentsToCheck)
        ScrollViewReader { proxy in
            WordmarkScrollView {
                content(root)
                    .frame(maxWidth: .infinity)
                    .id(Self.top)
            } band: { width in
                band(width: width)
            }
            .refreshable { await store.reload() }
            .scrollBounceBehavior(.always)
            // Before the header: its buttons are no control the tour scrolls to, and places are measured under it.
            .tourScrollsToTarget()
            // The buttons stay at the top; what scrolls goes under them on the wall, fading out above it.
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    TabRootHeader(imports: imports, dropPoint: dropPoint, openSettings: actions.openSettings, leave: leave)
                    LookStatus(store: store).padding(.horizontal, LookSpace.margin)
                }
                .background(alignment: .top) { HeaderGround() }
            }
            .onChange(of: toTop) { proxy.scrollTo(Self.top, anchor: .top) }
            // Without payments the list goes; when it comes back, it opens the chosen month's year again.
            .onChange(of: store.dashboard == nil) { _, gone in if gone { openedYear = nil } }
            #if DEBUG
            .task(id: store.dashboard == nil) {
                guard store.dashboard != nil else { return }
                // Screenshots: `-scrollToEnd` (the band), `-scrollToSection months`.
                try? await Task.sleep(for: .milliseconds(300))
                if LaunchArguments.current.contains("-scrollToEnd") { proxy.scrollToWordmark() }
                if let section = LaunchArguments.value("-scrollToSection") { proxy.scrollTo(section, anchor: .top) }
            }
            #endif
        }
        .foregroundStyle(AresiumColor.ink)
        .background { AresiumWall() }
        // A container of its own, so its buttons keep their names (on the whole screen the name would replace theirs).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monthRoot")
        .sheet(isPresented: $showsPaypalCardQuestion) { PaypalCardMonthSheet(store: store) }
        .asksForWindow { [showsPaypalCardQuestion ? "paypalCardQuestion" : nil] }
    }

    /// The content's top, where a link shows the screen from.
    private static let top = "monthRootTop"

    // MARK: - the parts, top to bottom

    @ViewBuilder private func content(_ root: MonthRoot) -> some View {
        VStack(spacing: 0) {
            if let statement = root.statement {
                MonthHero(figures: statement, title: root.title, showsTitle: !root.showsChosenRow(opened: openedYear),
                          reduceMotion: reduceMotion)
                    .padding(.top, 30)
            } else if !root.title.isEmpty {
                VStack(spacing: 8) {
                    LookText(root.title, .title).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if let message = root.emptyMessage {
                        LookText(message, ink: AresiumColor.ink2).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 30).padding(.horizontal, LookSpace.margin)
            }
            if let key = root.key, !root.cards.isEmpty {
                MonthFigures(cards: root.cards) { side in actions.open(.monthCategories(month: key, side: side)) }
                    .padding(.top, 30).padding(.horizontal, 20)
            }
            if !root.notices.isEmpty {
                VStack(spacing: 0) {
                    ForEach(root.notices) { notice in
                        NoticeRow(notice: notice) { act(on: notice) }
                    }
                }
                .padding(.top, 20).padding(.horizontal, 20)
            }
            let asksPaypalCard = allowsPaypalCardQuestion && store.paypalCardQuestion != nil
            let unsorted = actions.sortPayments == nil ? nil : store.quickSortNow
            if asksPaypalCard || unsorted != nil {
                VStack(spacing: 0) {
                    if asksPaypalCard {
                        MonthQuietLink(title: PaypalCardQuestion.monthLine()) { showsPaypalCardQuestion = true }
                            .accessibilityHint(Text("Opens the question."))
                            .accessibilityIdentifier("paypalCardMonthLine")
                    }
                    if let unsorted, let sort = actions.sortPayments { UnsortedLine(tally: unsorted, sort: sort) }
                }
                .padding(.top, root.notices.isEmpty ? 14 : 4)
            }
            if !root.months.isEmpty {
                months(root).id("months").padding(.top, asksPaypalCard || unsorted != nil ? 24 : 34)
            }
        }
    }

    private var monthsHeading: some View {
        Text("Months").font(.system(.title2, weight: .bold)).tracking(-0.2)
            .foregroundStyle(AresiumColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func months(_ root: MonthRoot) -> some View {
        VStack(spacing: 0) {
            monthsHeading.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, 36).padding(.bottom, 8)
            monthRows(root)
                .padding(.top, 6).padding(.horizontal, 20)
        }
    }

    /// Every month by year (`YearList`): a tap on the chosen month opens its page on Expenses, as the Expenses card does.
    private func monthRows(_ root: MonthRoot) -> some View {
        YearList(years: root.years, chosen: root.chosen, opened: $openedYear, namespace: chosenMonth,
                 openChosen: root.cards.isEmpty ? nil : { key in
                     actions.open(.monthCategories(month: key, side: .expenses))
                 }) { key in
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) {
                store.showCurrent(month: key)
            }
        }
    }

    /// The band: "ARESIUM" across the width in the chrome; a tap turns Wine on, or off again.
    @ViewBuilder private func band(width: CGFloat) -> some View {
        let word = ChromeBand(width: width)
        if let action = actions.band {
            Button(action: action) { word.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(wine ? "Turn Wine off" : "Turn Wine on"))
                .accessibilityIdentifier("band")
        } else {
            word.accessibilityLabel(Text(verbatim: "Aresium")).accessibilityIdentifier("band")
        }
    }

    // MARK: - actions

    private func act(on notice: MonthRoot.Notice) {
        switch notice {
        case .chooseCategories: actions.chooseCategories()
        case .paymentsToCheck: actions.reviewPayments()
        case .everyImportLeftOut: actions.openImports()
        case .countedTwice: actions.seeCountedTwice()
        }
    }
}

// MARK: - The top

/// A tab’s title, a settings button and the tab’s leading actions.
struct TabRootHeader: View {
    var title: String? = nil
    var imports: ImportTray.Contents? = nil
    var dropPoint = false
    let openSettings: () -> Void
    var leave: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 4) {
                    HStack { leading; Spacer(minLength: 0); gear }
                    name
                }
            } else {
                HStack(spacing: 0) {
                    leading.frame(maxWidth: .infinity, alignment: .leading)
                    name
                    gear.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        .foregroundStyle(AresiumColor.ink)
        .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 8)
    }

    private var leading: some View {
        HStack(spacing: 8) {
            if let leave {
                Button(action: leave) {
                    Text("Done", tableName: "Shared").scaledFont(17, weight: .semibold)
                        .padding(.horizontal, 4).frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityIdentifier("endLookAround")
            }
            if let imports { ImportTray(imports: imports) }
        }
    }

    private var name: some View {
        Group {
            if let title {
                ChromePageTitle(title: title)
            } else {
                Text(verbatim: "ARESIUM").font(AresiumFont.wordmark(19)).tracking(3.8)
                    .padding(.leading, 3.8)
                    .chromeText(\.word)
                    .fixedSize()
                    .accessibilityLabel(Text(verbatim: "Aresium"))
            }
        }
        .accessibilityAddTraits(.isHeader)
        .modifier(FileDropPoint(on: dropPoint))
    }

    private var gear: some View {
        ChromeIconButton(symbol: "gearshape", label: String(localized: "Settings"), action: openSettings)
            .tourAnchor(.settings)
    }
}

/// The wall under the Month screen's buttons: the top's colour up to the screen's top edge, then a short fade to clear,
/// so what scrolls under the buttons goes out of sight softly, with no bar or line. A plain gradient: no mask, no
/// shadow, no material. The chrome pages' header stands on it too (`ChromePage`).
struct HeaderGround: View {
    @Environment(\.windowLook) private var look
    /// How far below the buttons the fade reaches.
    private static let fade: CGFloat = 16

    var body: some View {
        let ground = AresiumColor.top.color(look)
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

/// The import button, a plain symbol in steel: a document with a plus (`ImportSymbol`), its menu (Choose file, Scan receipt, …); a spinner while an import runs. The
/// bundled sample has no menu, only the action that says it cannot import.
struct ImportTray: View {
    struct Contents {
        let store: ImportStore
        let choices: ImportChoices?
    }

    let imports: ImportTray.Contents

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
        .tourAnchor(.importButton)
    }

    private var icon: some View {
        Group {
            if imports.store.isBusy { ProgressView().tint(AresiumColor.steel) }
            else { Image(systemName: ImportSymbol.name).scaledFont(19, weight: .semibold) }
        }
        .foregroundStyle(AresiumColor.steel)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
}

// MARK: - The result

/// The month's result as the big chrome number: its sign, its digits and the currency, each in the chrome; the month's
/// name under it. A long amount at a large text size steps down to smaller sizes rather than leaving the screen.
private struct MonthHero: View {
    let figures: StatementFigures
    let title: String
    /// The month's name under the figure; off while the chosen row of the list below names the month and its figure.
    var showsTitle = true
    let reduceMotion: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    var body: some View {
        VStack(spacing: 12) {
            ViewThatFits(in: .horizontal) {
                ForEach([1.0, 0.8, 0.62, 0.48], id: \.self) { step in
                    ChromeFigure(hero: MonthRoot.Hero(figures.result), size: 72 * min(scale, 1.3) * step,
                                 reduceMotion: reduceMotion)
                }
            }
            .padding(.horizontal, 20)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: showsTitle ? String(localized: "Result")
                                     : [String(localized: "Result"), title].joined(separator: ", ")))
            .accessibilityValue(Text(verbatim: figures.result))
            .accessibilityIdentifier("heroResult")
            if showsTitle {
                Text(verbatim: title).font(.system(.body, weight: .medium)).foregroundStyle(AresiumColor.label)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20)
                    .accessibilityIdentifier("heroMonth")
            }
        }
    }
}

// MARK: - The figures under the big number

/// Income and Expenses as type, Income first: each its name over its total, no surface; size and space set them apart.
/// Each is a button at least 44 pt high to its side of the month's page. Side by side; at the accessibility sizes one
/// above the other.
private struct MonthFigures: View {
    let cards: [MonthRoot.Card]
    let open: (DashboardSide) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 16))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            ForEach(cards) { card in
                Button { open(card.side) } label: { MonthFigure(card: card) }
                    .buttonStyle(MonthFigureStyle())
                    .accessibilityLabel(Text(verbatim: card.title))
                    .accessibilityValue(Text(verbatim: card.amount))
                    .accessibilityIdentifier(card.identifier)
                    .tourAnchor(card.side == .expenses ? .expensesCard : nil)
            }
        }
    }
}

/// A figure: its side's name in the label's grey with a small chevron, its total under it (`CardAmount`), centred.
private struct MonthFigure: View {
    let card: MonthRoot.Card

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                Text(verbatim: card.title).font(.system(.subheadline, weight: .medium))
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .lineLimit(1).minimumScaleFactor(0.5).allowsTightening(true)
                    .foregroundStyle(AresiumColor.label)
                Image(systemName: "chevron.right").scaledFont(10, weight: .bold)
                    .foregroundStyle(AresiumColor.chevron)
                    .accessibilityHidden(true)
            }
            CardAmount(card: card)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// A side's total in the short form (`ShortAmount`) at 27 pt in the small chrome, the unit in smaller type; it shrinks
/// to fit its width rather than break.
private struct CardAmount: View {
    let card: MonthRoot.Card
    @ScaledMetric(relativeTo: .largeTitle) private var valueSize: CGFloat = 27
    @ScaledMetric(relativeTo: .title3) private var unitSize: CGFloat = 16
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            if !card.short.lead.isEmpty { unit(card.short.lead) }
            Text(verbatim: card.short.number).font(.system(size: min(valueSize, 27 * 1.9), weight: .semibold))
                .monospacedDigit()
                .tracking(-0.3)
                .contentTransition(reduceMotion ? .opacity : .numericText())
                .chromeText(\.small)
            if !card.short.unit.isEmpty { unit(card.short.unit) }
        }
        .lineLimit(1).minimumScaleFactor(0.5)
    }

    private func unit(_ text: String) -> some View {
        Text(verbatim: text).font(.system(size: min(unitSize, 16 * 1.9), weight: .semibold)).chromeText(\.small)
    }
}

/// A figure while it is pressed: a touch fainter, a touch smaller (with Reduce Motion only fainter).
private struct MonthFigureStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - The notices

/// A notice as a quiet row: its title, its line, its action with a chevron; the whole row is the button.
struct NoticeRow: View {
    let notice: MonthRoot.Notice
    let act: () -> Void

    var body: some View {
        Button(action: act) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: notice.title()).font(.system(.body, weight: .semibold)).foregroundStyle(AresiumColor.ink)
                Text(verbatim: notice.line()).font(.system(.subheadline)).foregroundStyle(AresiumColor.label)
                QuietLink(title: notice.action(), ink: AresiumColor.link).padding(.top, 2)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4).padding(.vertical, 10)                // with the press style's own 12
            .contentShape(Rectangle())
        }
        .buttonStyle(LookPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(notice.id)
    }
}

/// Words that lead on, quietly: the words and a small chevron in a link's colour.
struct QuietLink: View {
    let title: String
    let ink: LookColor

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(verbatim: title).font(.system(.callout))
            Image(systemName: "chevron.right").scaledFont(11, weight: .bold).accessibilityHidden(true)
        }
        .foregroundStyle(ink)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

// MARK: - Not sorted

/// How many payments of all months wait to be sorted ("26 not sorted"), in the figures' type with their small chevron,
/// centred under both: quieter than a notice. The line's whole width, at least 44 pt high, is the button to Quick sort.
/// VoiceOver says the full words and where it leads.
private struct UnsortedLine: View {
    let tally: QuickSortTally
    let sort: () -> Void

    var body: some View {
        MonthQuietLink(title: QuickSortWording.monthLine(tally), action: sort)
            .accessibilityLabel(Text(verbatim: QuickSortWording.offerTitle(tally)))
            .accessibilityHint(Text("Opens the sorting."))
            .accessibilityIdentifier("unsortedLine")
    }
}

/// A quiet line under the figures that opens something: in the figures' type, centred, with their small chevron.
private struct MonthQuietLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(verbatim: title).font(.system(.subheadline, weight: .medium))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(AresiumColor.label)
                Image(systemName: "chevron.right").scaledFont(10, weight: .bold)
                    .foregroundStyle(AresiumColor.chevron)
                    .accessibilityHidden(true)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)          // as the figures' labels, never above the figures
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(MonthFigureStyle())
        .padding(.horizontal, 20)
    }
}

// MARK: - The months

/// Months to choose from, one row each: the name, the result; the chosen one in the small chrome on a clear glass
/// capsule (`ClearGlass`), the running month quieter than the others. The capsule moves to the month tapped
/// (with Reduce Motion it jumps there), and it can be held and dragged along the list: it follows the finger, the row
/// under it lights up with one selection tick per row crossed, and where the finger lets go it settles on the nearest
/// row (with Reduce Motion at once) and that month is chosen. Nothing is chosen while the finger is down, so nothing on
/// the page changes under it; the finger is measured on the screen, from where it took hold. A drag the system cancels
/// leaves the capsule on the month chosen. A drag that starts off the capsule scrolls the page. A tap on the chosen month
/// opens it where the list can (`openChosen`). VoiceOver: each row is a button, the chosen one's opening it there; the
/// chosen one is adjustable too (swipe up: the newer month, swipe down: the older).
struct MonthList: View {
    let months: [MonthRoot.ListMonth]
    let chosen: String?
    let namespace: Namespace.ID
    /// The list's test name (in the year list, one per year).
    var identifier = "monthList"
    /// The months VoiceOver's swipe on the chosen row steps through: the year list's every year, so December steps on to
    /// the next January; nil: this list's.
    var stepKeys: [String]? = nil
    /// A tap on the chosen month (VoiceOver: activating its row) opens it; nil: the tap chooses it again.
    var openChosen: ((String) -> Void)? = nil
    let choose: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Each row's frame in the list.
    @State private var frames: [String: CGRect] = [:]
    /// The held capsule: its centre in the list and the row nearest to it; nil at rest, and again when the system
    /// cancels the drag.
    @GestureState private var held: Held?
    /// The months the list had when the finger took hold (`MonthDrag`).
    @State private var heldKeys: [String]?

    private struct Held: Equatable {
        let y: CGFloat
        let key: String
    }

    private static let space = "monthList"

    var body: some View {
        VStack(spacing: 0) {
            ForEach(months) { month in
                MonthListRow(month: month, chosen: month.key == chosen, lit: month.key == (liveHeld?.key ?? chosen),
                             opens: month.key == chosen && openChosen != nil,
                             step: { step(from: month.key, newer: $0) }) {
                    tap(month.key)
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { frames[month.key] = $0 }
            }
        }
        .background(alignment: .topLeading) { capsule }
        .overlay(alignment: .topLeading) { handle }
        .coordinateSpace(.named(Self.space))
        .sensoryFeedback(.selection, trigger: liveHeld?.key) { old, new in old != nil && new != nil }
        .onChange(of: held == nil) { _, free in if !free { heldKeys = months.map(\.key) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    /// The held capsule while the list still has the months it had when the finger took hold; a change under the finger
    /// cancels the drag: the capsule goes back to the chosen month and the release chooses nothing.
    private var liveHeld: Held? {
        MonthDrag.isCurrent(keysAtStart: heldKeys, keysNow: months.map(\.key)) ? held : nil
    }

    /// The chosen row's frame; nil while the list does not have the chosen month (`frames` still has its last place).
    private var chosenFrame: CGRect? {
        guard let chosen, months.contains(where: { $0.key == chosen }) else { return nil }
        return frames[chosen]
    }

    /// Where the capsule stands: on the chosen row, or centred on the finger while held.
    private var capsuleFrame: CGRect? {
        guard let row = chosenFrame else { return nil }
        guard let held = liveHeld else { return row }
        return CGRect(x: row.minX, y: held.y - row.height / 2, width: row.width, height: row.height)
    }

    /// The capsule: it moves from the month chosen before (also from another year's list); with Reduce Motion it jumps,
    /// on a tap too.
    @ViewBuilder private var capsule: some View {
        if let frame = capsuleFrame {
            let glass = ClearGlass(shape: Capsule())
                .frame(width: frame.width, height: max(0, frame.height - 4))
            Group {
                if reduceMotion {
                    glass
                } else {
                    glass.matchedGeometryEffect(id: "chosenMonth", in: namespace)
                }
            }
            .padding(.leading, frame.minX).padding(.top, frame.minY + 2)
            .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: liveHeld == nil)
            .transaction { if reduceMotion { $0.animation = nil } }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// What a finger takes hold of: the chosen row's place (it stays there while the capsule follows the finger).
    @ViewBuilder private var handle: some View {
        if let chosen, let frame = chosenFrame {
            Color.clear
                .frame(width: frame.width, height: frame.height)
                .contentShape(Capsule())
                .gesture(drag)
                .simultaneousGesture(TapGesture().onEnded { tap(chosen) })   // as a tap on the row under it
                .padding(.leading, frame.minX).padding(.top, frame.minY)
                .accessibilityHidden(true)
        }
    }

    /// The held capsule follows the finger between the first and the last row, moved by as much as the finger has moved
    /// on the screen since it took hold of the chosen row (so a list that moves under it cannot move the capsule); the
    /// row nearest to it lights up, and is chosen where the finger lets go.
    private var drag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($held) { value, state, _ in
                if let row = heldRow(moved: value.translation.height) { state = row }
            }
            .onEnded { value in
                if let key = MonthDrag.release(target: heldRow(moved: value.translation.height)?.key, chosen: chosen,
                                               keysAtStart: heldKeys, keysNow: months.map(\.key)) {
                    choose(key)
                }
            }
    }

    /// The held capsule for a finger moved by `moved` from the chosen row's middle.
    private func heldRow(moved: CGFloat) -> Held? {
        guard let start = chosenFrame else { return nil }
        return nearestRow(to: start.midY + moved)
    }

    /// The capsule's centre for a finger at `y`, kept between the first and the last row, and the row nearest to it.
    private func nearestRow(to y: CGFloat) -> Held? {
        let rows = months.compactMap { month in frames[month.key].map { (key: month.key, middle: $0.midY) } }
        guard let top = rows.map(\.middle).min(), let bottom = rows.map(\.middle).max() else { return nil }
        let y = min(max(y, top), bottom)
        guard let nearest = rows.min(by: { abs($0.middle - y) < abs($1.middle - y) }) else { return nil }
        return Held(y: y, key: nearest.key)
    }

    /// A tap on a row: the chosen month opens where the list can open it, any other month is chosen.
    private func tap(_ key: String) {
        if key == chosen, let openChosen { openChosen(key) } else { choose(key) }
    }

    /// The month next to `key` in time, the newer one or the older, chosen as a tap chooses it.
    private func step(from key: String, newer: Bool) {
        let keys = (stepKeys ?? months.map(\.key)).sorted()
        guard let index = keys.firstIndex(of: key) else { return }
        let next = index + (newer ? 1 : -1)
        if keys.indices.contains(next) { choose(keys[next]) }
    }
}

/// Every month that can be chosen by year, newest first: a row per year with its result and a chevron, and under the
/// open year its months (`MonthList`, with the capsule). The chosen month's year is open at first and again whenever
/// another month is chosen; a tap on a year opens it and closes the one open, a tap on the open year closes it. With
/// Reduce Motion the months show and hide at once. A year opened by a tap scrolls to the top of what shows (at once with
/// Reduce Motion), as closing a year above it would move it out of sight. VoiceOver: a year row is a button saying the year, its result and
/// whether it is open; the swipe on the chosen month steps on into the next or the last year.
private struct YearList: View {
    let years: [MonthRoot.ListYear]
    let chosen: String?
    /// The year a tap opened; 0: every year closed; nil: the chosen month's (or the newest).
    @Binding var opened: Int?
    let namespace: Namespace.ID
    let openChosen: ((String) -> Void)?
    let choose: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var openYear: Int? { YearListOpen.year(opened: opened, chosen: chosen, years: years.map(\.year)) }

    var body: some View {
        ScrollViewReader { proxy in rows(proxy) }
    }

    @ViewBuilder private func rows(_ proxy: ScrollViewProxy) -> some View {
        let keys = years.flatMap { $0.months.map(\.key) }
        VStack(spacing: 0) {
            ForEach(years) { year in
                let open = openYear == year.year
                Button { show(open ? 0 : year.year, scrolling: proxy) } label: { YearRow(year: year, open: open) }
                    .buttonStyle(.plain)
                    .id(Self.rowID(year.year))
                    .accessibilityLabel(Text(verbatim: [String(year.year), year.total].compactMap { $0 }.joined(separator: ", ")))
                    .accessibilityValue(open ? Text("open", comment: "VoiceOver: a year's months are shown")
                        : Text("closed", comment: "VoiceOver: a year's months are hidden"))
                    .accessibilityIdentifier("year-\(year.year)")
                if open {
                    MonthList(months: year.months, chosen: year.months.contains { $0.key == chosen } ? chosen : nil,
                              namespace: namespace, stepKeys: keys, openChosen: openChosen, choose: choose)
                        .padding(.leading, 12).padding(.bottom, 8)
                        .transition(.opacity)
                }
            }
        }
        .onChange(of: chosen) { show(nil) }
        .onChange(of: years.map(\.year)) { _, now in opened = YearListOpen.kept(opened, years: now) }
        // Reduce Motion: a month chosen in another year opens that year at once, as a tap on a year does.
        .transaction { if reduceMotion { $0.animation = nil } }
    }

    /// Opens `year` (0: none; nil: the chosen month's), the months sliding into place unless Reduce Motion is on. With
    /// `proxy`, an opened year's row then scrolls to the top of what shows, in the same animation (none with Reduce
    /// Motion), once the rows have their new places.
    private func show(_ year: Int?, scrolling proxy: ScrollViewProxy? = nil) {
        guard year != opened else { return }
        var transaction = SwiftUI.Transaction(animation: reduceMotion ? nil : .snappy(duration: 0.3))
        transaction.disablesAnimations = reduceMotion
        withTransaction(transaction) { opened = year }
        guard let proxy, let year, year != 0 else { return }
        Task { @MainActor in
            withTransaction(transaction) { proxy.scrollTo(Self.rowID(year), anchor: .top) }
        }
    }

    private static func rowID(_ year: Int) -> String { "yearListRow-\(year)" }
}

/// A year's row: the year, its result and a chevron pointing down, up while the year is open. At accessibility sizes
/// the result goes on a line of its own under the year (the chevron beside the year), so neither is ever broken.
private struct YearRow: View {
    let year: MonthRoot.ListYear
    let open: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        name
                        Spacer(minLength: 12)
                        chevron
                    }
                    if let total = year.total { result(total) }
                }
                .padding(.vertical, 10)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    name
                    Spacer(minLength: 12)
                    if let total = year.total { result(total) }
                    chevron
                }
            }
        }
        .padding(.horizontal, 16).frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    private var name: some View {
        Text(verbatim: String(year.year)).font(.system(.title3, weight: .semibold))
            .foregroundStyle(open ? AresiumColor.ink : AresiumColor.muted)
            .fixedSize()
    }

    /// On one line: smaller rather than broken where even its own line is too narrow.
    private func result(_ total: String) -> some View {
        Text(verbatim: total).font(.system(.body, weight: .medium)).monospacedDigit()
            .foregroundStyle(AresiumColor.muted)
            .lineLimit(1).minimumScaleFactor(0.5)
    }

    private var chevron: some View {
        Image(systemName: "chevron.down").scaledFont(13, weight: .semibold)
            .foregroundStyle(AresiumColor.muted)
            .rotationEffect(.degrees(open ? 180 : 0))
    }
}

private struct MonthListRow: View {
    let month: MonthRoot.ListMonth
    /// The month chosen: VoiceOver's selected row, its words in the heavier weight.
    let chosen: Bool
    /// Its words in the chrome: the month chosen, or while the capsule is held the one under it (only the ink changes,
    /// so no row changes its size under the finger).
    let lit: Bool
    /// Activating the row opens its month (VoiceOver says so).
    let opens: Bool
    /// VoiceOver's swipe on the chosen row: true for the newer month.
    let step: (Bool) -> Void
    let choose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: choose) {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 2) {
                        name
                        if let result = month.result { value(result) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        name
                        Spacer(minLength: 12)
                        if let result = month.result { value(result) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tourAnchor(.month(month.key))
        // The button stays the element (its label in place of the row's texts), so VoiceOver's activation chooses it.
        .accessibilityLabel(Text(verbatim: month.spoken))
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityHint(opens ? Text("Opens the month’s income and expenses.") : Text(verbatim: ""))
        .modifier(MonthStep(on: chosen, step: step))
        .accessibilityIdentifier("month-\(month.key)")
    }

    /// The months that are not chosen, the running one too: the second ink.
    private var ink: LookColor { AresiumColor.ink2 }

    @ViewBuilder private var name: some View {
        let text = Text(verbatim: month.name).font(.system(.body, weight: chosen ? .semibold : .regular))
            .fixedSize(horizontal: false, vertical: true)
        if lit { text.chromeText(\.small) } else { text.foregroundStyle(ink) }
    }

    /// Beside the name, at its full width; on its own line at the accessibility sizes, smaller rather than wider than the
    /// row where even that line is too narrow (a row never makes the screen wider than the iPhone's).
    @ViewBuilder private func value(_ result: String) -> some View {
        let text = Text(verbatim: result).font(.system(.body, weight: chosen ? .semibold : .medium)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(typeSize.isAccessibilitySize ? 0.5 : 1)
            .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
        if lit { text.chromeText(\.small) } else { text.foregroundStyle(ink) }
    }
}

/// The chosen month's row is adjustable for VoiceOver: swipe up for the newer month, down for the older.
private struct MonthStep: ViewModifier {
    let on: Bool
    let step: (Bool) -> Void

    func body(content: Content) -> some View {
        if on {
            content.accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(true)
                case .decrement: step(false)
                @unknown default: break
                }
            }
        } else {
            content
        }
    }
}

// MARK: - The band

/// "ARESIUM" across the width in Marcellus, in the band's chrome that fades into the wall.
private struct ChromeBand: View {
    let width: CGFloat

    var body: some View {
        ChromeLetters(width: width)
            .opacity(0.92)
            .padding(.top, 64 - WordmarkEnd.above)
            .frame(width: width)
            .accessibilityElement(children: .ignore)
    }
}

/// "ARESIUM" across `width` less 16 pt each side, a letter at each step, in Marcellus in the band's chrome: the Month
/// screen's band and the app switcher's cover (`PrivacyCover.aresium`).
struct ChromeLetters: View {
    let width: CGFloat

    var body: some View {
        let inner = max(0, width - 32)
        let size = min(220, max(48, inner / 7 * 1.25))
        HStack(spacing: 0) {
            ForEach(Array("ARESIUM".enumerated()), id: \.offset) { index, letter in
                if index > 0 { Spacer(minLength: 0) }
                Text(verbatim: String(letter)).font(AresiumFont.wordmark(size)).chromeText(\.name)
            }
        }
        .frame(width: inner)
        .accessibilityElement(children: .ignore)
    }
}

/// A held month list's release: the month under the capsule is chosen only while the list has the months it had when
/// the finger took hold (nil: not known yet); a list that changed under the finger chooses nothing.
nonisolated enum MonthDrag {
    static func isCurrent(keysAtStart: [String]?, keysNow: [String]) -> Bool { keysAtStart.map { $0 == keysNow } ?? true }

    static func release(target: String?, chosen: String?, keysAtStart: [String]?, keysNow: [String]) -> String? {
        guard let target, target != chosen, isCurrent(keysAtStart: keysAtStart, keysNow: keysNow) else { return nil }
        return target
    }
}

/// The year a tap opened, kept while the list still has it (0, every year closed, is kept too); a year that is gone (its
/// imports removed) gives way to the chosen month's.
nonisolated enum YearListOpen {
    static func kept(_ opened: Int?, years: [Int]) -> Int? {
        guard let opened, opened != 0, !years.contains(opened) else { return opened }
        return nil
    }

    /// The year whose months show: the one a tap opened (0: none), else the chosen month's, else the newest.
    static func year(opened: Int?, chosen: String?, years: [Int]) -> Int? {
        opened ?? chosen.flatMap { Int($0.prefix(4)) } ?? years.first
    }
}

extension MonthRoot {
    /// Whether the year list shows the big figure's month as its chosen row, its year the open one (`opened` as
    /// `YearList` keeps it): only then does the figure go without its month's name under it.
    func showsChosenRow(opened: Int?) -> Bool {
        guard let key, key == chosen,
              let open = YearListOpen.year(opened: opened, chosen: chosen, years: years.map(\.year)) else { return false }
        return years.contains { $0.year == open && $0.months.contains { $0.key == key } }
    }
}
