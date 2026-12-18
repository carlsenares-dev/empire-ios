import SwiftUI

/// The symbols of adding up: the category's icon is a stack of tiles, as the summed row's mark (on: its front tile lit
/// under the outline, `SumCategoryButton`; the filled symbol alone reads as a jar); the swipe's and the long press's
/// actions show what they do to the rows (fold them into one, unfold them), so they never look like "All"'s stack beside
/// them.
enum SumSymbol {
    static let category = "square.stack"
    static let categoryOn = "square.stack.fill"
    static let addUp = "rectangle.compress.vertical"
    static let separate = "rectangle.expand.vertical"
}

/// How a summed row opens and closes, and how rows fold into one or come apart: the system's spring, without bounce, so
/// the rows around it glide to their places. Reduce Motion: no movement (the change shows at once).
enum SumMotion {
    static func animation(reduceMotion: Bool) -> Animation? {
        guard !reduceMotion else { return nil }
        #if DEBUG
        // Screenshots of the motion itself: `-sumsSlow <seconds>` stretches it.
        if let seconds = LaunchArguments.value("-sumsSlow").flatMap(Double.init) {
            return .spring(duration: seconds, bounce: 0)
        }
        #endif
        return .spring(duration: 0.38, bounce: 0)
    }
}

/// A summed row in a category's list and, while it is open, its payments below it, each the usual row (tap, long press,
/// swipe "All"), on a card that holds them together. Opening and closing let the card grow and shrink while the rows
/// below glide (the card clips its payments to its height as it grows, so nothing lies over the rows below meanwhile).
struct SummedPaymentGroup: View {
    let sum: SummedPayments
    let store: DashboardStore
    let palette: Palette
    @Bindable var menu: PaymentRowMenu
    var shortcuts = true
    /// Separate: the name's payments single again in this category (`PaymentSums`).
    let separate: () -> Void
    let allFrom: (DashboardRoute) -> Void
    /// Screenshots only: the summed row shown so far left, as halfway through a swipe.
    var shownAt: CGFloat? = nil
    var selection: SelectionMark? = nil
    var select: () -> Void = {}
    let open: (Transaction) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isOpen: Bool { selection == nil && menu.openSums.contains(sum.key) }

    var body: some View {
        VStack(spacing: 0) {
            SummedPaymentRow(sum: sum, store: store, palette: palette, menu: menu, shortcuts: shortcuts, isOpen: isOpen,
                             toggle: selection == nil ? toggle : select, separate: separate, allFrom: allFrom,
                             shownAt: shownAt, selection: selection)
            if isOpen {
                // A hairline between the sum and its payments, as the start screen sets the Cash row apart.
                Rectangle().fill(AresiumColor.rowLine).frame(height: 1).padding(.horizontal, 12)
                    .transition(.opacity).accessibilityHidden(true)
                ForEach(sum.rows) { row in
                    // No day headings inside the card: each payment's line starts with its day.
                    PaymentRow(row: row, store: store, palette: palette, menu: menu, shortcuts: shortcuts,
                               allFrom: allFrom, dated: true, open: open)
                }
                .transition(.opacity)
            }
        }
        // Clips the payments to the card's height while it opens or closes; sideways the rows still slide off freely.
        .mask { Rectangle().padding(.horizontal, -1000) }
    }

    private func toggle() {
        withAnimation(SumMotion.animation(reduceMotion: reduceMotion)) {
            if isOpen { menu.openSums.remove(sum.key) } else { menu.openSums.insert(sum.key) }
        }
    }
}

/// The summed row: a stack of tiles with the count where a payment shows its day, the name as its newest payment shows
/// it, the days, and the net sum in the list's colours. A tap opens or closes its payments below it; the swipe offers
/// Separate and All, the long press the same.
struct SummedPaymentRow: View {
    let sum: SummedPayments
    let store: DashboardStore
    let palette: Palette
    @Bindable var menu: PaymentRowMenu
    var shortcuts = true
    let isOpen: Bool
    let toggle: () -> Void
    let separate: () -> Void
    let allFrom: (DashboardRoute) -> Void
    var shownAt: CGFloat? = nil
    var selection: SelectionMark? = nil

