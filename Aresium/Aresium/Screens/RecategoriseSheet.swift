import SwiftUI
import UIKit

struct RecategoriseSheet<Window: CategoryWindow>: View {
    let window: Window
    let palette: Palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var modeSwitch
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var searching: Bool
    /// The window's visible height: with few tiles found, the field still stays where it is while one types.
    @State private var visibleHeight: CGFloat = 0
    private static var searchPlace: String { "categorySearch" }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    if let heading = window.heading {
                        VStack(alignment: .leading, spacing: 18) {
                            header(heading)
                            if window.offersAdd {
                                // Switch | Add as a month's page switches its sides.
                                SwitchTabs<RecategorisationMode>(
                                    tabs: RecategorisationMode.allCases.map { .init(side: $0, title: $0.title()) },
                                    chosen: window.mode, namespace: modeSwitch, reduceMotion: reduceMotion, identifier: "mode",
                                    label: String(localized: "Mode")) { mode in
                                    withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) { window.mode = mode }
                                }
                                    .disabled(window.newCategory.isMaking)   // the new category is picked in the mode it was asked in
                            }
                            Text(verbatim: CategoryWindowWording.modeLine(window.mode, current: heading.current,
                                                                          selection: heading.selection))
                                .lookFont(13).foregroundStyle(palette.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            tiles
                        }
                        .padding(20)
                        .lookFont(14).foregroundStyle(palette.ink)
                    } else if let error = window.loadError {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(error).lookFont(14).foregroundStyle(FormButtonStyle.dangerInk)
                            Button("Retry") { Task { await window.retryLoad() } }
                                .lookFont(14, weight: .semibold)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(20)
                    } else {
                        // Opened from a payment row: the payment loads (a moment, the page's own load).
                        ProgressView().tint(palette.secondary).frame(maxWidth: .infinity).padding(30)
                    }
                }
                .scrollDismissesKeyboard(.immediately)
                .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { _, height in
                    visibleHeight = height
                }
                // The field goes to the top as it takes the keyboard, so what it finds has the room above it.
                .onChange(of: searching) { _, searching in
                    guard searching else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
                        proxy.scrollTo(Self.searchPlace, anchor: .top)
                    }
                }
            }
            .background { Wall(palette: palette) }
            .navigationTitle("Recategorise").navigationBarTitleDisplayMode(.inline)
            .newCategoryAlert(window.newCategory, tint: palette.ink) { await window.createCategory() }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Recategorise").font(.headline).lineLimit(1)
                        .dynamicTypeSize(typeSize > .xLarge ? .xSmall : typeSize)
                        .accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancel").foregroundStyle(AresiumColor.ink) }
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .confirmationAction) {
                    // Muted while it cannot save (nothing chosen yet, or saving), as the app's own buttons: the bar's
                    // glass button shows no difference by itself.
                    Button { Task { await window.save() } } label: {
                        (window.isSaving ? Text("Saving…") : Text("Save"))
                            .fontWeight(.semibold)
                            .foregroundStyle(window.canSave ? palette.ink : palette.muted)
                    }
                    .disabled(!window.canSave)
                    .accessibilityIdentifier("saveCategory")
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .disabled(window.isSaving)
        }
        // The payment page's font reaches this sheet; the bar keeps the system's, as the app's other sheets (Save then
        // reads as the bold confirming button, greyed while it cannot save). The content above sets the app's font and
        // ink itself.
        .environment(\.font, nil)
        .tourCard()
        .tint(palette.ink)
        .interactiveDismissDisabled(window.isSaving || window.question != nil || window.newCategory.isMaking)
        .alert(Text(verbatim: window.question?.title ?? ""),
               isPresented: Binding(get: { window.question != nil }, set: { _ in }),
               presenting: window.question) { question in
            switch question {
            case let .remove(question):
                Button(question.removeTitle()) { Task { await window.answerRemoveCurrent(remove: true) } }
                Button(question.keepTitle(), role: .cancel) { Task { await window.answerRemoveCurrent(remove: false) } }
            case let .merchant(_, wording):
                if wording.count > 0 {
                    Button(wording.allTitle()) { window.answer(.all) }
                }
                if wording.offersNewPayments {
                    Button(wording.newPaymentsTitle()) { window.answer(.newPayments) }
                }
                Button(wording.onlyTitle(), role: .cancel) { window.answer(.onlySelected) }
            }
        } message: { question in
            if let message = question.message { Text(verbatim: message) }
        }
        .tint(palette.ink)      // the question's buttons in ink, as the sheet's
    }

    /// The grid, under its search field from 12 categories on, then what went wrong. While it searches it is as high as
    /// the window, so the field stays where it is however few tiles are left.
    private var tiles: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 14) {
                if window.offersSearch {
                    SearchField(text: Binding(get: { window.picks.query }, set: { window.picks.search($0) }),
                                prompt: CategorySearch.prompt(), palette: palette, focused: $searching)
                        .disabled(window.newCategory.isMaking)
                }
                if let category = window.picks.switchOnlyCategory {
                    FormNote(text: CategoryWindowWording.switchOnly(category))
                }
                CategoryGrid(window: window, palette: palette)
            }
            if let problem = window.newCategory.problem {
                Text(problem).foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("newCategoryProblem")
            }
            if window.isSample {
                Text("Not available with sample data").foregroundStyle(palette.muted)
            }
            if let error = window.saveError {
                Text(error).foregroundStyle(FormButtonStyle.dangerInk).accessibilityIdentifier("recategorisationError")
                Button("Retry") { Task { await window.retrySave() } }.disabled(!window.canRetrySave)
            }
        }
        .frame(minHeight: searching || !window.searched.isEmpty ? visibleHeight : nil, alignment: .top)
        // Scrolled to the top, the field keeps a little air under the bar.
        .padding(.top, 10)
        .id(Self.searchPlace)
        .padding(.top, -10)
    }

    /// The window's top: the payment's name (or "10 payments" with their total, signed in its side's colour as a
    /// payment's page shows its amount), then "Currently in" with the category's chip and, for one payment, why it is
    /// there in one quiet line.
    private func header(_ heading: CategoryWindowHeading) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                WholeWords(heading.title).lookFont(22, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                if let amount = heading.amount {
                    WholeWords(Money.transaction(amount)).lookNumberFont(20, weight: .bold)
                        .foregroundStyle(window.countsOnNoSide ? palette.ink
                                         : palette.ink)
                        .accessibilityIdentifier("selectionTotal")
                }
            }
            if heading.current != nil || heading.reason != nil {
                VStack(alignment: .leading, spacing: 8) {
                    if let current = heading.current {
                        let chip = CategoryChip(name: current, palette: palette)
                        let words = Text("Currently in").foregroundStyle(palette.muted)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) {
                                words.lineLimit(1)
                                chip
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                words
                                chip
                            }
                        }
                    }
                    if let reason = heading.reason {
                        Text(reason).lookFont(12.5).foregroundStyle(palette.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("categoryReason")
                    }
                }
            }
        }
    }
}

