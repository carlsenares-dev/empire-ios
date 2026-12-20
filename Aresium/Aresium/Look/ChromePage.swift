import SwiftUI

/// A page pushed from the Month screen in its chrome look: the plain back chevron at the start, the page's name in the
/// middle (with a symbol before it and a line under it where the page has them) and a button at the end where the page
/// has one, standing on the top's colour while what scrolls goes under them; then the page's content on the wall. At the
/// accessibility sizes the name has a line of its own under the buttons, so a long word keeps its line. The back swipe
/// stays the system's.
struct ChromePage<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    /// The category's symbol before the name, always in steel.
    var symbol: String? = nil
    /// A button at the header's end, its word alone without glass, as the back chevron (an account's Edit).
    var action: ChromePageAction? = nil
    /// Its numbers' store: while they load, and when they could not, the page says so with Retry (`LookStatus`).
    let store: DashboardStore
    let back: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity)
                .padding(.bottom, LookSpace.section)
        }
        .refreshable { await store.reload() }
        .scrollBounceBehavior(.always)
        // Before the header: its buttons are no control the tour scrolls to, and places are measured under it.
        .tourScrollsToTarget()
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                ChromeHeader(title: title, subtitle: subtitle, symbol: symbol, back: back) {
                    if let action {
                        Button(action: action.perform) {
                            Text(verbatim: action.title).scaledFont(17)
                                .foregroundStyle(AresiumColor.steel)
                                .padding(.horizontal, 10).frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .accessibilityIdentifier(action.identifier)
                    }
                }
                LookStatus(store: store).padding(.horizontal, LookSpace.margin)
            }
            .background(alignment: .top) { HeaderGround() }
        }
        .foregroundStyle(AresiumColor.ink)
        .background { AresiumWall() }
    }
}

