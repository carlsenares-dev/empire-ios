import SwiftUI

/// The currencies to choose from, as the list shows them: a few suggested ones first, then all from A to Z by name.
nonisolated struct CurrencyChoices: Sendable {
    struct Row: Identifiable, Equatable, Sendable {
        let code: String
        /// With its code: "British Pound (GBP)".
        let name: String
        var id: String { code }
    }

    /// Empty where they would only repeat a short list.
    let suggested: [Row]
    let all: [Row]
    private let language: AppLanguage

    /// `suggested`: in their order, the current choice first; one that isn't among `currencies` can't be chosen here.
    init(_ currencies: [String], suggested: [String], language: AppLanguage = .current) {
        self.language = language
        let rows = Set(currencies).map { Row(code: $0, name: ReadableCurrency.name(of: $0, language: language)) }
            .sorted { one, other in
                let order = one.name.compare(other.name, options: [.caseInsensitive, .diacriticInsensitive], locale: language.locale)
                return order == .orderedSame ? one.code < other.code : order == .orderedAscending
            }
        all = rows
        var seen: Set<String> = []
        let first = suggested.compactMap { code in seen.insert(code).inserted ? rows.first { $0.code == code } : nil }
        self.suggested = Self.isLong(rows.count) ? first : []
    }

    /// A long list has a search field and suggestions; a short one shows everything at once.
    var isSearched: Bool { Self.isLong(all.count) }
    private static func isLong(_ count: Int) -> Bool { count > 12 }

    /// The rows whose name or code holds every word of the text.
    func found(_ text: String) -> [Row] {
        let codes = Set(ReadableCurrency.search(text, language: language))
        return all.filter { codes.contains($0.code) }
    }
}

/// A list of currencies with a search field, the chosen one ticked. It takes everything from outside and says what was
/// tapped, so it serves as a page and, in `CurrencyListSheet`, as a window.
struct CurrencyList: View {
    let suggested: [String]
    let selected: String
    /// The one being taken: no row can be tapped meanwhile.
    let working: String?
    /// Stays in view above the rows.
    let problem: String?
    /// At the end of the whole list.
    let note: String?
    let pick: (String) -> Void
    private let currencies: [String]
    @State private var choices: CurrencyChoices
    @State private var query = ""
    @FocusState private var searching: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.drawnLook) private var look

    init(currencies: [String], suggested: [String], selected: String, working: String? = nil, problem: String? = nil,
         note: String? = nil, pick: @escaping (String) -> Void) {
        self.currencies = currencies
        self.suggested = suggested
        self.selected = selected
        self.working = working
        self.problem = problem
        self.note = note
        self.pick = pick
        _choices = State(initialValue: CurrencyChoices(currencies, suggested: suggested))
    }

    private var typed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if typed.isEmpty {
                    if !choices.suggested.isEmpty {
                        SettingsSection(String(localized: "Suggested")) { rows(choices.suggested) }
                    }
                    SettingsSection(String(localized: "All currencies")) { rows(choices.all) }
                    if let note { SettingsNote(text: note).padding(.top, 14) }
                } else {
                    let found = choices.found(typed)
                    if found.isEmpty {
                        SettingsNote(text: String(localized: "No currency found.")).padding(.top, 14)
                            .accessibilityIdentifier("noCurrencyFound")
                    } else {
                        VStack(alignment: .leading, spacing: 0) { rows(found) }.padding(.top, 8)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 34)
        }
        .settingsRowsOnWall()
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .top, spacing: 0) {
            if choices.isSearched || problem != nil {
                VStack(alignment: .leading, spacing: 8) {
                    if choices.isSearched {
                        SearchField(text: $query, prompt: String(localized: "Name or code"),
                                    palette: Palette(theme: colorScheme == .dark ? .dark : .light), focused: $searching)
                    }
                    if let problem { FormProblem(text: problem).accessibilityIdentifier("currencyProblem") }
                }
                .padding(.horizontal, 18).padding(.vertical, 8)
            }
        }
        .onChange(of: suggested) { choices = CurrencyChoices(currencies, suggested: suggested) }
        .background { Rectangle().fill(AresiumColor.ground).ignoresSafeArea() }
        .navigationTitle(Text("Currency"))
        .navigationBarTitleDisplayMode(.inline)
        .tint(AresiumColor.ink)
        #if DEBUG
        .task { if let text = LaunchArguments.value("-currencySearch") { query = text } }
        #endif
    }

    private func rows(_ rows: [CurrencyChoices.Row]) -> some View {
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
            if index > 0 { SettingsDivider(symbols: false) }
            Button { pick(row.code) } label: {
                HStack(spacing: 12) {
                    Text(verbatim: row.name).font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if row.code == working { ProgressView().tint(AresiumColor.ink2) }
                    else if row.code == selected { SettingsCheckmark(tint: look.ink).accessibilityHidden(true) }
                }
                .padding(.horizontal, 16).padding(.vertical, 11).frame(minHeight: 50)
                .contentShape(Rectangle())
            }
            .buttonStyle(SettingsRowStyle())
            .disabled(working != nil)
            .accessibilityAddTraits(row.code == selected ? .isSelected : [])
            .accessibilityIdentifier("currency-\(row.code)")
        }
    }
}

/// The list as a window of its own: a tap chooses and closes it, Cancel leaves everything as it was.
struct CurrencyListSheet: View {
    let currencies: [String]
    let suggested: [String]
    let selected: String
    let pick: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CurrencyList(currencies: currencies, suggested: suggested, selected: selected) { code in
                pick(code)
                dismiss()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }.sharedBackgroundVisibility(.hidden)
            }
        }
        .tint(AresiumColor.ink)
        .presentationBackground(AresiumColor.ground)
    }
}
