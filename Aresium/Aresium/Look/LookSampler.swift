#if DEBUG
import SwiftUI
import UIKit

/// DEBUG `-lookSampler`: the redesign's look on one page, for screenshots before any screen uses it. Every
/// type style at the text size set and at the largest one, every colour token with its value, the silver panel with
/// a made-up statement, steel links and the light's two settings (the real setting, so the panel shows what it does),
/// the band at both ends of its travel, and shared pieces in the new look (a Settings section with a switch, form
/// buttons, the undo bar, a tour card). Light and dark with `-appearance light|dark`, Wine with `-aresium.red YES`.
/// `-samplerPart type|largest|colours|panel|travel|pieces` shows one part (`type`: at the text size set; `largest`: at
/// the largest); `-samplerPart wine` the three pairs of steel and silver Wine's were picked from, on the Wine ground
/// whatever the appearance (`-samplerCandidate 0|1|2`: one of them, with a chosen row in its steel). Where there is no
/// device motion, `-silverSweep` sways the light by itself and `-silverBand start|end|<place>` holds it (`SilverTilt`).
struct LookSampler: View {
    static var isOn: Bool { LaunchArguments.current.contains("-lookSampler") }

    private let part = LaunchArguments.value("-samplerPart")
    @State private var switchOn = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                if part == "wine" {
                    WineCandidates(only: LaunchArguments.value("-samplerCandidate").flatMap(Int.init))
                } else {
                    if shows("type") { TypeStyles() }
                    if shows("largest") { TypeStyles().dynamicTypeSize(.accessibility5) }
                    if shows("colours") { ColourTokens() }
                    if shows("panel") {
                        SampleStatement(silver: AresiumColor.silver)
                        SampleLinks(steel: AresiumColor.steel)
                        LightChoice()
                    }
                    if shows("travel") { BandTravel() }
                    if shows("pieces") { pieces }
                }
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
            TourCard(count: String(localized: "Tour · \(3) of \(22)"), text: Text(TourStep.welcome.text(in: .standard)),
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
        let silver = AresiumColor.silver
        return [("ground", AresiumColor.ground), ("ink", AresiumColor.ink), ("ink 2", AresiumColor.ink2),
                ("ink 3", AresiumColor.ink3), ("fill", AresiumColor.fill), ("line", AresiumColor.line),
                ("steel", AresiumColor.steel), ("silver start", silver.start), ("silver shade", silver.shade),
                ("silver band", silver.band), ("silver glow", silver.glow), ("silver end", silver.end)]
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                  alignment: .leading, spacing: 12) {
            ForEach(tokens, id: \.0) { name, token in
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(token)
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(AresiumColor.ink3))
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

/// A made-up month's statement on the silver panel: income, expenses, the rule that means "sum", and the result as the
/// one large figure.
private struct SampleStatement: View {
    let silver: AresiumSilver
    /// A fixed place for the band; nil: where the app's light puts it.
    var band: Double? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            line(String(localized: "Income"), SampleMoney.euros(260_000, plus: true))
            line(String(localized: "Expenses"), SampleMoney.euros(-170_300))
            Rectangle().fill(AresiumColor.ink).frame(height: 1.5).padding(.vertical, 6)
            // Side by side while both fit on one line, else the figure below its word (larger text sizes).
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Result").aresiumType(.bodyStrong).fixedSize()
                    Spacer(minLength: 12)
                    Text(verbatim: SampleMoney.euros(89_700, plus: true)).aresiumType(.figure).fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Result").aresiumType(.bodyStrong)
                    Text(verbatim: SampleMoney.euros(89_700, plus: true)).aresiumType(.figure)
                        .lineLimit(1).minimumScaleFactor(0.5)
                }
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .silverPanel(band: band, silver: silver)
    }

    private func line(_ label: String, _ amount: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: label).aresiumType(.body).foregroundStyle(AresiumColor.ink2).fixedSize()
                Spacer(minLength: 12)
                Text(verbatim: amount).aresiumType(.bodyStrong).fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: label).aresiumType(.body).foregroundStyle(AresiumColor.ink2)
                Text(verbatim: amount).aresiumType(.bodyStrong).lineLimit(1).minimumScaleFactor(0.5)
            }
        }
        .frame(minHeight: 44)
    }
}

/// Two links in steel, as under the statement.
private struct SampleLinks: View {
    let steel: LookColor

    var body: some View {
        let month = Text(verbatim: String(localized: "\(SampleMoney.monthName) so far") + " ›")
        let accounts = Text(verbatim: String(localized: "Accounts") + " ›")
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 28) { month.fixedSize(); accounts.fixedSize() }
            VStack(alignment: .leading, spacing: 8) { month; accounts }
        }
        .aresiumType(.body)
        .foregroundStyle(steel)
    }
}

/// Settings → Display's light on the silver card, on the real setting, and where the app's light puts the band now.
private struct LightChoice: View {
    @AppStorage(SilverLightSetting.key) private var light = SilverLightSetting.standard
    @Environment(\.silverLight) private var silverLight

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Light on the silver card").aresiumType(.note).foregroundStyle(AresiumColor.ink2)
            SilverLightChoices(chosen: $light)
            Text(verbatim: "band \(place(silverLight?.band ?? SilverSheen.still)) · travel "
                 + "\(place(SilverSheen.travel.lowerBound))–\(place(SilverSheen.travel.upperBound))")
                .aresiumType(.note).monospacedDigit().foregroundStyle(AresiumColor.ink2)
        }
    }

    private func place(_ value: Double) -> String { String(format: "%.3f", value) }
}

/// The band at the start of its travel, still and at its end, each on the made-up statement.
private struct BandTravel: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach([("start", SilverSheen.travel.lowerBound), ("still", SilverSheen.still),
                     ("end", SilverSheen.travel.upperBound)], id: \.0) { name, band in
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: "\(name) \(String(format: "%.2f", band))").aresiumType(.note)
                        .foregroundStyle(AresiumColor.ink2)
                    SampleStatement(silver: AresiumColor.silver, band: band)
                }
            }
        }
    }
}

/// Wine's three candidate pairs of steel and silver, each on the Wine ground with the statement and the links.
private struct WineCandidates: View {
    /// One candidate by its place in the list; nil: all three.
    let only: Int?

    var body: some View {
        let all = AresiumColor.wineCandidates
        let shown = only.map { all.indices.contains($0) ? [all[$0]] : [] } ?? all
        VStack(alignment: .leading, spacing: 22) {
            ForEach(shown, id: \.name) { candidate in
                VStack(alignment: .leading, spacing: 12) {
                    Text(verbatim: candidate.name).aresiumType(.note).foregroundStyle(AresiumColor.ink2)
                    SampleStatement(silver: candidate.silver)
                    SampleLinks(steel: candidate.steel)
                    if only != nil { chosen(candidate.steel) }
                }
            }
        }
        .padding(16)
        .background(AresiumColor.ground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .foregroundStyle(AresiumColor.ink)
        .environment(\.showsExtraAppearance, true)
    }
}

extension WineCandidates {
    /// What is chosen, in the candidate's steel: a row of Settings → Appearance with its checkmark.
    private func chosen(_ steel: LookColor) -> some View {
        HStack {
            Text("Wine").aresiumType(.body)
            Spacer(minLength: 12)
            Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(steel)
        }
        .padding(.horizontal, 16).frame(minHeight: 50)
        .background(AresiumColor.fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.top, 8)
    }
}

/// The made-up statement's figures, in the app's language.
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
