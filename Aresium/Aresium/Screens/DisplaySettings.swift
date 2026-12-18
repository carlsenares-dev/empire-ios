import SwiftUI

// MARK: - Settings → Display

/// Settings → Display, Aresium's own section in the new look (in place of Dashboard): the accent's finish, what it
/// colours, how strongly the chrome shines, how category symbols are drawn, and Add up same names.
struct DisplaySettingsSection: View {
    /// The person's choices of adding up; nil in the bundled sample.
    var sums: PaymentSums? = nil
    @AppStorage(ChromeChoice.finishKey) private var finish: String?
    @AppStorage(ChromeChoice.scopeKey) private var scope: String?
    @AppStorage(ChromeChoice.levelKey) private var level: String?
    @AppStorage(ChromeChoice.iconsKey) private var icons: String?
    @AppStorage(ChromeChoice.tabBarKey) private var tabBar: String?

    var body: some View {
        SettingsSection(String(localized: "Display")) {
            DisplaySettingsRows(
                choices: DisplayChoices(finish: ChromeChoice.finish(finish), scope: ChromeChoice.scope(scope),
                                        level: ChromeChoice.level(level), icons: ChromeChoice.icons(icons),
                                        tabBar: ChromeChoice.tabBar(tabBar)),
                chooseFinish: { finish = $0.rawValue },
                sumsEverywhere: sums.map { sums in
                    Binding(get: { sums.choices.everywhere }, set: { sums.setEverywhere($0) })
                },
                opens: true)
        }
    }
}

/// Display's chrome choices as the rows show them.
struct DisplayChoices: Equatable {
    var finish = ChromeFinish.silver
    var scope = ChromeScope.everything
    var level = ChromeLevel.strong
    var icons = CategoryIconStyle.steel
    var tabBar = TabBarStyle.system
}

/// Settings → Display's rows (one place for their words and look): the accent's swatches, Accent on, Chrome, Category
/// icons, Tab bar, then Add up same names. The person's Settings binds them to the saved settings and opens each choice's page;
/// the tour's Settings shows them as a picture of the same state (nothing chosen, nothing opens).
struct DisplaySettingsRows: View {
    let choices: DisplayChoices
    /// A swatch was tapped.
    var chooseFinish: (ChromeFinish) -> Void = { _ in }
    /// Add up same names everywhere; nil: unavailable in the bundled sample.
    var sumsEverywhere: Binding<Bool>? = nil
    /// The choice rows open their pages.
    let opens: Bool
    @Environment(\.drawnLook) private var look

    var body: some View {
        AccentSwatches(chosen: choices.finish, choose: chooseFinish)
        SettingsDivider()
        choiceRow(String(localized: "Accent on"), value: choices.scope.name, id: "accentScope") {
            DisplayChoiceScreen(title: String(localized: "Accent on"), key: ChromeChoice.scopeKey,
                                fallback: ChromeScope.everything, name: \.name, id: "accentScope",
                                note: String(localized: "With Number and name, only the big numbers and the name Aresium take the accent; everything else stays silver."))
        }
        SettingsDivider()
        choiceRow(String(localized: "Chrome"), value: choices.level.name, id: "chromeLevel") {
            DisplayChoiceScreen(title: String(localized: "Chrome"), key: ChromeChoice.levelKey,
                                fallback: ChromeLevel.strong, name: \.name, id: "chromeLevel",
                                note: String(localized: "How strongly the numbers and the name shine."))
        }
        SettingsDivider()
        choiceRow(String(localized: "Category icons"), value: choices.icons.name, id: "categoryIconStyle") {
            DisplayChoiceScreen(title: String(localized: "Category icons"), key: ChromeChoice.iconsKey,
                                fallback: CategoryIconStyle.steel, name: \.name, id: "categoryIconStyle",
                                note: String(localized: "In steel like the rest, or each in its category's colour."))
        }
        SettingsDivider()
        choiceRow(String(localized: "Tab bar"), value: choices.tabBar.name, id: "tabBarStyle") {
            DisplayChoiceScreen(title: String(localized: "Tab bar"), key: ChromeChoice.tabBarKey,
                                fallback: TabBarStyle.system, name: \.name, id: "tabBarStyle",
                                note: String(localized: "Apple's own bar, or Aresium's with a pill you can drag from tab to tab."))
        }
        if let sumsEverywhere {
            SettingsDivider()
            Toggle(isOn: sumsEverywhere) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add up same names").lookFont(15, weight: .medium).foregroundStyle(look.ink)
                    Text("One row with the sum per name and month").lookFont(12).foregroundStyle(look.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .settingsSymbol("sum")
            .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 58)
            .accessibilityIdentifier("sumEverywhere")
        }
    }

    /// A choice row's symbol.
    private static func symbol(_ id: String) -> String {
        switch id {
        case "accentScope": "paintbrush"
        case "chromeLevel": "sparkles"
        case "tabBarStyle": "dock.rectangle"
        default: "circle.grid.2x2"
        }
    }

    @ViewBuilder
    private func choiceRow<Page: View>(_ title: String, value: String, id: String,
                                       @ViewBuilder page: @escaping () -> Page) -> some View {
        let row = SettingsRow(symbol: Self.symbol(id), title: title, value: value, trailing: opens ? .push : .none)
        if opens {
            NavigationLink { page() } label: { row }
                .buttonStyle(SettingsRowStyle())
                .accessibilityIdentifier(id)
        } else {
            row.accessibilityIdentifier(id)
        }
    }
}