/// A chrome page's header: the plain back chevron at the start, the page's name in the middle (with a symbol before it
/// and a line under it where the page has them) and the page's buttons at the end, plain symbols or words without glass.
/// At the accessibility sizes the name has a line of its own under the buttons, so a long word keeps its line. It
/// stands on what is behind it; the page puts it on the top's colour (`HeaderGround`).
struct ChromeHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    /// The category's symbol before the name, always in steel.
    var symbol: String? = nil
    let back: () -> Void
    /// The name is VoiceOver's drop point for files (`FileDropPoint`).
    var dropPoint = false
    @ViewBuilder var trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The end buttons' width, so the name keeps clear of them on both sides and stays centred.
    @State private var trailingWidth: CGFloat = 0
    /// The header's width, to tell whether a centred name still has room.
    @State private var width: CGFloat = 0
    /// The back button's side: its width and the space to the name.
    private static var leadingClear: CGFloat { 54 }
    /// The least width a centred name keeps; below it the name keeps clear of each side's own buttons only.
    private static var nameMinimum: CGFloat { 150 }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 4) {
                    buttons
                    name(stacked: true).padding(.horizontal, 20)
                }
            } else {
                // The name in the middle, clear of the buttons on either side, so it stays centred on the screen; with
                // so many end buttons that a centred name would keep too little width, it keeps clear of each side's
                // own and wraps there.
                ZStack(alignment: .top) {
                    name(stacked: false)
                        .frame(minHeight: 44)
                        .frame(maxWidth: .infinity)
                        .padding(.leading, nameClear.leading)
                        .padding(.trailing, nameClear.trailing)
                    buttons
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            }
        }
        .padding(.top, 4).padding(.bottom, 8)
        .foregroundStyle(AresiumColor.ink)
    }

    /// The space the name keeps from each edge: the wider side's on both, so it stays centred, unless that leaves it
    /// less than `nameMinimum`; then each side's own.
    private var nameClear: (leading: CGFloat, trailing: CGFloat) {
        let trailing = max(Self.leadingClear, trailingWidth + 20)
        let centred = max(Self.leadingClear, trailing)
        guard width > 0, width - 2 * centred < Self.nameMinimum else { return (centred, centred) }
        return (Self.leadingClear, trailing)
    }

    private var buttons: some View {
        HStack {
            LookBack(action: back)
            Spacer(minLength: 0)
            HStack(spacing: 0) { trailing }
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { trailingWidth = $0 }
        }
        .padding(.horizontal, 10)
    }

    /// The name (with its symbol: before it, or over it where the name has a line of its own) and the line under it. They
    /// stay at the top while the page scrolls, so they stop growing at the first accessibility size, where a long name
    /// would otherwise take a third of the screen.
    private func name(stacked: Bool) -> some View {
        VStack(spacing: 2) {
            let layout = stacked ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 7))
            layout {
                if let symbol { LookSymbol(name: symbol, drawn: .title) }
                ChromePageTitle(title: title)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("pageTitle")
            .modifier(FileDropPoint(on: dropPoint))
            if let subtitle {
                Text(verbatim: subtitle).font(.system(.footnote)).foregroundStyle(AresiumColor.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .wrapsBetweenWords()
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

struct ChromePageTitle: View {
    let title: String

    var body: some View {
        LongWords(title).font(.system(.headline))
            .multilineTextAlignment(.center)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// A header button: a plain steel symbol, no glass, 44 pt to tap, as the back chevron.
struct ChromeIconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .scaledFont(18, weight: .medium)
                .foregroundStyle(AresiumColor.steel)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: label))
    }
}

/// The actions offered by the list on screen.
struct ListActionsMenu: View {
    struct Sums {
        let on: Bool
        let toggle: () -> Void
    }

    let select: (() -> Void)?
    let sums: ListActionsMenu.Sums?

    var body: some View {
        Menu {
            if let select {
                Button("Select", action: select)
            }
            if let sums {
                Button(action: sums.toggle) {
                    if sums.on {
                        Label("Sum same names", systemImage: "checkmark")
                    } else {
                        Text("Sum same names")
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .scaledFont(18, weight: .medium)
                .foregroundStyle(AresiumColor.steel)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("More"))
        .accessibilityIdentifier("listActions")
    }
}

/// A button at the end of a chrome page's header.
struct ChromePageAction {
    let title: String
    let identifier: String
    let perform: () -> Void
}

/// An amount as the big chrome number draws it: its sign, the currency before or after the digits as the language
/// writes it, and the digits, each in the big chrome, at a number size of `size` with the sign and the currency in
/// proportion, on one line.
struct ChromeFigure: View {
    let hero: MonthRoot.Hero
    let size: CGFloat
    let reduceMotion: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if !hero.sign.isEmpty {
                part(hero.sign, size: size * 44 / 72, weight: .medium)
                    .baselineOffset(size * 6 / 72).padding(.trailing, size * 3 / 72)
            }
            if !hero.prefix.isEmpty {
                part(hero.prefix, size: size * 40 / 72, weight: .medium).padding(.trailing, size * 6 / 72)
            }
            part(hero.number, size: size, weight: .semibold).tracking(-2 * size / 72)
            if !hero.suffix.isEmpty {
                part(hero.suffix, size: size * 40 / 72, weight: .medium).padding(.leading, size * 8 / 72)
            }
        }
        .fixedSize()
    }

    private func part(_ text: String, size: CGFloat, weight: Font.Weight) -> some View {
        Text(verbatim: text).font(.system(size: size, weight: weight)).monospacedDigit()
            .contentTransition(reduceMotion ? .opacity : .numericText())
            .chromeText(\.big)
    }
}

/// A page’s main amount and its optional caption, centred under the header.
struct PageFigure: View {
    let amount: String
    var caption: String? = nil
    var size: CGFloat = 42
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    var body: some View {
        VStack(spacing: 2) {
            ViewThatFits(in: .horizontal) {
                ForEach([1.0, 0.8, 0.62, 0.48], id: \.self) { step in
                    ChromeFigure(hero: MonthRoot.Hero(amount), size: size * min(scale, 1.6) * step,
                                 reduceMotion: reduceMotion)
                }
            }
            if let caption {
                Text(verbatim: caption).font(.system(.body)).foregroundStyle(AresiumColor.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .wrapsBetweenWords()
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [amount, caption].compactMap { $0 }.joined(separator: ", ")))
    }
}

/// A list’s signed total beside its payment count.
struct ChromeTotal: View {
    let amount: String
    var caption: String? = nil
    let reduceMotion: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    /// The amount's size at the default text size.
    private static let size: CGFloat = 42

    var body: some View {
        // The caption moves under the amount before the amount gets smaller.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                number(1)
                if let caption { words(caption).fixedSize() }
            }
            VStack(alignment: .leading, spacing: 2) {
                ViewThatFits(in: .horizontal) {
                    ForEach([1.0, 0.8, 0.62, 0.48], id: \.self) { step in number(step) }
                }
                if let caption { words(caption).fixedSize(horizontal: false, vertical: true).wrapsBetweenWords() }
            }
        }
    }

    private func number(_ step: CGFloat) -> some View {
        let size = Self.size * min(scale, 1.6) * step
        return Text(verbatim: amount).font(.system(size: size, weight: .semibold)).monospacedDigit()
            .tracking(-size / Self.size)
            .contentTransition(reduceMotion ? .opacity : .numericText())
            .chromeText(\.big)
            .fixedSize()
    }

    private func words(_ text: String) -> some View {
        Text(verbatim: text).font(.system(.body)).foregroundStyle(AresiumColor.muted)
    }
}
