import SwiftUI

/// How a row shows while its list selects: its circle ticked or not; `ticked` nil for a row that cannot be selected (a
/// withdrawal's covered row: no circle, faded).
struct SelectionMark {
    let ticked: Bool?
    let palette: Palette
}

enum SelectionMotion {
    static let duration = 0.25

    static func animation(reduceMotion: Bool) -> Animation? {
        guard !reduceMotion else { return nil }
        #if DEBUG
        // Frame strips of the motion itself: `-selectSlow <seconds>` stretches it.
        if let seconds = LaunchArguments.value("-selectSlow").flatMap(Double.init) {
            return .easeOut(duration: seconds)
        }
        #endif
        return .easeOut(duration: duration)
    }

    /// A tick (a tap, All, None, a slide): the circle and the row's background change with a very short fade, in place.
    static let tick = Animation.easeOut(duration: 0.1)
}

extension View {
    func fadesIn(_ animation: Animation?) -> some View { modifier(FadeIn(animation: animation)) }
}

private struct FadeIn: ViewModifier {
    let animation: Animation?
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || animation == nil ? 1 : 0)
            .onAppear { withAnimation(animation) { shown = true } }
    }
}

/// The measures of selecting.
enum SelectionLook {
    /// The circle's size: a little smaller than the day's tile beside it.
    static let circle: CGFloat = 22
    /// The circle's place from the row's leading edge.
    static let edge: CGFloat = 12
    /// The leading space reserved for the circle, with a gap before the row's content.
    static let column = edge + circle + 12
    /// The fade of a row that cannot be selected.
    static let unavailable: Double = 0.45
}

extension View {
    /// A row's look while its list selects (nil: as always). Inside the row's button, so a tap on the circle ticks too.
    func selectionMark(_ mark: SelectionMark?) -> some View { modifier(SelectionMarkLook(mark: mark)) }

    /// VoiceOver: a ticked row reads as selected.
    func selectionTraits(_ mark: SelectionMark?) -> some View {
        accessibilityAddTraits(mark?.ticked == true ? .isSelected : [])
    }
}

private struct SelectionMarkLook: ViewModifier {
    let mark: SelectionMark?

    func body(content: Content) -> some View {
        let ticked = mark?.ticked == true
        content
            .environment(\.rowSelects, mark != nil)
            // Slid right by the circle and its gap (in `SelectionMotion`, set by whoever starts or ends selecting), and
            // kept off the highlight's right edge by as much room as the circle has on its left.
            .padding(.leading, mark == nil ? 0 : SelectionLook.column)
            .padding(.trailing, mark == nil ? 0 : SelectionLook.edge)
            .contentShape(Rectangle())
            .background {
                // Lightly highlighted while ticked: the raised card colour, a little inside the row's height so two
                // ticked rows read as two.
                RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous)
                    .fill(AresiumColor.fill)
                    .padding(.vertical, 1)
                    .opacity(ticked && mark != nil ? 1 : 0)
            }
            .overlay(alignment: .leading) {
                if let mark, let ticked = mark.ticked {
                    SelectionCircle(ticked: ticked, palette: mark.palette)
                        .padding(.leading, SelectionLook.edge)
                        // It comes in with the row from the left, as Mail's (in the motion of whoever starts selecting).
                        .transition(.offset(x: -SelectionLook.column).combined(with: .opacity))
                }
            }
            .opacity(mark != nil && mark?.ticked == nil ? SelectionLook.unavailable : 1)
            .animation(SelectionMotion.tick, value: ticked)
    }
}

extension EnvironmentValues {
    /// True inside a row while its list selects (`selectionMark`).
    @Entry var rowSelects = false
}

extension View {
    /// A swipeable row's own ground, which the swipe slides over the row's actions. While the row's list selects it
    /// steps back, so the ticked highlight behind the row shows across the whole row, not only beside its circle.
    func rowGround() -> some View { modifier(RowGround()) }
}

private struct RowGround: ViewModifier {
    @Environment(\.rowSelects) private var selects

    func body(content: Content) -> some View {
        content.background { if !selects { Rectangle().fill(AresiumColor.ground) } }
    }
}

