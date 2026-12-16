import SwiftUI

// MARK: - Settings → Display

/// Settings → Display, Aresium's own section in the new look (in place of Dashboard): Add up same names, and the light
/// on the silver card.
struct DisplaySettingsSection: View {
    /// The person's choices of adding up; nil in the bundled sample.
    var sums: PaymentSums? = nil
    @StoredSilverLight private var light

    var body: some View {
        SettingsSection(String(localized: "Display")) {
            DisplaySettingsRows(sumsEverywhere: sums.map { sums in
                Binding(get: { sums.choices.everywhere }, set: { sums.setEverywhere($0) })
            }, light: light, opensLight: true)
        }
    }
}

/// Settings → Display's rows (one place for their words and look): Add up same names, then the light on the silver
/// card with its choice. The person's Settings binds them to the saved settings and opens the light's page; the tour's
/// Settings shows them as a picture of the same state (constant values, nothing opens).
struct DisplaySettingsRows: View {
    /// Add up same names everywhere; nil: unavailable in the bundled sample.
    var sumsEverywhere: Binding<Bool>? = nil
    let light: SilverLightSetting
    /// The light's row opens its page (`SilverLightScreen`).
    let opensLight: Bool
    @Environment(\.drawnLook) private var look

    var body: some View {
        if let sumsEverywhere {
            Toggle(isOn: sumsEverywhere) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add up same names").lookFont(15, weight: .medium).foregroundStyle(look.ink)
                    Text("One row with the sum per name and month").lookFont(12).foregroundStyle(look.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 58)
            .accessibilityIdentifier("sumEverywhere")
            SettingsDivider()
        }
        if opensLight {
            NavigationLink { SilverLightScreen() } label: { lightRow }
                .buttonStyle(SettingsRowStyle())
                .accessibilityIdentifier("silverLight")
        } else {
            lightRow.accessibilityIdentifier("silverLight")
        }
    }

    private var lightRow: some View {
        SettingsRow(title: String(localized: "Light on the silver card"), value: light.shortName,
                    trailing: opensLight ? .push : .none)
    }
}

// MARK: - Settings → Display → Light on the silver card

/// The light on the silver card: Still or Moves when you tilt, chosen as Appearance is (a checkmark on the chosen row),
/// with a line on what each does and, while Reduce Motion is on, that the light stays still.
struct SilverLightScreen: View {
    @StoredSilverLight private var light
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                SilverLightChoices(chosen: $light)
                FormNote(text: String(localized: "The light on the month's silver card stays still, or moves a little as you tilt the iPhone."))
                    .padding(.top, 2)
                if reduceMotion {
                    FormNote(text: String(localized: "Reduce Motion is on, so the light stays still."))
                }
            }
            .padding(.horizontal, 18).padding(.top, 22).padding(.bottom, 34)
        }
        .scrollIndicators(.hidden)
        .background { SettingsWall(accent: Palette.appAccent) }
        .navigationTitle(Text("Light on the silver card"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The two choices for the light, one row each with a checkmark on the chosen one (also in the look sampler).
struct SilverLightChoices: View {
    @Binding var chosen: SilverLightSetting
    @Environment(\.drawnLook) private var look

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(SilverLightSetting.allCases.enumerated()), id: \.element) { index, option in
                if index > 0 { SettingsDivider() }
                row(option)
            }
        }
        .glassCard()
    }

    private func row(_ option: SilverLightSetting) -> some View {
        let selected = chosen == option
        return Button { chosen = option } label: {
            HStack(spacing: 10) {
                Text(verbatim: option.name).lookFont(15, weight: .medium).foregroundStyle(look.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                // Only the chosen row has the mark (one made invisible stays in the accessibility tree as "Selected").
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(look.accent(Palette.appAccent) ?? look.ink)
                }
            }
            .frame(minHeight: 50).padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsRowStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("silverLight-\(option.rawValue)")
    }
}
