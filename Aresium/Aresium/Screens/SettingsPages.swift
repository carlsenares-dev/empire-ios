import SwiftUI

// MARK: - Settings → Look and Lists

/// The top of Aresium's Settings: Look (the accent, the chrome, the category symbols, the tab bar, the app icon) and
/// Lists (how payments are listed), each a page of its own, in one card without a heading.
struct SettingsPagesSection<Dashboard: View>: View {
    let holder: PhoneStoreHolder
    /// The person's choices of adding up; nil in the bundled sample.
    let sums: PaymentSums?
    /// The new look: the chrome choices on Look; the old look: the dashboard's choices on Lists.
    let redesign: Bool
    /// The old look's dashboard choices, on Lists.
    @ViewBuilder let dashboard: () -> Dashboard
    #if DEBUG
    /// Screenshots: `-openLook` opens Settings → Look at once, `-openLists` Settings → Lists.
    @State private var showsLook = LaunchArguments.current.contains("-openLook")
    @State private var showsLists = LaunchArguments.current.contains("-openLists")
    #else
    @State private var showsLook = false
    @State private var showsLists = false
    #endif

    /// Lists has rows: the old look's dashboard choices, or the person's own data's.
    private var offersLists: Bool { !redesign || holder.phone != nil }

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
        .navigationDestination(isPresented: $showsLook) { LookSettingsScreen(redesign: redesign) }
        .navigationDestination(isPresented: $showsLists) {
            ListsSettingsScreen(holder: holder, sums: sums, redesign: redesign, dashboard: dashboard)
        }
    }
}

/// Settings → Look: the accent and the chrome's choices (new look only), then the app icon.
struct LookSettingsScreen: View {
    let redesign: Bool

    var body: some View {
        SettingsPage(title: String(localized: "Look")) {
            if redesign { DisplaySettingsSection() }
            AppIconSettingsSection()
        }
    }
}

/// Settings → Lists: adding up same names, own names and taking off money paid back, and in the old look the
/// dashboard's choices.
struct ListsSettingsScreen<Dashboard: View>: View {
    let holder: PhoneStoreHolder
    let sums: PaymentSums?
    let redesign: Bool
    @ViewBuilder let dashboard: () -> Dashboard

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
                }
                .glassCard()
                .padding(.top, 26)
            }
            if !redesign { dashboard() }
        }
    }
}

/// A Settings page of Aresium's own: its title in the bar and its sections on the wall, as Own code.
private struct SettingsPage<Content: View>: View {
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
