#if DEBUG
import SwiftUI
import UIKit

/// DEBUG `-lookSampler`: the redesign's look on one page, for screenshots before any screen uses it. Every
/// type style at the text size set and at the largest one, every colour token with its value, the chrome's text parts
/// in every finish at the chosen level, and shared pieces in the new look (a Settings section with a switch, form
/// buttons, the undo bar, a tour card). Light and dark with `-appearance light|dark`, Wine with `-aresium.red YES`.
/// `-samplerPart type|largest|colours|chrome|pieces` shows one part (`type`: at the text size set; `largest`: at the
/// largest).
struct LookSampler: View {
    static var isOn: Bool { LaunchArguments.current.contains("-lookSampler") }

    private let part = LaunchArguments.value("-samplerPart")
    @State private var switchOn = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                if shows("type") { TypeStyles() }
                if shows("largest") { TypeStyles().dynamicTypeSize(.accessibility5) }
                if shows("colours") { ColourTokens() }
                if shows("chrome") { ChromeFinishes() }
                if shows("pieces") { pieces }
            }
            .padding(.horizontal, 24).padding(.vertical, 20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(AresiumColor.ink)
        .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
    }

    private func shows(_ name: String) -> Bool { part == nil || part == name }

    /// The shared pieces as Aresium's look draws them.
    private var pieces: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsSection(String(localized: LocalizedStringResource("General", table: "Shared", locale: .appLanguage))) {
                SettingsRow(title: String(localized: LocalizedStringResource("Language", table: "Shared",
                                                                             locale: .appLanguage)),
                            value: AppLanguage.current.name)
                SettingsDivider()
                Toggle(isOn: $switchOn) {
                    Text("Notifications", tableName: "Shared").lookFont(15, weight: .medium)
                }
                .toggleStyle(EmpireSwitchStyle(accent: Palette.appAccent))
                .frame(minHeight: 50).padding(.horizontal, 16)
            }
            .padding(.top, -26)                         // the section's own space above its heading
            VStack(spacing: 10) {
                Button {} label: { Text("Send", tableName: "Shared") }
                    .buttonStyle(FormButtonStyle(accent: Palette.appAccent))
                Button {} label: { Text("Cancel", tableName: "Shared") }
                    .buttonStyle(FormButtonStyle(kind: .secondary, accent: Palette.appAccent))
            }
            UndoBar(message: FixedCostWords.done(.takeOut, name: "Streamflix", side: .expenses),
                    accent: Palette.appAccent, undo: {})
                .padding(.horizontal, -18)
            TourCard(count: String(localized: "Step \(3) of \(22)"), text: Text(TourStep.welcome.text(in: .standard)),
                     step: 3, leave: Text("End tour"), main: Text("Next"), onLeave: {}, onMain: {}) { EmptyView() }
                .padding(.horizontal, -12)
        }
    }
}

/// Each type style with its measure and an example.
private struct TypeStyles: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: "text size \(typeSize)").aresiumType(.note).foregroundStyle(AresiumColor.ink2)
                .dynamicTypeSize(.large)
            ForEach(AresiumType.allCases, id: \.self) { style in sample(style) }
        }
    }

    private func sample(_ style: AresiumType) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            // The measure at one size, so at the largest text size the examples alone grow.
            Text(verbatim: "\(style) \(Int(style.size))").aresiumType(.note).foregroundStyle(AresiumColor.ink2)
                .dynamicTypeSize(.large)
            Text(verbatim: words(style)).aresiumType(style)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func words(_ style: AresiumType) -> String {
        switch style {
        case .title: String(localized: "Expenses")
        case .heading: String(localized: "Income")
        case .body: String(localized: "Accounts")
        case .bodyStrong: SampleMoney.euros(-170_312)
        case .note: String(localized: "\(SampleMoney.monthName) so far")
        case .figure: SampleMoney.euros(89_700, plus: true)
        }
    }
}

/// Every colour token, with its value in the look on screen.
private struct ColourTokens: View {
    @Environment(\.windowLook) private var look
    @Environment(\.colorScheme) private var scheme

    private var tokens: [(String, LookColor)] {
        [("ground", AresiumColor.ground), ("top", AresiumColor.top), ("ink", AresiumColor.ink),
         ("ink 2", AresiumColor.ink2), ("ink 3", AresiumColor.ink3), ("muted", AresiumColor.muted),
         ("dim", AresiumColor.dim), ("label", AresiumColor.label), ("link", AresiumColor.link),
         ("more", AresiumColor.more), ("fill", AresiumColor.fill), ("line", AresiumColor.line),
         ("steel", AresiumColor.steel), ("card top", AresiumColor.card.top), ("card bottom", AresiumColor.card.bottom)]
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                  alignment: .leading, spacing: 12) {
            ForEach(tokens, id: \.0) { name, token in
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: AresiumRadius.small, style: .continuous).fill(token)
                        .overlay(RoundedRectangle(cornerRadius: AresiumRadius.small, style: .continuous).strokeBorder(AresiumColor.ink3))
                        .frame(width: 36, height: 36)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: name).aresiumType(.note)
                        Text(verbatim: hex(token)).aresiumType(.note).foregroundStyle(AresiumColor.ink2)
                    }
                }
            }
        }
    }

    private func hex(_ token: LookColor) -> String {
        let style: UIUserInterfaceStyle = scheme == .dark ? .dark : .light
        let color = UIColor(token.color(look)).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return String(format: "#%02X%02X%02X", Int((red * 255).rounded()), Int((green * 255).rounded()),
                      Int((blue * 255).rounded()))
    }
}

/// The chrome's text parts in every finish, at the level and scope chosen, on the wall shown.
private struct ChromeFinishes: View {
    @Environment(\.chrome) private var chrome

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(ChromeFinish.allCases, id: \.self) { finish in
                let style = ChromeStyle(theme: chrome.theme, level: chrome.level, finish: finish, scope: chrome.scope)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: "\(finish.rawValue) · \(chrome.level.rawValue)").aresiumType(.note)
                        .foregroundStyle(AresiumColor.ink2)
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Text(verbatim: SampleMoney.euros(89_700, plus: true))
                            .font(.system(size: 52, weight: .semibold)).chromeText(fill: style.big)
                        Text(verbatim: SampleMoney.euros(260_000)).font(.system(size: 24, weight: .semibold))
                            .chromeText(fill: style.small)
                        Text(verbatim: "ARESIUM").font(AresiumFont.wordmark(19)).tracking(3.8)
                            .chromeText(fill: style.word)
                    }
                }
            }
        }
    }
}

private enum SampleMoney {
    static var monthName: String {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.current.locale
        formatter.setLocalizedDateFormatFromTemplate("LLLL")
        return formatter.string(from: DateComponents(calendar: .current, year: 2026, month: 12, day: 1).date ?? .now)
    }

    /// Whole euros with a real minus, or a plus where asked.
    static func euros(_ cents: Int, plus: Bool = false) -> String {
        let text = (abs(cents) / 100).formatted(.currency(code: "EUR").locale(AppLanguage.current.locale)
            .precision(.fractionLength(0)))
        return (cents < 0 ? "\u{2212}" : plus ? "+" : "") + text
    }
}
#endif