struct CategoryGrid<Window: CategoryWindow>: View {
    let window: Window
    let palette: Palette
    var working = false
    var pick: ((String) -> Void)? = nil
    var pickFromOtherSide: ((String) -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.showsRedesign) private var redesign

    var body: some View {
        TileGrid(minimum: tileMinimum) {
            ForEach(window.shownChoices) { category in choice(category, current: window.currentCategory) }
            if window.offersOtherCategory { otherCategoryTile }
            if window.offersNewCategory { newCategoryTile }
        }
    }

    /// Above the standard text size: the width that keeps every name's words whole, with the icon and, where a tap picks,
    /// the checkmark beside them. Over every choice, not only the ones a search shows, so a search never changes the
    /// columns.
    private var tileMinimum: CGFloat? {
        guard typeSize > .large else { return nil }
        let word = LongestWord.width(in: window.choices.map(\.shownName), face: TileLook.face, size: TileLook.name,
                                   at: min(typeSize, TileLook.largest))
        return word + TileLook.beside(typeSize) + (pick == nil ? TileLook.spacing + TileLook.check(typeSize) : 0)
    }

    /// A category being made, or a tile's tap at work: the other tiles grey and still.
    private var busy: Bool { window.newCategory.isMaking || working }

    private var newCategoryTile: some View {
        let making = window.newCategory.isMaking
        return Button { window.beginNewCategory() } label: {
            ActionTile(symbol: "plus", title: Text("New category"), detail: window.findsNothing ? window.searched : nil,
                       busy: making, palette: palette)
        }
        .buttonStyle(.plain)
        .opacity(working ? 0.4 : 1)
        .whileWorking(busy, tapped: making)
        .accessibilityIdentifier("newCategory")
    }

