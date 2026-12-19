import SwiftUI

/// The symbols of adding up: the category's switch is the sum sign (on: on a steel disc, `SumCategoryButton`); a summed
/// row keeps its category's symbol, its count says it adds up; the swipe's and the long press's actions show what they
/// do to the rows (fold them into one, unfold them).
enum SumSymbol {
    static let category = "sum"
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
    /// The list's month, which "All" keeps (`DashboardRoute.paymentsMonth`).
    @Environment(\.paymentsMonth) private var listMonth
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
            let category = store.categoryLook(named: sum.newest.categoryName)
            SummedRowLabel(sum: sum, icon: category?.icon ?? "Tag", color: category?.color, palette: palette)
                .selectionMark(selection)
                .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous))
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

    private var route: DashboardRoute? { store.nameRoute(for: sum.newest, month: listMonth) }

    private var swipes: [RowSwipeAction] {
        guard shortcuts else { return [] }
        var actions = [RowSwipeAction.separate(separate)]
        if let route { actions.append(.all(route, open: allFrom)) }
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
    /// The symbol and stored colour of the category its newest payment is filed under, as that payment's row shows them.
    let icon: String
    let color: String?
    let palette: Palette
    @Environment(\.dynamicTypeSize) private var typeSize

    private var line: String {
        let days = SumWording.days(from: sum.firstDay, to: sum.lastDay)
        let original = sum.rows.reduce(0) { $0 + $1.transaction.amount }
        guard let back = PaybackWording.summedLine(original: original, counted: sum.total) else { return days }
        return days.isEmpty ? back : days + ", " + back
    }

    @ScaledMetric(relativeTo: .body) private var symbolDrop: CGFloat = 6

    /// As a payment's row (`LookPaymentLabel`): the category's symbol, the name with its count, the days, the total.
    private var large: Bool { typeSize.isAccessibilitySize }
    private var total: LookText { LookText(Money.transaction(sum.total), .bodyStrong) }

    var body: some View {
        let drop = symbolDrop
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            LookSymbol(name: CategorySymbol.name(for: icon), color: color).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + drop }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Text(verbatim: MerchantNameRule.shown(sum.title, of: sum.newest)).foregroundStyle(AresiumColor.ink)) \(Text(verbatim: SumWording.count(sum.count)).foregroundStyle(AresiumColor.ink2))")
                    .aresiumType(.body).fixedSize(horizontal: false, vertical: true)
                if !line.isEmpty { LookText(line, .note, ink: AresiumColor.ink2).fixedSize(horizontal: false, vertical: true) }
                // At the accessibility sizes the total goes under the name, so the name has the row's width and wraps
                // only at its spaces; the total stays whole, narrowing only where even its own line is too short.
                if large { total.lineLimit(1).minimumScaleFactor(0.5) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !large { total.fixedSize() }
        }
        .padding(.vertical, typeSize.isAccessibilitySize ? 12 : 8)
        .frame(minHeight: LookSpace.row)
        .rowGround()
        .contentShape(Rectangle())
    }
}

struct SumCategoryButton: View {
    let on: Bool
    let palette: Palette
    /// What it adds up, for VoiceOver: a list's same names, or on a name's page that name in every category.
    var label = Text("Add up same names")
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // A plain symbol as the header's others, no glass: steel while on, grey while off.
            ZStack {
                if on { Circle().fill(AresiumColor.steel).opacity(0.18).frame(width: 32, height: 32) }
                Image(systemName: SumSymbol.category).foregroundStyle(on ? AresiumColor.steel : AresiumColor.muted)
            }
            .scaledFont(18, weight: .medium)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(on ? Text("On") : Text("Off"))
        .accessibilityAddTraits(.isToggle)
        .accessibilityIdentifier("sumCategory")
    }
}
