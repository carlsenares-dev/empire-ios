import SwiftUI

/// The app's own tab bar (`TabBarStyle.own`; `DashboardShell` hides the system's then): Month, History and Accounts on
/// one bar of the system's glass, over the wall's fade, the chosen tab under a pill of the system's glass
/// (`LookGlass.pill`) with its symbol and name in the chrome, the others plain; Search beside the bar
/// (`DashboardSearchButton`). The pill can be held and dragged along the bar: it follows the finger, the tab under it
/// lights up (one selection tick per tab crossed), and that tab is chosen when the finger lets go; a tap chooses the tab
/// tapped. The pill glides to the tab chosen; with Reduce Motion it jumps, also from tab to tab while held. Fixed sizes, as the system's bar: at the
/// accessibility text sizes a long press shows the tab in the large content viewer instead. The bar and Search are one
/// tab bar for VoiceOver, as the system's: each tab with its name, whether it is chosen and where it stands ("Tab, 1 of
/// 4"), chosen by activating it.
struct DashboardTabBar: View {
    let chosen: DashboardTab
    /// Search beside the bar, and how it is drawn; nil: no Search (the bundled sample).
    let search: DashboardSearchButton.Look?
    let choose: (DashboardTab) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The pill's centre while a finger holds the bar, along the row of tabs; nil at rest, and again when the system
    /// cancels the drag.
    @GestureState private var held: CGFloat?
    /// The row of tabs' width.
    @State private var width: CGFloat = 0

    /// The bar's height, the space between the bar and its tabs, and the space between the bar and Search.
    private static let height: CGFloat = 64
    private static let inset: CGFloat = 4
    private static let gap: CGFloat = 6
    private static var tabs: [DashboardTab] { DashboardTab.onBar }

    var body: some View {
        HStack(spacing: Self.gap) {
            bar
            if let search {
                DashboardSearchButton(look: search, chosen: chosen == .search, size: Self.height) { choose(.search) }
            }
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .background(alignment: .top) { BarFade() }
        .sensoryFeedback(.selection, trigger: lit)
    }

    /// The tab lit: the one under the finger while the bar is held, else the one chosen.
    private var lit: DashboardTab { held.map(tab(at:)) ?? chosen }

    /// One tab's width.
    private var step: CGFloat { width / CGFloat(max(Self.tabs.count, 1)) }

    private var bar: some View {
        HStack(spacing: 0) {
            ForEach(Self.tabs, id: \.self) { item($0) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(alignment: .leading) { pill }
        .padding(Self.inset)
        .frame(height: Self.height)
        .glassEffect(.regular, in: Capsule())
        .contentShape(Capsule())
        .gesture(touch)
    }

    /// Where the pill stands: under the finger while held (with Reduce Motion on the tab under it), else on the tab
    /// chosen (none while Search shows).
    private var pillCentre: CGFloat? {
        if let held, !reduceMotion { return held }
        return Self.tabs.firstIndex(of: lit).map { (CGFloat($0) + 0.5) * step }
    }

    @ViewBuilder private var pill: some View {
        if let centre = pillCentre, step > 0 {
            Capsule().fill(.clear)
                .glassEffect(LookGlass.pill, in: Capsule())
                .frame(width: step)
                .scaleEffect(held == nil ? 1 : 1.06)
                .padding(.leading, centre - step / 2)
                .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: chosen)
                .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: held == nil)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// The tab at `x` along the row of tabs.
    private func tab(at x: CGFloat) -> DashboardTab {
        let index = Int((x / max(step, 1)).rounded(.down))
        return Self.tabs[min(max(index, 0), Self.tabs.count - 1)]
    }

    /// The bar's one gesture, which tells a drag from a tap: a finger that moves far enough is a drag, and the pill
    /// follows it; where it lets go, `TabBarTouch.drag` decides. A finger lifted before that is a tap on the tab under it
    /// (`TabBarTouch.tap`). No tab has a gesture of its own, so none can win over the drag.
    private var touch: some Gesture {
        DragGesture(minimumDistance: TabBarTouch.dragDistance)
            .updating($held) { value, state, _ in
                guard step > 0 else { return }
                state = min(max(value.location.x - Self.inset, step / 2), width - step / 2)
            }
            .onEnded { value in
                if let choice = TabBarTouch.drag.choice(released: tab(along: value.location.x), chosen: chosen) {
                    choose(choice)
                }
            }
            .exclusively(before: SpatialTapGesture().onEnded { value in
                if let choice = TabBarTouch.tap.choice(released: tab(along: value.location.x), chosen: chosen) {
                    choose(choice)
                }
            })
    }

    /// The tab under a finger at `x` across the bar, its inset included.
    private func tab(along x: CGFloat) -> DashboardTab {
        tab(at: min(max(x - Self.inset, 0), max(width - 1, 0)))
    }

    private func item(_ tab: DashboardTab) -> some View {
        let isChosen = tab == chosen
        return VStack(spacing: 3) {
            TabSymbol(tab: tab, chosen: tab == lit)
            Text(verbatim: tab.title()).font(.system(size: 10.5, weight: .semibold))
                .lineLimit(1)
                .tabItemStyle(chosen: tab == lit)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: tab.title()))
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose(tab) }
        .accessibilityIdentifier("tab-\(tab.rawValue)")
        .accessibilityShowsLargeContentViewer {
            Image(systemName: tab.symbol)
            Text(verbatim: tab.title())
        }
    }
}

/// What a finger on the own bar chooses, by the kind of touch the bar recognised. A tap chooses the tab tapped; on the
/// tab shown that takes its pages back to the first (`DashboardCover.choose`), as the system's bar does. A drag chooses
/// only another tab: let go over the tab shown it changes nothing, wherever it went on the way and however close to
/// where it began it ends.
enum TabBarTouch {
    case tap, drag

