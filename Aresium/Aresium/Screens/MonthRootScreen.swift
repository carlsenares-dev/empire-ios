import SwiftUI

/// What the Month screen does that only its place knows: where its cards and links lead and its notices' actions,
/// passed in by the screen that shows it.
struct MonthRootActions {
    /// A card's page or a link's, pushed on the dashboard's stack.
    let open: (DashboardRoute) -> Void
    let chooseCategories: () -> Void
    let reviewPayments: () -> Void
    let openImports: () -> Void
    let openSettings: () -> Void
    /// "Overview ›" beside Months: the History tab; nil: no link (the guided tour, which has no tabs).
    let openHistory: (() -> Void)?
    /// The band at the end: Wine on, or off back to the appearance chosen before; nil: the band is only the word (Look
    /// around changes no setting).
    let band: (() -> Void)?
}

/// The Month screen: the gear, the name and the import at the top; the month's result as the big chrome number with
/// the month's name under it; the cards for Income and Expenses; the notices; the months to choose from, the chosen one
/// on a clear glass capsule, and All months; the band at the very end. Every figure comes from
/// `DashboardStore.monthRoot`.
struct MonthRootScreen: View {
    let store: DashboardStore
    let paymentsToCheck: Int
    /// The import button's menu; nil while there is none (the bundled sample has its own action).
    let imports: ScreenHeader.Import?
    /// VoiceOver's drop point for files is the name's at the top.
    var dropPoint = false
    /// The window shows Wine (the band's words say what a tap does).
    let wine: Bool
    /// Changes each time a link leads here (`DashboardCover.monthRootLinks`): the screen then shows its top.
    var toTop = 0
    let actions: MonthRootActions
    /// Look around's way out, "Done" at the top's start; nil in the person's own app.
    var leave: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var chosenMonth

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
                    MonthHeader(imports: imports, dropPoint: dropPoint, openSettings: actions.openSettings, leave: leave)
                    LookStatus(store: store).padding(.horizontal, LookSpace.margin)
                }
                .background(alignment: .top) { HeaderGround() }
            }
            .onChange(of: toTop) { proxy.scrollTo(Self.top, anchor: .top) }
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
    }

    /// The content's top, where a link shows the screen from.
    private static let top = "monthRootTop"

    // MARK: - the parts, top to bottom

    @ViewBuilder private func content(_ root: MonthRoot) -> some View {
        VStack(spacing: 0) {
            if let statement = root.statement {
                MonthHero(figures: statement, title: root.title, reduceMotion: reduceMotion)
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
                MonthCards(cards: root.cards) { side in actions.open(.monthCategories(month: key, side: side)) }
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
            if !root.months.isEmpty {
                months(root).id("months").padding(.top, 34)
            }
        }
    }

    private var monthsHeading: some View {
        Text("Months").font(.system(.title2, weight: .bold)).tracking(-0.2)
            .foregroundStyle(AresiumColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func overviewLink(_ openHistory: @escaping () -> Void) -> some View {
        Button(action: openHistory) {
            QuietLink(title: String(localized: "Overview"), ink: AresiumColor.link)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("overviewLink")
    }

    /// "Months" with "Overview ›" (where it leads somewhere), the list, and "All months ›" where more can be chosen.
    private func months(_ root: MonthRoot) -> some View {
        VStack(spacing: 0) {
            Group {
                if let openHistory = actions.openHistory {
                    // Side by side where both fit on one line, else the link under the heading (never a word broken).
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            monthsHeading
                            Spacer(minLength: 0)
                            overviewLink(openHistory)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            monthsHeading
                            overviewLink(openHistory)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    monthsHeading.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
            .padding(.horizontal, 36).padding(.bottom, 8)
            MonthList(months: root.months, chosen: root.chosen, namespace: chosenMonth) { key in
                withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) {
                    store.showCurrent(month: key)
                }
            }
            .padding(.top, 6).padding(.horizontal, 20)
            if root.hasMoreMonths {
                Button { actions.open(.allMonths) } label: {
                    HStack(spacing: 12) {
                        Text("All months").font(.system(.body)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(AresiumColor.more)
                    .padding(.horizontal, 36).frame(minHeight: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("allMonths")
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
        }
    }
}

// MARK: - The top

/// The gear (Settings) at the start, "ARESIUM" in the middle, the import at the end, each button a plain symbol in
/// steel (as the pages' back chevron, `LookBack`); in Look around "Done" before the gear, a plain word.
private struct MonthHeader: View {
    let imports: ScreenHeader.Import?
    let dropPoint: Bool
    let openSettings: () -> Void
    let leave: (() -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                if let leave {
                    Button(action: leave) {
                        Text("Done", tableName: "Shared").font(.system(size: 17, weight: .semibold))
                            .padding(.horizontal, 4).frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .accessibilityIdentifier("endLookAround")
                }
                Button(action: openSettings) {
                    Image(systemName: "gearshape").font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(AresiumColor.steel)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Settings"))
                .tourAnchor(.settings)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: "ARESIUM").font(AresiumFont.wordmark(19)).tracking(3.8)
                .padding(.leading, 3.8)                         // the tracking after the last letter, before the first too
                .chromeText(\.word)
                .fixedSize()
                .accessibilityLabel(Text(verbatim: "Aresium"))
                .accessibilityAddTraits(.isHeader)
                .modifier(FileDropPoint(on: dropPoint))
            Group {
                if let imports { ImportTray(imports: imports) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .foregroundStyle(AresiumColor.ink)
        .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 8)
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

/// The import button, a plain symbol in steel: the arrow down, its menu (Choose file, Scan receipt, …); a spinner while an import runs. The
/// bundled sample has no menu, only the action that says it cannot import.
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
        .tourAnchor(.importButton)
    }

    private var icon: some View {
        Group {
            if imports.store.isBusy { ProgressView().tint(AresiumColor.steel) }
            else { Image(systemName: "arrow.down.to.line").font(.system(size: 19, weight: .semibold)) }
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
            .accessibilityLabel(Text("Result"))
            .accessibilityValue(Text(verbatim: figures.result))
            .accessibilityIdentifier("heroResult")
            Text(verbatim: title).font(.system(.body, weight: .medium)).foregroundStyle(AresiumColor.label)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
                .accessibilityIdentifier("heroMonth")
        }
    }
}

// MARK: - The cards

/// Income and Expenses side by side (stacked where they do not fit), each opening the month's categories on its side.
private struct MonthCards: View {
    let cards: [MonthRoot.Card]
    let open: (DashboardSide) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { row(fills: true) }
            VStack(spacing: 12) { row(fills: false) }
        }
    }

    @ViewBuilder private func row(fills: Bool) -> some View {
        ForEach(cards) { card in
            Button { open(card.side) } label: { MonthCard(card: card) }
                .buttonStyle(MonthCardStyle())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(card.identifier)
                .tourAnchor(card.side == .expenses ? .expensesCard : nil)
        }
    }
}

/// A card: its side's name with a chevron, its total in the small chrome. At the largest text sizes the name stops
/// growing first, so the total always reads larger than it.
private struct MonthCard: View {
    let card: MonthRoot.Card
    @ScaledMetric(relativeTo: .largeTitle) private var valueSize: CGFloat = 27
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(verbatim: card.title).font(.system(.subheadline, weight: .semibold))
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .foregroundStyle(AresiumColor.card.label)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AresiumColor.chevron)
                    .accessibilityHidden(true)
            }
            Text(verbatim: card.amount).font(.system(size: min(valueSize, 27 * 1.9), weight: .semibold))
                .monospacedDigit()
                .tracking(-0.3)
                .contentTransition(reduceMotion ? .opacity : .numericText())
                .chromeText(\.small)
                .fixedSize()
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { CardSurface() }
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// The card's depth: a dark fill from the top with a faint sheen from the top left, a hairline edge, the light along
/// its top and the dark along its bottom inside it, and its shadow (the fill's own, drawn only outside it). Light mode:
/// white with a soft shadow.
private struct CardSurface: View {
    @Environment(\.windowLook) private var look

    var body: some View {
        let card = AresiumColor.card
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [card.top.color(look), card.bottom.color(look)], startPoint: .top,
                                      endPoint: .bottom)
                .shadow(.drop(color: card.shadow.color(look), radius: 11, y: 10)))
            shape.fill(LinearGradient(stops: [.init(color: card.sheen.color(look), location: 0),
                                              .init(color: card.sheen.color(look).opacity(0.2), location: 0.38),
                                              .init(color: card.sheen.color(look).opacity(0), location: 0.6)],
                                      startPoint: UnitPoint(x: 0, y: 0.2), endPoint: UnitPoint(x: 1, y: 0.8)))
            shape.strokeBorder(LinearGradient(stops: [.init(color: card.topEdge.color(look), location: 0),
                                                      .init(color: .clear, location: 0.08),
                                                      .init(color: .clear, location: 0.92),
                                                      .init(color: card.bottomEdge.color(look), location: 1)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 1)
            shape.strokeBorder(card.edge, lineWidth: 0.5)
        }
        .accessibilityHidden(true)
    }
}

/// A card while it is pressed: a touch darker, a touch smaller (with Reduce Motion only darker).
private struct MonthCardStyle: ButtonStyle {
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
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).accessibilityHidden(true)
        }
        .foregroundStyle(ink)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

// MARK: - The months

/// Months to choose from, one row each: the name, the result; the chosen one in the small chrome on a capsule of the
/// system's glass (`LookGlass.pill`), the running month quieter than the others. The capsule moves to the month tapped
/// (with Reduce Motion it jumps there), and it can be held and dragged along the list: it follows the finger, one
/// selection tick per row it crosses, and settles on its row when let go (with Reduce Motion at once). The Month screen
/// chooses each month as the capsule crosses it, the page following as on a tap; All months, which closes once a month
/// is chosen, chooses where the finger lets go. A drag the system cancels leaves the capsule on the month chosen. A drag
/// that starts off the capsule scrolls the page. VoiceOver: each row is a button; the chosen one is adjustable too
/// (swipe up: the newer month, swipe down: the older).
struct MonthList: View {
    let months: [MonthRoot.ListMonth]
    let chosen: String?
    let namespace: Namespace.ID
    /// The list's test name: the Month screen's own, All months' per year.
    var identifier = "monthList"
    /// The months VoiceOver's swipe on the chosen row steps through: All months' every year, so December steps on to the
    /// next January; nil: this list's.
    var stepKeys: [String]? = nil
    /// The month under the held capsule is chosen as it crosses each row (true), or only where the finger lets go.
    var choosesWhileHeld = true
    let choose: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Each row's frame in the list.
    @State private var frames: [String: CGRect] = [:]
    /// The held capsule: its centre in the list and the row nearest to it; nil at rest, and again when the system
    /// cancels the drag.
    @GestureState private var held: Held?

    private struct Held: Equatable {
        let y: CGFloat
        let key: String
    }

    private static let space = "monthList"

    var body: some View {
        VStack(spacing: 0) {
            ForEach(months) { month in
                MonthListRow(month: month, chosen: month.key == (held?.key ?? chosen),
                             step: { step(from: month.key, newer: $0) }) {
                    choose(month.key)
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { frames[month.key] = $0 }
            }
        }
        .background(alignment: .topLeading) { capsule }
        .overlay(alignment: .topLeading) { handle }
        .coordinateSpace(.named(Self.space))
        .sensoryFeedback(.selection, trigger: held?.key) { old, new in old != nil && new != nil }
        .onChange(of: held?.key) { _, key in
            if choosesWhileHeld, let key, key != chosen { choose(key) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    /// Where the capsule stands: on the chosen row, or centred on the finger while held.
    private var capsuleFrame: CGRect? {
        guard let chosen, let row = frames[chosen] else { return nil }
        guard let held else { return row }
        return CGRect(x: row.minX, y: held.y - row.height / 2, width: row.width, height: row.height)
    }

    /// The capsule: it moves from the month chosen before (also from another year's list); with Reduce Motion it jumps,
    /// on a tap too.
    @ViewBuilder private var capsule: some View {
        if let frame = capsuleFrame {
            let glass = Capsule().fill(.clear)
                .glassEffect(LookGlass.pill, in: Capsule())
                .frame(width: frame.width, height: max(0, frame.height - 4))
            Group {
                if reduceMotion {
                    glass
                } else {
                    glass.matchedGeometryEffect(id: "chosenMonth", in: namespace)
                }
            }
            .padding(.leading, frame.minX).padding(.top, frame.minY + 2)
            .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: held == nil)
            .transaction { if reduceMotion { $0.animation = nil } }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// What a finger takes hold of: the capsule's place, over the chosen row.
    @ViewBuilder private var handle: some View {
        if let frame = capsuleFrame {
            Color.clear
                .frame(width: frame.width, height: frame.height)
                .contentShape(Capsule())
                .gesture(drag)
                .simultaneousGesture(TapGesture().onEnded { if let chosen { choose(chosen) } })   // the row under it, as a tap chooses it
                .padding(.leading, frame.minX).padding(.top, frame.minY)
                .accessibilityHidden(true)
        }
    }

    /// The held capsule follows the finger between the first and the last row; the row nearest to it lights up (and is
    /// chosen at once where the list chooses while held, else where the finger lets go).
    private var drag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .updating($held) { value, state, _ in
                if let row = nearestRow(to: value.location.y) { state = row }
            }
            .onEnded { value in
                guard !choosesWhileHeld, let row = nearestRow(to: value.location.y), row.key != chosen else { return }
                choose(row.key)
            }
    }

    /// The capsule's centre for a finger at `y`, kept between the first and the last row, and the row nearest to it.
    private func nearestRow(to y: CGFloat) -> Held? {
        let rows = months.compactMap { month in frames[month.key].map { (key: month.key, middle: $0.midY) } }
        guard let top = rows.map(\.middle).min(), let bottom = rows.map(\.middle).max() else { return nil }
        let y = min(max(y, top), bottom)
        guard let nearest = rows.min(by: { abs($0.middle - y) < abs($1.middle - y) }) else { return nil }
        return Held(y: y, key: nearest.key)
    }

    /// The month next to `key` in time, the newer one or the older, chosen as a tap chooses it.
    private func step(from key: String, newer: Bool) {
        let keys = (stepKeys ?? months.map(\.key)).sorted()
        guard let index = keys.firstIndex(of: key) else { return }
        let next = index + (newer ? 1 : -1)
        if keys.indices.contains(next) { choose(keys[next]) }
    }
}

private struct MonthListRow: View {
    let month: MonthRoot.ListMonth
    let chosen: Bool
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
        .modifier(MonthStep(on: chosen, step: step))
        .accessibilityIdentifier("month-\(month.key)")
    }

    private var ink: LookColor { month.running ? AresiumColor.dim : AresiumColor.muted }

    @ViewBuilder private var name: some View {
        let text = Text(verbatim: month.name).font(.system(.body, weight: chosen ? .semibold : .regular))
            .fixedSize(horizontal: false, vertical: true)
        if chosen { text.chromeText(\.small) } else { text.foregroundStyle(ink) }
    }

    @ViewBuilder private func value(_ result: String) -> some View {
        let text = Text(verbatim: result).font(.system(.body, weight: chosen ? .semibold : .medium)).monospacedDigit()
            .fixedSize()
        if chosen { text.chromeText(\.small) } else { text.foregroundStyle(ink) }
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
