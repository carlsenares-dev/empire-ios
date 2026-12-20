import SwiftUI
import UIKit

enum HeaderButtonLook {
    static let side: CGFloat = 42
}

extension View {
    func minimumTapArea() -> some View { modifier(MinimumTapArea()) }
}

private struct MinimumTapArea: ViewModifier {
    static let side: CGFloat = 44
    /// The control's drawn size, measured: the area grows by what it lacks.
    @State private var size = CGSize(width: side, height: side)

    func body(content: Content) -> some View {
        let horizontal = max(0, (Self.side - size.width) / 2)
        let vertical = max(0, (Self.side - size.height) / 2)
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .padding(.horizontal, horizontal).padding(.vertical, vertical)
            .contentShape(Rectangle())
            .padding(.horizontal, -horizontal).padding(.vertical, -vertical)
    }
}

struct HeaderLayout: Layout {
    let spacing: CGFloat

    private struct Parts {
        let leading: CGSize
        let title: CGSize
        let trailing: CGSize
    }

    private func parts(width: CGFloat, _ subviews: Subviews) -> Parts {
        let leading = subviews[0].sizeThatFits(.unspecified)
        let trailing = subviews[2].sizeThatFits(.unspecified)
        let room = max(0, width - leading.width - trailing.width - 2 * spacing)
        let title = subviews[1].sizeThatFits(ProposedViewSize(width: room, height: nil))
        return Parts(leading: leading, title: CGSize(width: min(title.width, room), height: title.height),
                     trailing: trailing)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 3 else { return .zero }
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(2 * spacing, +)
        let width = proposal.width ?? ideal
        let parts = parts(width: width, subviews)
        return CGSize(width: width, height: max(parts.leading.height, parts.title.height, parts.trailing.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let parts = parts(width: bounds.width, subviews)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(parts.leading))
        subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing,
                          proposal: ProposedViewSize(parts.trailing))
        let lowest = bounds.minX + parts.leading.width + spacing
        let highest = bounds.maxX - parts.trailing.width - spacing - parts.title.width
        let x = min(max(bounds.midX - parts.title.width / 2, lowest), max(lowest, highest))
        subviews[1].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(parts.title))
    }
}

/// A category's symbol in a row: the bare symbol, no square, in steel or the category's colour as Display says
/// (`LookSymbol`). In Settings' screens, where the colour is what is being chosen, always in its colour.
struct CategoryTile: View {
    let icon: String
    let color: String?

    /// In a list, as Display says.
    init(icon: String, color: String?, palette: Palette) {
        (self.icon, self.color) = (icon, color)
    }

    /// In Settings' screens, as Display says, like every list.
    init(icon: String, color: String) {
        (self.icon, self.color) = (icon, color)
    }

    var body: some View {
        LookSymbol(name: CategorySymbol.name(for: icon), color: color)
    }
}

struct ChartStretches {
    let done: [ChartPoint]
    let running: [ChartPoint]

    struct Segment: Identifiable {
        let id: Int
        let points: [ChartPoint]
        var stretches: ChartStretches { ChartStretches(points) }
    }

    /// The graph's lines, one per segment in the points' order: a line never joins two segments.
    static func segments(_ points: [ChartPoint]) -> [Segment] {
        var segments: [Segment] = []
        for point in points {
            if let last = segments.last, last.id == point.segment {
                segments[segments.count - 1] = Segment(id: last.id, points: last.points + [point])
            } else {
                segments.append(Segment(id: point.segment, points: [point]))
            }
        }
        return segments
    }

    init(_ points: [ChartPoint]) {
        guard points.count >= 2, let last = points.last, last.running else {
            done = points
            running = []
            return
        }
        done = Array(points.dropLast())
        running = Array(points.suffix(2))
    }
}

/// A hold that reads a graph: the finger's place from the moment it has rested `ChartReading.holdDuration`, while it
/// moves, and nil when it lifts.
struct ChartHold: UIGestureRecognizerRepresentable {
    /// Where the finger is while it reads; nil when it lifts or the hold is cancelled.
    let moved: (CGPoint?) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = ChartReading.holdDuration
        recognizer.allowableMovement = ChartReading.holdMovement
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: moved(context.converter.localLocation)
        default: moved(nil)
        }
    }
}

struct EmptyMessage: View {
    let text: String
    let palette: Palette
    var body: some View {
        Text(text).font(.system(.subheadline)).foregroundStyle(palette.muted)
            .frame(maxWidth: .infinity).padding(30)
    }
}

extension View {
    /// Asks before deleting, as an alert: its Cancel always shows (an iPhone's confirmation dialog leaves it out). Only
    /// Delete runs `deletes` (`DeleteAnswer`).
    func deleteQuestion(_ title: Text, isPresented: Binding<Bool>, delete: Text, message: Text,
                        deletes: @escaping () -> Void) -> some View {
        alert(title, isPresented: isPresented) {
            Button(role: .destructive) { DeleteAnswer.delete.act(deletes) } label: { delete }
            Button(role: .cancel) { DeleteAnswer.cancel.act(deletes) } label: { Text("Cancel") }
        } message: {
            message
        }
    }
}

/// The two answers to a delete question: Delete deletes, Cancel leaves everything as it is.
enum DeleteAnswer {
    case delete, cancel

    func act(_ deletes: () -> Void) {
        if self == .delete { deletes() }
    }
}

/// A day to choose, written as the app writes dates (`DayWording.short`, "26. Okt. 2025") on the picker's grey
/// capsule; a tap opens the calendar beside it.
struct DayField: View {
    let title: String
    @Binding var date: Date
    let range: PartialRangeThrough<Date>
    @State private var picking = false

    var body: some View {
        let shown = DayWording.short(date)
        Button { picking = true } label: {
            Text(verbatim: shown).font(.body).monospacedDigit().foregroundStyle(AresiumColor.ink)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(AresiumColor.fill, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: shown))
        .popover(isPresented: $picking) {
            DatePicker(title, selection: $date, in: range, displayedComponents: .date)
                .datePickerStyle(.graphical).labelsHidden()
                .environment(\.locale, AppLanguage.current.locale)
                .padding(12).frame(width: 330)
                .presentationCompactAdaptation(.popover)
        }
    }
}