    var body: some View {
        Button(action: toggle) {
            SummedRowLabel(sum: sum, palette: palette)
                .selectionMark(selection)
                .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: SumWording.spoken(sum)))
        .accessibilityHint(selection != nil ? Text(verbatim: "")
                           : isOpen ? Text("Hides its payments") : Text("Shows its payments"))
        .accessibilityAddTraits(.isButton)
        .selectionTraits(selection)
        .contextMenu { if shortcuts { items } }
        .rowSwipe(swipes, id: sum.id, open: $menu.openRow, shownAt: shownAt)
        .tourAnchor(.summed(sum.key))
    }

    private var route: DashboardRoute? { store.nameRoute(for: sum.newest) }

    private var swipes: [RowSwipeAction] {
        guard shortcuts else { return [] }
        var actions = [RowSwipeAction.separate(separate)]
        if let route { actions.append(.all(route, name: sum.title, open: allFrom)) }
        return actions
    }

    /// Separate and "All with this name": what the swipe offers (`DashboardStore.rowActions(for:)`).
    @ViewBuilder private var items: some View {
        ForEach(store.rowActions(for: .summed(sum)), id: \.self) { action in
            switch action {
            case .separate:
                Button(SumWording.separate(), systemImage: SumSymbol.separate, action: separate)
            case .allFromName:
                Button("All with this name", systemImage: "rectangle.stack") { if let route { allFrom(route) } }
            default:
                EmptyView()
            }
        }
    }
}

struct SummedRowLabel: View {
    let sum: SummedPayments
    let palette: Palette
    @Environment(\.dynamicTypeSize) private var typeSize

    private var line: String {
        let days = SumWording.days(from: sum.firstDay, to: sum.lastDay)
        let original = sum.rows.reduce(0) { $0 + $1.transaction.amount }
        guard let back = PaybackWording.summedLine(original: original, counted: sum.total) else { return days }
        return days.isEmpty ? back : days + " · " + back
    }

    @ScaledMetric(relativeTo: .body) private var symbolDrop: CGFloat = 6

    /// As a payment's row (`LookPaymentLabel`): the stack's symbol, the name with its count, the days, the total.
    var body: some View {
        let drop = symbolDrop
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            LookSymbol(name: "square.stack").alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + drop }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Text(verbatim: MerchantNameRule.shown(sum.title, of: sum.newest)).foregroundStyle(AresiumColor.ink)) \(Text(verbatim: SumWording.count(sum.count)).foregroundStyle(AresiumColor.ink2))")
                    .aresiumType(.body).fixedSize(horizontal: false, vertical: true)
                if !line.isEmpty { LookText(line, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LookText(Money.transaction(sum.total), .bodyStrong).fixedSize()
        }
        .padding(.vertical, typeSize.isAccessibilitySize ? 12 : 8)
        .frame(minHeight: LookSpace.row)
        .background(AresiumColor.ground)
        .contentShape(Rectangle())
    }
}

struct SumCategoryButton: View {
    let on: Bool
    let palette: Palette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // A plain symbol as the header's others, no glass: steel while on, grey while off.
            ZStack {
                if on { Image(systemName: SumSymbol.categoryOn).foregroundStyle(AresiumColor.steel).opacity(0.3) }
                Image(systemName: SumSymbol.category).foregroundStyle(on ? AresiumColor.steel : AresiumColor.muted)
            }
            .font(.system(size: 18, weight: .medium))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Add up same names"))
        .accessibilityValue(on ? Text("On") : Text("Off"))
        .accessibilityAddTraits(.isToggle)
        .accessibilityIdentifier("sumCategory")
    }
}

struct NameSumSwitch: View {
    let key: String
    let sums: PaymentSums
    let palette: Palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous)
        Toggle(isOn: Binding(get: { sums.choices.sumsName(key) }, set: { on in
            withAnimation(SumMotion.animation(reduceMotion: reduceMotion)) { sums.setName(key, sums: on) }
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Add up in every category").font(Font.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink)
                Text("One row with the sum per month").font(Font.system(.footnote))
                    .foregroundStyle(AresiumColor.ink2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(EmpireSwitchStyle(accent: Palette.appAccent))
        .padding(.horizontal, Spacing.inner).padding(.vertical, 11)
        .background(AresiumColor.fill, in: shape)
        .overlay(shape.strokeBorder(AresiumColor.rowLine))
    }
}
