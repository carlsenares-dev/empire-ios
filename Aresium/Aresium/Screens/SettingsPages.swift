import SwiftUI

// MARK: - Settings → Look and Lists

/// The top of Aresium's Settings: Look (the appearance, the accent, the category symbols, the chrome, the app icon) and
/// Lists (how payments are listed), each a page of its own, in one card without a heading.
struct SettingsPagesSection: View {
    let holder: PhoneStoreHolder
    /// The person's choices of adding up; nil in the bundled sample.
    let sums: PaymentSums?
    #if DEBUG
    /// Screenshots: `-openLook` opens Settings → Look at once (`-openAppearance` Look and then Appearance on it),
    /// `-openLists` Settings → Lists.
    @State private var showsLook = LaunchArguments.current.contains("-openLook")
        || LaunchArguments.current.contains("-openAppearance")
    @State private var showsLists = LaunchArguments.current.contains("-openLists")
    #else
    @State private var showsLook = false
    @State private var showsLists = false
    #endif

    /// Lists has rows: its choices are the person's own data's.
    private var offersLists: Bool { holder.phone != nil }

    var body: some View {
        VStack(spacing: 0) {
            Button { showsLook = true } label: {
                SettingsRow(symbol: "paintpalette", title: String(localized: "Look"))
            }
            .buttonStyle(SettingsRowStyle())
            .accessibilityIdentifier("settingsLook")
            if offersLists {
                SettingsDivider()
                Button { showsLists = true } label: {
                    SettingsRow(symbol: "list.bullet", title: String(localized: "Lists"))
                }
                .buttonStyle(SettingsRowStyle())
                .accessibilityIdentifier("settingsLists")
            }
        }
        .glassCard()
        .padding(.top, 26)
        // Both are `SettingsPage`s, whose frame already goes back as Settings asks (`settingsBack`).
        .navigationDestination(isPresented: $showsLook) { LookSettingsScreen() }
        .navigationDestination(isPresented: $showsLists) { ListsSettingsScreen(holder: holder, sums: sums) }
    }
}

/// Settings → Look: every display choice, grouped by what it changes (Colours, Chrome), then the app icon.
struct LookSettingsScreen: View {

    var body: some View {
        SettingsPage(title: String(localized: "Look")) {
            DisplaySettingsSection()
            AppIconSettingsSection()
        }
    }
}

/// Settings → Lists: adding up same names, own names, taking off money paid back and PayPal purchases paid by card.
struct ListsSettingsScreen: View {
    let holder: PhoneStoreHolder
    let sums: PaymentSums?

    var body: some View {
        SettingsPage(title: String(localized: "Lists")) {
            if holder.phone != nil {
                VStack(spacing: 0) {
                    if let sums {
                        AddUpSameNamesRow(isOn: Binding(get: { sums.choices.everywhere },
                                                        set: { sums.setEverywhere($0) }))
                        SettingsDivider()
                    }
                    OwnNamesSetting(dashboard: holder.dashboard)
                    SettingsDivider()
                    SubtractPaybacksSetting(dashboard: holder.dashboard)
                    if let setting = holder.dashboard.paypalCardSetting {
                        SettingsDivider()
                        PaypalCardSettingRow(setting: setting, dashboard: holder.dashboard)
                    }
                }
                .glassCard()
                .padding(.top, 26)
            }
        }
    }
}

/// A Settings page of Aresium's own: its title in the bar and its sections on the wall, as Own code.
struct SettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        AccountPageFrame(title: Text(verbatim: title), accent: nil) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content() }
                    .padding(.horizontal, 18).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        } actions: {}
    }
}

/// Add up same names: one row with the sum per name and month, everywhere.
struct AddUpSameNamesRow: View {
    @Binding var isOn: Bool
    @Environment(\.drawnLook) private var look

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Add up same names").lookFont(15, weight: .medium).foregroundStyle(look.ink)
                Text("One sum per name and month").lookFont(12).foregroundStyle(look.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .settingsSymbol("sum")
        .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 58)
        .accessibilityIdentifier("sumEverywhere")
    }
}
