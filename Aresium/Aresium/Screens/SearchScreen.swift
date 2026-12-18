import SwiftUI

struct SearchScreen: View {
    let store: DashboardStore
    let palette: Palette
    let band: AresiumBand
    /// The dashboard's loading line and its error with Retry, where no page around shows them (the Search tab's root).
    var status = false
    /// A name's page, pushed on the dashboard's stack.
    let pick: (DashboardRoute) -> Void
    #if DEBUG
    /// Screenshots: `-searchText <text>` types it.
    @State private var query = LaunchArguments.value("-searchText") ?? ""
    #else
    @State private var query = ""
    #endif
    @FocusState private var focused: Bool
    /// The keyboard comes up once, as the page opens; back from a name's page it stays down, the results in view.
    @State private var focusedOnce = false

    var body: some View {
        VStack(spacing: 0) {
            SearchField(text: $query, prompt: SearchPage.prompt(), palette: palette, focused: $focused)
                .padding(.horizontal, LookSpace.margin - 8).padding(.top, 2).padding(.bottom, 8)
            if status { LookStatus(store: store).padding(.horizontal, LookSpace.margin) }
            ScrollView {
                content.padding(.top, 4)
            }
            .scrollBounceBehavior(.always)
            .scrollDismissesKeyboard(.immediately)
        }
        .task {
            guard !focusedOnce else { return }
            focusedOnce = true
            #if DEBUG
            if LaunchArguments.current.contains("-searchKeyboardDown") { return }
            #endif
            focused = true
        }
    }

    @ViewBuilder private var content: some View {
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if typed.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: SearchPage.hint()).aresiumType(.note).foregroundStyle(AresiumColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, LookSpace.margin)
                let latest = store.latestNames()
                if !latest.isEmpty {
                    Text(verbatim: SearchPage.latestHeading()).aresiumType(.bodyStrong)
                        .foregroundStyle(AresiumColor.ink)
                        .padding(.horizontal, LookSpace.margin).padding(.top, 22).padding(.bottom, 2)
                        .accessibilityAddTraits(.isHeader)
                    rows(latest)
                }
            }
        } else {
            let results = store.searchNames(typed)
            if results.isEmpty {
                EmptyMessage(text: SearchPage.noMatch(typed), palette: palette)
            } else {
                rows(results)
            }
        }
    }

    private func rows(_ results: [NameSearchResult]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(results) { result in
                Button { open(result) } label: {
                    NameResultRow(result: result, store: store, palette: palette)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, LookSpace.margin)
    }

    /// A result: its name's page (the keyboard goes first, so it is down when the page comes back).
    private func open(_ result: NameSearchResult) {
        focused = false
        pick(DashboardRoute(name: PaymentNameRoute(key: result.key, title: result.shownName)))
    }
}

/// A search field as Apple draws one (a capsule with the magnifying glass, the prompt and, once something is typed,
/// the clear button), in the app's inks: the second card's fill and the line, the cursor in ink, never the system blue.
struct SearchField: View {
    @Binding var text: String
    let prompt: String
    let palette: Palette
    var focused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium))
                .foregroundStyle(AresiumColor.ink2).accessibilityHidden(true)
            TextField(text: $text, prompt: Text(verbatim: prompt).foregroundStyle(AresiumColor.ink2)) {
                Text(verbatim: prompt)
            }
            .lookFont(16).foregroundStyle(palette.ink)
            .focused(focused)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .submitLabel(.search)
            .onSubmit { focused.wrappedValue = false }
            .accessibilityIdentifier("searchField")
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 16)).foregroundStyle(AresiumColor.ink2)
                        .minimumTapArea()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear"))
            }
        }
        .padding(.horizontal, 14).frame(minHeight: 44)
        .background(Color(uiColor: .tertiarySystemFill), in: Capsule())     // Apple's cool grey, no warm card
        .contentShape(Capsule())
        .onTapGesture { focused.wrappedValue = true }
        .tint(palette.ink)
    }
}

/// A result of the search, as every payment row (a long name on two lines): the newest payment's category's symbol, the shop's name
/// (`MerchantNameRule`; a name of one's own as it is), how many payments ("12×") and one figure, money in less money out
/// over them all, signed (in the second ink where none of them counts). Where it was found by another of its names, that
/// name stands under it ("Bank's name: …"), so the match is seen. A chevron, as every row that opens a page. VoiceOver
/// also reads the newest day and the category.
private struct NameResultRow: View {
    let result: NameSearchResult
    let store: DashboardStore
    let palette: Palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let group = store.dashboard?.nameGroups?[result.key]
        let match = SearchPage.Row(result, group: group).match
        let category = store.categoryLook(named: result.categoryName)
        // Named as the payment rows name it, by its newest payment (a transfer's, a receipt's or one's own name stays).
        let newest = group?.newestPayment
        let name = newest.map { MerchantNameRule.shown(result.shownName, of: $0) }
            ?? MerchantNameRule.shown(result.shownName, ownName: result.key.hasPrefix("own:"))
        let figure = SearchPage.figure(result)
        let count = "\(result.count)×"
        let large = typeSize.isAccessibilitySize
        HStack(alignment: .center, spacing: 12) {
            LookSymbol(name: CategorySymbol.name(for: category?.icon ?? "Tag"), color: category?.color)
            VStack(alignment: .leading, spacing: 1) {
                LookText(name).lineLimit(large ? nil : 2)
                // The name it was found by, whole: two lines rather than cut off where the match may be.
                if let match { LookText(match, .note, ink: AresiumColor.ink2).lineLimit(2) }
                if large {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        LookText(count, .note, ink: AresiumColor.ink2)
                        LookText(figure, .bodyStrong, ink: figureInk)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !large {
                LookText(count, .note, ink: AresiumColor.ink2).fixedSize()
                LookText(figure, .bodyStrong, ink: figureInk).fixedSize()
            }
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(AresiumColor.ink2)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 6)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken(name: name, match: match, figure: figure)))
    }

    private var figureInk: LookColor { result.notCounted ? AresiumColor.ink2 : AresiumColor.ink }

    /// VoiceOver: the name, how many payments with the newest day and the category, the name it was found by, the figure.
    private func spoken(name: String, match: String?, figure: String) -> String {
        let line = SearchPage.line(count: result.count, newestDate: result.newestDate, category: result.categoryName)
        return [name, line, match ?? "", figure].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