// MARK: - The accent's swatches

/// "Accent" with the chosen finish's name, and the six finishes as small round swatches in their own chrome, the chosen
/// one ringed.
private struct AccentSwatches: View {
    let chosen: ChromeFinish
    let choose: (ChromeFinish) -> Void
    @Environment(\.drawnLook) private var look
    @Environment(\.chrome) private var chrome

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Accent").lookFont(15, weight: .medium).foregroundStyle(look.ink)
                Spacer(minLength: 0)
                Text(verbatim: chosen.name).lookFont(15).foregroundStyle(look.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Accent"))
            .accessibilityValue(Text(verbatim: chosen.name))
            .accessibilityIdentifier("accentChosen")
            // Six 44 pt places fit across at every text size; the swatches inside them stay small.
            HStack(spacing: 0) {
                ForEach(ChromeFinish.allCases, id: \.self) { finish in
                    swatch(finish)
                    if finish != ChromeFinish.allCases.last { Spacer(minLength: 0) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("accentPicker")
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 6)
    }

    private func swatch(_ finish: ChromeFinish) -> some View {
        let selected = finish == chosen
        let metal = ChromeStyle(theme: chrome.theme, level: chrome.level, finish: finish).big
        return Button { choose(finish) } label: {
            ZStack {
                Circle().strokeBorder(selected ? AnyShapeStyle(look.ink) : AnyShapeStyle(.clear), lineWidth: 1.5)
                    .frame(width: 38, height: 38)
                ChromeSwatch(fill: metal).frame(width: 28, height: 28)
            }
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: finish.name))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("accent-\(finish.rawValue)")
    }
}

/// A round piece of a chrome fill's metal (its light left out: on a small circle it reads as a stroke across it).
struct ChromeSwatch: View {
    let fill: ChromeFill
    @State private var size = CGSize(width: 28, height: 28)

    var body: some View {
        ZStack {
            if let metal = fill.layers.first { Circle().fill(metal.style(in: size)) }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .accessibilityHidden(true)
    }
}

// MARK: - A choice's page

/// One of Display's choices: its options as rows with a checkmark on the chosen one (as Appearance), and a line on what
/// it does. Kept under `key`; nothing stored is `fallback`.
struct DisplayChoiceScreen<Option>: View
where Option: RawRepresentable & CaseIterable & Hashable, Option.RawValue == String,
      Option.AllCases: RandomAccessCollection {
    let title: String
    let fallback: Option
    let name: KeyPath<Option, String>
    /// The rows' identifiers start with it (`<id>-<option>`).
    let id: String
    let note: String
    @AppStorage private var stored: String?
    @Environment(\.drawnLook) private var look

    init(title: String, key: String, fallback: Option, name: KeyPath<Option, String>, id: String, note: String) {
        self.title = title
        self.fallback = fallback
        self.name = name
        self.id = id
        self.note = note
        _stored = AppStorage(key)
    }

    private var chosen: Option { stored.flatMap { Option(rawValue: $0) } ?? fallback }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                VStack(spacing: 0) {
                    ForEach(Array(Option.allCases.enumerated()), id: \.element) { index, option in
                        if index > 0 { SettingsDivider() }
                        row(option)
                    }
                }
                .glassCard()
                FormNote(text: note).padding(.top, 2)
            }
            .padding(.horizontal, 18).padding(.top, 22).padding(.bottom, 34)
        }
        .scrollIndicators(.hidden)
        .background { SettingsWall(accent: Palette.appAccent) }
        .navigationTitle(Text(verbatim: title))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ option: Option) -> some View {
        let selected = chosen == option
        return Button { stored = option.rawValue } label: {
            HStack(spacing: 10) {
                Text(verbatim: option[keyPath: name]).lookFont(15, weight: .medium).foregroundStyle(look.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                // Only the chosen row has the mark (one made invisible stays in the accessibility tree as "Selected").
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(look.accent(Palette.appAccent) ?? look.ink)
                        .accessibilityIdentifier("checkmark")
                }
            }
            .frame(minHeight: 50).padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsRowStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("\(id)-\(option.rawValue)")
    }
}

// MARK: - Names

extension ChromeFinish {
    var name: String {
        switch self {
        case .silver: String(localized: "Silver")
        case .gold: String(localized: "Gold")
        case .roseGold: String(localized: "Rose gold")
        case .blue: String(localized: "Blue")
        case .green: String(localized: "Green")
        case .red: String(localized: "Red")
        }
    }
}

extension ChromeScope {
    var name: String {
        switch self {
        case .everything: String(localized: "Everything")
        case .numberAndName: String(localized: "Number and name")
        }
    }
}

extension ChromeLevel {
    var name: String {
        switch self {
        case .strong: String(localized: "Strong")
        case .subtle: String(localized: "Subtle")
        }
    }
}

extension TabBarStyle {
    var name: String {
        switch self {
        case .system: String(localized: "Apple")
        case .own: String(localized: "Aresium")
        }
    }
}

extension CategoryIconStyle {
    var name: String {
        switch self {
        case .steel: String(localized: "Steel")
        case .colour: String(localized: "Colour")
        }
    }
}