struct SelectionCircle: View {
    let ticked: Bool
    let palette: Palette

    var body: some View {
        ZStack {
            Image(systemName: "circle").foregroundStyle(AresiumColor.muted)
                .opacity(ticked ? 0 : 1)
            Image(systemName: "checkmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(AresiumColor.ground, AresiumColor.steel)
                .opacity(ticked ? 1 : 0)
        }
        .font(.system(size: SelectionLook.circle, weight: .regular))
        .frame(width: SelectionLook.circle, height: SelectionLook.circle)
        .accessibilityHidden(true)
    }
}

struct SelectionHeader: View {
    @Binding var selection: PaymentSelection?
    let store: DashboardStore
    let palette: Palette
    @State private var lastShown: PaymentSelection?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let ticking = selection ?? lastShown ?? PaymentSelection(route: DashboardRoute(category: "", side: .expenses))
        let count = ticking.live(in: store).count
        Group {
            if typeSize.isAccessibilitySize {
                // The count on a line of its own under All and Done: between them it kept room for a letter or two.
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 10) {
                        allButton(ticking)
                        Spacer(minLength: 0)
                        doneButton
                    }
                    WholeWords(SelectionWording.title(count)).font(.system(.headline))
                        .padding(.horizontal, 6)
                        .accessibilityAddTraits(.isHeader)
                }
            } else {
                HeaderLayout(spacing: 10) {
                    allButton(ticking)
                    Text(verbatim: SelectionWording.title(count)).font(.system(.headline)).lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                    doneButton
                }
            }
        }
        .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 10)
        // The words and the count's place follow the ticks at once, whatever transaction they come in.
        .transaction(value: count) { $0.animation = nil }
        .onChange(of: selection, initial: true) { _, now in if let now { lastShown = now } }
    }

    private func allButton(_ ticking: PaymentSelection) -> some View {
        HeaderWordButton(title: SelectionWording.allButton(allTicked: ticking.allTicked(in: store)),
                         bold: false, palette: palette) {
            selection?.toggleAll(in: store)
        }
        .accessibilityIdentifier("selectAll")
    }

    private var doneButton: some View {
        HeaderWordButton(title: String(localized: "Done"), bold: true, palette: palette) {
            withAnimation(SelectionMotion.animation(reduceMotion: reduceMotion)) { selection = nil }
        }
        .accessibilityIdentifier("selectDone")
    }
}

/// A word in the header's row (All, Done): as tall as the header's buttons, tappable over 44 pt.
private struct HeaderWordButton: View {
    let title: String
    let bold: Bool
    let palette: Palette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: title).font(.system(.body, weight: bold ? .semibold : .regular))
                .foregroundStyle(AresiumColor.ink).lineLimit(1)
                .padding(.horizontal, 6)
                .frame(minWidth: HeaderButtonLook.side, minHeight: HeaderButtonLook.side)
                .contentShape(Rectangle())
                .minimumTapArea()
        }
        .buttonStyle(.plain)
    }
}

struct SelectionBar: View {
    let state: SelectionBarState
    /// Name is at work (it reads the shops' other payments, or saves).
    var naming = false
    /// Paid back is at work (it reads the ticked payments' group before the window opens).
    var linking = false
    let palette: Palette
    let category: () -> Void
    let name: () -> Void
    let payback: () -> Void

    var body: some View {
        BottomBar(palette: palette, note: state.note) {
            BarItem(symbol: "square.grid.2x2", title: Text("Category"), enabled: state.category, palette: palette,
                    action: category)
                .accessibilityIdentifier("selectionCategory")
            if state.offersName {
                BarItem(symbol: "pencil", title: Text("Name"), enabled: state.name && !naming, busy: naming,
                        palette: palette, action: name)
                    .accessibilityIdentifier("selectionName")
            }
            if state.offersPayback {
                BarItem(symbol: "link", title: Text(verbatim: state.paybackTitle), enabled: state.payback && !linking,
                        busy: linking, palette: palette, action: payback)
                    .accessibilityIdentifier("selectionPayback")
            }
        }
    }
}

