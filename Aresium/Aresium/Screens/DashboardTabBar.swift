import SwiftUI

/// The new look's tab bar, drawn by the app in place of the system's (`DashboardShell` hides that one): Month, History
/// and Accounts on one bar (`BarGlass`, over the wall's fade), the chosen tab on the chrome's clear glass (`ClearGlass`)
/// with its symbol and name in the chrome, the others plain; Search beside the bar (`DashboardSearchButton`). The pill moves to the
/// tab chosen, or with Reduce Motion fades there. Fixed sizes, as the system's bar: at the accessibility text sizes a
/// long press shows the tab in the large content viewer instead. The bar and Search are one tab bar for VoiceOver, as
/// the system's: each tab with its name, whether it is chosen and where it stands ("Tab, 1 of 4").
struct DashboardTabBar: View {
    let chosen: DashboardTab
    /// Search beside the bar, and how it is drawn; nil: no Search (the bundled sample).
    let search: DashboardSearchButton.Look?
    let choose: (DashboardTab) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pill

    /// The bar's height, the space between the bar and its tabs, and the space between the bar and Search.
    private static let height: CGFloat = 64
    private static let inset: CGFloat = 4
    private static let gap: CGFloat = 6

    var body: some View {
        HStack(spacing: Self.gap) {
            HStack(spacing: 0) {
                ForEach(DashboardTab.onBar, id: \.self) { tab in
                    item(tab)
                }
            }
            .padding(Self.inset)
            .frame(height: Self.height)
            .background { BarGlass(shape: Capsule()) }
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3), value: chosen)
            if let search {
                DashboardSearchButton(look: search, chosen: chosen == .search, size: Self.height) { choose(.search) }
            }
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .background(alignment: .top) { BarFade() }
    }

    private func item(_ tab: DashboardTab) -> some View {
        let isChosen = tab == chosen
        return Button { choose(tab) } label: {
            VStack(spacing: 3) {
                TabSymbol(tab: tab, chosen: isChosen)
                Text(verbatim: tab.title()).font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                    .tabItemStyle(chosen: isChosen)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isChosen { chosenPill }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: tab.title()))
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("tab-\(tab.rawValue)")
        .accessibilityShowsLargeContentViewer {
            Image(systemName: tab.symbol)
            Text(verbatim: tab.title())
        }
    }

    /// The chosen tab's clear glass pill: it moves from the tab chosen before, or with Reduce Motion fades in.
    @ViewBuilder private var chosenPill: some View {
        let glass = ClearGlass(shape: Capsule())
        if reduceMotion {
            glass.transition(.opacity)
        } else {
            glass.matchedGeometryEffect(id: "chosenTab", in: pill)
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
