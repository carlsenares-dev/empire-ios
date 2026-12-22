import SwiftUI

/// Settings → Appearance: like the iPhone, light or dark, and after them the extra appearance the app's look offers
/// (Aresium's Wine; `AppearanceSetting`). The app (this page and Settings with it) fades to it, without a restart.
struct AppearanceScreen: View {
    let app: SettingsApp
    @AppStorage(Appearance.key) private var saved = Appearance.iPhone.rawValue
    @Environment(\.drawnLook) private var look
    @Environment(\.changeLook) private var changeLook

    var body: some View {
        ExtraAppearanceFlag(extra: look.extraAppearance) { extraOn in
            let setting = AppearanceSetting(saved: Appearance(saved: saved), extraOn: extraOn.wrappedValue,
                                            offered: look.extraAppearance)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(setting.options.enumerated()), id: \.element) { index, option in
                        if index > 0 { SettingsDivider(symbols: false) }
                        row(option, in: setting) {
                            var chosen = setting
                            chosen.choose(option)
                            changeLook(fading: option != setting.chosen) {
                                saved = chosen.saved.rawValue
                                if chosen.extraOn != extraOn.wrappedValue { extraOn.wrappedValue = chosen.extraOn }
                            }
                        }
                    }
                }
                .glassCard()
                .padding(.horizontal, 18).padding(.top, 22).padding(.bottom, 34)
            }
            .scrollIndicators(.hidden)
            .background { SettingsWall(accent: app.accent) }
            .navigationTitle(Text("Appearance", tableName: "Shared"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func row(_ option: AppearanceOption, in setting: AppearanceSetting,
                     choose: @escaping () -> Void) -> some View {
        let selected = setting.chosen == option
        return Button(action: choose) {
            HStack(spacing: 10) {
                Text(verbatim: setting.name(of: option)).lookFont(15, weight: .medium).foregroundStyle(look.ink)
                Spacer(minLength: 12)
                SettingsCheckmark(tint: look.accent(app.accent) ?? look.ink)
                    .opacity(selected ? 1 : 0)
            }
            .frame(minHeight: 50).padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsRowStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Settings' Appearance row with the chosen appearance, opening `AppearanceScreen`: under General, or on the app's own
/// look page where `EmpireAppIdentity.appearanceInOwnLook` says so.
struct AppearanceSettingsRow: View {
    let app: SettingsApp
    @AppStorage(Appearance.key) private var saved = Appearance.iPhone.rawValue
    @Environment(\.drawnLook) private var look
    #if DEBUG
    /// Screenshots: `-openAppearance` opens Appearance at once.
    @State private var showsAppearance = LaunchArguments.current.contains("-openAppearance")
    #else
    @State private var showsAppearance = false
    #endif

    var body: some View {
        ExtraAppearanceFlag(extra: look.extraAppearance) { extraOn in
            let setting = AppearanceSetting(saved: Appearance(saved: saved), extraOn: extraOn.wrappedValue,
                                            offered: look.extraAppearance)
            Button { showsAppearance = true } label: {
                SettingsRow(symbol: "circle.lefthalf.filled", title: String(localized: LocalizedStringResource("Appearance", table: "Shared",
                                                                             locale: .appLanguage)),
                            value: setting.name(of: setting.chosen))
            }
            .buttonStyle(SettingsRowStyle())
        }
        .navigationDestination(isPresented: $showsAppearance) { AppearanceScreen(app: app).settingsBack() }
    }
}