struct BottomBar<Content: View>: View {
    let palette: Palette
    /// One quiet line over the items (why some are off).
    var note: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 2) {
            if let note {
                Text(verbatim: note).font(.system(.footnote)).foregroundStyle(AresiumColor.ink2)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                    .accessibilityIdentifier("barNote")
            }
            HStack(spacing: 0) { content }.dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
            .padding(.horizontal, 28).padding(.top, 7).padding(.bottom, 3)
            .frame(maxWidth: .infinity)
            .background {
                // The top's colour with a hairline over it, as the headers stand on theirs.
                Rectangle().fill(AresiumColor.top)
                    .overlay(alignment: .top) { Rectangle().fill(AresiumColor.line).frame(height: 0.5) }
                    .ignoresSafeArea(edges: .bottom)
            }
    }
}

/// One item of the bottom bar: its symbol with its word under it, in ink, muted while off; the busy sign in the symbol's
/// place while it works.
struct BarItem: View {
    let symbol: String
    let title: Text
    var enabled = true
    var busy = false
    let palette: Palette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                ZStack {
                    if busy { ProgressView().controlSize(.small).tint(AresiumColor.ink2) }
                    else { Image(systemName: symbol).scaledFont(20) }
                }
                .frame(height: 24)
                // Stops growing at the first accessibility size and gets smaller to fit its third, never cut; a gap to
                // the next item's word stays.
                title.font(.system(.caption2, weight: .semibold)).lineLimit(1)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1).minimumScaleFactor(0.5).allowsTightening(true)
                    .padding(.horizontal, 4)
            }
            .foregroundStyle(enabled ? AresiumColor.ink : AresiumColor.dim)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

extension View {
    func selectionRenameAlerts(_ renaming: Binding<SelectionRename?>, palette: Palette) -> some View {
        modifier(SelectionRenameAlerts(renaming: renaming, palette: palette))
    }
}

extension Binding<SelectionRename?> {
    /// The question of `asked` closed, unanswered if it still has it: that rename ends. Another one begun since stays.
    @MainActor func leaveQuestion(of asked: SelectionRename?) {
        if wrappedValue === asked, asked?.question != nil { wrappedValue = nil }
    }
}

private struct SelectionRenameAlerts: ViewModifier {
    @Binding var renaming: SelectionRename?
    let palette: Palette

    func body(content: Content) -> some View {
        // Read in the body, so the alert's buttons are built again as the name is typed: Rename follows the field.
        let canRename = renaming?.canRename == true
        content
            .alert(Text(verbatim: SelectionWording.nameTitle(renaming?.count ?? 0)),
                   isPresented: Binding(get: { renaming?.isAsking == true },
                                        set: { if !$0 { renaming?.isAsking = false } })) {
                TextField("Name", text: Binding(get: { renaming?.text ?? "" }, set: { renaming?.text = $0 }))
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
                    .onSubmit { rename() }
                Button("Cancel", role: .cancel) { renaming = nil }
                Button("Rename") { rename() }
                    .disabled(!canRename)
            } message: {
                if let line = SelectionWording.keepShop(renaming?.skipped ?? 0) { Text(verbatim: line) }
            }
            .alert(Text(verbatim: renaming?.question?.title() ?? ""),
                   isPresented: Binding(get: { renaming?.question != nil }, set: { [asked = renaming] shown in
                       // A button's action takes its question at once; one closed without an answer ends as Cancel does.
                       if !shown { Task { $renaming.leaveQuestion(of: asked) } }
                   }),
                   presenting: renaming?.question) { question in
                Button(question.allTitle()) { Task.immediate { await renaming?.answer(all: true) } }
                Button(question.onlyTitle(), role: .cancel) { Task.immediate { await renaming?.answer(all: false) } }
            } message: { question in
                Text(verbatim: question.message())
            }
            .tint(palette.ink)
    }

    /// Rename, or Return: the alert closes; a name that changes nothing closes it like Cancel.
    private func rename() {
        guard let model = renaming else { return }
        guard model.canRename else {
            renaming = nil
            return
        }
        Task { await model.rename() }
    }
}