    private var otherCategoryTile: some View {
        Menu {
            Section {
                ForEach(window.otherSideChoices) { category in
                    Button { (pickFromOtherSide ?? window.pickFromOtherSide)(category.name) } label: {
                        Label { Text(verbatim: category.shownName) } icon: { CategoryMenuIcon(category: category, palette: palette) }
                    }
                }
            } header: {
                if let line = window.otherSideListLine { Text(verbatim: line) }
            }
        } label: {
            ActionTile(symbol: "square.grid.2x2", title: Text(verbatim: CategorySideWording.otherCategory()),
                       palette: palette)
        }
        .menuOrder(.fixed)
        .buttonStyle(.plain)
        .opacity(busy ? 0.4 : 1)
        .disabled(busy)
        .accessibilityIdentifier("otherCategory")
    }

    private func choice(_ category: Category, current: String?) -> some View {
        let selected = window.isPicked(category.name)
        return Button { (pick ?? window.select)(category.name) } label: {
            HStack(spacing: TileLook.spacing) {
                LookSymbol(name: CategorySymbol.name(for: category.icon), color: category.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.shownName).modifier(FaceFont(face: redesign ? .system(tabularDigits: false) : TileLook.face,
                                                               size: TileLook.name, weight: .semibold))
                    if category.name == current { Text("current").lookFont(9, weight: .semibold) }
                    else if category.name == window.suggested { Text("Suggestion").lookFont(9, weight: .semibold) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(redesign ? AnyShapeStyle(AresiumColor.steel) : AnyShapeStyle(palette.accent))
                }
            }
            .dynamicTypeSize(...TileLook.largest)
            // The new look: no box, the chosen one's name and mark in steel; today's: the tile with its edge.
            .foregroundStyle(redesign && selected ? AnyShapeStyle(AresiumColor.steel) : AnyShapeStyle(palette.ink))
            .padding(TileLook.padding).frame(maxWidth: .infinity, minHeight: 48, maxHeight: .infinity)
            .background(selected && !redesign ? palette.pickedTile : .clear, in: RoundedRectangle(cornerRadius: 10))
            .background(redesign ? Color.clear : palette.categoryTile, in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                if !redesign {
                    RoundedRectangle(cornerRadius: 10).stroke(selected ? palette.accent : palette.line, lineWidth: selected ? 2 : 1)
                }
            }
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .disabled(window.mode == .add && category.name == current)
            .opacity(busy && !(working && selected) ? 0.4 : 1)
            .whileWorking(busy, tapped: working && selected)
            .accessibilityLabel(category.name == current ? String(localized: "\(category.shownName), current")
                                : category.name == window.suggested ? String(localized: "\(category.shownName), suggestion")
                                : category.shownName)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .takesBack(window.stopOfferingEntry(for: category.name)) { Task { await window.stopOffering(category.name) } }
    }
}

/// A tile's measures, shared by its look and `CategoryGrid.tileMinimum`.
enum TileLook {
    /// The names' face: drawn and measured (`LongestWord`) in the same one.
    static let face = LookFace.spaceGrotesk
    static let name: CGFloat = 13
    static let padding: CGFloat = 10
    static let spacing: CGFloat = 7
    /// The largest text size a tile follows: beyond it German's longest words would break even on a row of their own.
    static let largest = DynamicTypeSize.accessibility3

    static func scaled(_ value: CGFloat, _ typeSize: DynamicTypeSize) -> CGFloat {
        UIFontMetrics(forTextStyle: .body).scaledValue(for: value, compatibleWith: UITraitCollection(
            preferredContentSizeCategory: UIContentSizeCategory(min(typeSize, largest))))
    }

