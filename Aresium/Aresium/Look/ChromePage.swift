import SwiftUI

/// A page pushed from the Month screen in its chrome look: the plain back chevron at the start and the page's name in
/// the middle (with a symbol before it and a line under it where the page has them), standing on the top's colour while
/// what scrolls goes under them; then the page's content on the wall. The back swipe stays the system's.
struct ChromePage<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    /// The category's symbol before the name, always in steel.
    var symbol: String? = nil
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
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                header
                LookStatus(store: store).padding(.horizontal, LookSpace.margin)
            }
            .background(alignment: .top) { HeaderGround() }
        }
        .foregroundStyle(AresiumColor.ink)
        .background { AresiumWall() }
    }

    /// The name in the middle, clear of the back button on either side, so it stays centred on the screen.
    private var header: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 2) {
                HStack(spacing: 7) {
                    if let symbol { LookSymbol(name: symbol, drawn: .title) }
                    Text(verbatim: title).font(.system(.headline))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("pageTitle")
                if let subtitle {
                    Text(verbatim: subtitle).font(.system(.footnote)).foregroundStyle(AresiumColor.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(minHeight: 44)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 54)
            HStack {
                LookBack(action: back)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
        }
        .padding(.top, 4).padding(.bottom, 8)
    }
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