    /// How far a finger moves before the bar takes it for a drag.
    static let dragDistance: CGFloat = 10

    func choice(released: DashboardTab, chosen: DashboardTab) -> DashboardTab? {
        switch self {
        case .tap: released
        case .drag: released == chosen ? nil : released
        }
    }
}

/// Search beside the tab bar: its symbol on the bar's glass, a circle as large as the bar is high, or the symbol alone
/// in the chrome with a 44 pt tap area. VoiceOver reads "Search" and whether it is shown.
struct DashboardSearchButton: View {
    enum Look { case glass, plain }

    let look: Look
    let chosen: Bool
    /// The glass circle's size, the bar's height.
    let size: CGFloat
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            switch look {
            case .glass:
                symbol.tabItemStyle(chosen: chosen)
                    .frame(width: size, height: size)
                    .background { BarGlass(shape: Circle()) }
                    .contentShape(Circle())
            case .plain:
                symbol.tabItemStyle(chosen: true)
                    .frame(width: max(44, size * 0.75), height: size)
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: DashboardTab.search.title()))
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("tab-search")
        .accessibilityShowsLargeContentViewer {
            Image(systemName: DashboardTab.search.symbol)
            Text(verbatim: DashboardTab.search.title())
        }
    }

    private var symbol: some View {
        Image(systemName: DashboardTab.search.symbol).font(.system(size: 22, weight: chosen ? .semibold : .medium))
    }
}

/// A tab's symbol: filled where the symbol has a filled form and the tab is chosen, as the system's bar draws it.
private struct TabSymbol: View {
    let tab: DashboardTab
    let chosen: Bool

    var body: some View {
        Image(systemName: tab.symbol).font(.system(size: 21, weight: .regular))
            .symbolVariant(chosen && tab.fillsWhenChosen ? .fill : .none)
            .frame(height: 27)
            .tabItemStyle(chosen: chosen)
    }
}

private extension View {
    /// A tab's symbol or name: in the chrome of the tab symbol (the finish's tint) when chosen, else plain.
    func tabItemStyle(chosen: Bool) -> some View { modifier(TabItemStyle(chosen: chosen)) }
}

private struct TabItemStyle: ViewModifier {
    let chosen: Bool
    @Environment(\.chrome) private var chrome

    func body(content: Content) -> some View {
        if chosen {
            content.foregroundStyle(chrome.icon.style(in: .zero))
        } else {
            content.foregroundStyle(chrome.tabBar.item.color)
        }
    }
}