    /// The symbols' column, as wide for each, so the names start at one line.
    static func symbol(_ typeSize: DynamicTypeSize) -> CGFloat { scaled(22, typeSize).rounded(.up) }
    /// A category tile's well around its symbol (`TileWell`), and the largest symbol drawn in it.
    static func well(_ typeSize: DynamicTypeSize) -> CGFloat { scaled(28, typeSize).rounded(.up) }
    static let wellSymbol: CGFloat = 15
    static func check(_ typeSize: DynamicTypeSize) -> CGFloat { scaled(13, typeSize).rounded(.up) }
    /// All of a category tile's width that isn't its name's.
    static func beside(_ typeSize: DynamicTypeSize) -> CGFloat { 2 * padding + well(typeSize) + spacing }
}

/// A tile's symbol in its column: the few that are wider (a family, mountains) are drawn smaller instead of reaching into
/// the name.
private struct TileSymbol: View {
    let name: String
    /// The size it is drawn at where it fits (a category's, in its well, a little smaller).
    var largest: CGFloat = 17
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Array(stride(from: largest, through: 12, by: -1)), id: \.self) { size in
                Image(systemName: name).font(.system(size: TileLook.scaled(size, typeSize)))
            }
        }
        // As high for each too, so the tiles are.
        .frame(width: TileLook.symbol(typeSize), height: TileLook.scaled(20, typeSize)).accessibilityHidden(true)
    }
}

/// A category tile's symbol in its square, tinted faintly with the category's colour, as the lists' rows draw it
/// (`CategoryTile`); in red mode a quiet well.
private struct TileWell: ViewModifier {
    let fill: Color
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        let side = TileLook.well(typeSize)
        content.frame(width: side, height: side)
            .background(fill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

/// The grid's quiet action tile (New category, Other category…): the category tiles' size, the second ink and a dashed
/// edge, without the tiles' fill and well, so it reads as an action and never as a category. While it works it shows the
/// busy sign in its symbol's place.
private struct ActionTile: View {
    let symbol: String
    let title: Text
    var detail: String? = nil
    var busy = false
    let palette: Palette
    @Environment(\.showsRedesign) private var redesign

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        HStack(spacing: TileLook.spacing) {
            if !busy { TileSymbol(name: symbol) }
            VStack(alignment: .leading, spacing: 2) {
                BusyLabel(text: title, busy: busy, tint: palette.secondary).lookFont(TileLook.name, weight: .semibold)
                if let detail, !busy {
                    Text(verbatim: CategorySearch.quoted(detail)).lookFont(11, weight: .medium).lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .dynamicTypeSize(...TileLook.largest)
        .foregroundStyle(palette.secondary).padding(TileLook.padding).frame(maxWidth: .infinity, minHeight: 48, maxHeight: .infinity)
        .overlay {      // the new look: no edge, the second ink says it is an action
            if !redesign { shape.strokeBorder(palette.actionTileEdge, style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
        }
        .contentShape(shape)
    }
}

/// A category's symbol inside Apple's menu in its colour (v3), as on the tiles: Apple's menu draws plain symbols in its
/// own ink, so the symbol is an image drawn as it is, in the tone of the look the menu opens in.
struct CategoryMenuIcon: View {
    let category: Category
    let palette: Palette

    var body: some View {
        let symbol = CategorySymbol.name(for: category.icon)
        if let image = UIImage(systemName: symbol)?
            .withTintColor(UIColor(palette.categoryMark(category.color)), renderingMode: .alwaysOriginal) {
            Image(uiImage: image)
        } else {
            Image(systemName: symbol)
        }
    }
}

private extension View {
    @ViewBuilder func takesBack(_ entry: String?, action: @escaping () -> Void) -> some View {
        if let entry {
            contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 10))
                .contextMenu {
                    Button(action: action) { Label { Text(verbatim: entry) } icon: { Image(systemName: "minus.circle") } }
                }
        } else {
            self
        }
    }
}
