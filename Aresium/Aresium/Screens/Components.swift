import SwiftUI
import Charts
import UIKit

struct IconButton: View {
    let symbol: String
    let label: String
    let palette: Palette
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).headerButtonFace().foregroundStyle(palette.secondary)
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
}

enum HeaderButtonLook {
    static let side: CGFloat = 42
    static let spacing: CGFloat = 2
    /// The symbols' size: about the title's, so they read on the wall without a box around them.
    static let symbolSize: CGFloat = 19
}

extension View {
    /// A header button's face: its symbol at the header's size in the 42 pt square, the whole square tappable and the
    /// tap area grown to 44 pt. Put it inside the button's label.
    func headerButtonFace() -> some View {
        scaledFont(HeaderButtonLook.symbolSize, weight: .medium)
            .frame(width: HeaderButtonLook.side, height: HeaderButtonLook.side)
            .contentShape(Rectangle())
            .minimumTapArea()
    }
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

struct ScreenHeader: View {
    /// The category's icon of adding up: what it shows, and its tap.
    struct Sums {
        let on: Bool
        let toggle: () -> Void
    }

    struct Import {
        let store: ImportStore
        let choices: ImportChoices?
    }

    let title: String
    var subtitle: String? = nil
    var category: Category? = nil
    let palette: Palette
    var back: (() -> Void)? = nil
    var select: (() -> Void)? = nil
    var sums: Sums? = nil
    var search: (() -> Void)? = nil
    var imports: Import? = nil
    var dropPoint = false
    /// The start screen: VoiceOver's way to the chooser of the layouts, on the title (a hold on an empty spot otherwise).
    var chooseLayout: (() -> Void)? = nil
    /// Red mode's X, the way out of it (red is entered through the band); nil: none (the tour and Look around change no
    /// setting).
    let leaveRed: (() -> Void)?
    let openSettings: () -> Void
    var body: some View {
        HeaderLayout(spacing: 10) {
            if let back {
                IconButton(symbol: "chevron.left", label: String(localized: "Back"), palette: palette, action: back)
            } else {
                Image("Hermes").resizable().scaledToFit().frame(width: 38, height: 38)
                    .frame(width: HeaderButtonLook.side, height: HeaderButtonLook.side).accessibilityLabel("Aresium")
            }
            VStack(spacing: 2) {
                HStack(spacing: 7) {
                    if let category {
                        Image(systemName: CategorySymbol.name(for: category.icon))
                            .foregroundStyle(palette.categoryMark(category.color)).scaledFont(17)
                    }
                    WholeWords(title).font(AppFont.text(17, weight: .bold)).lineLimit(2)
                        .modifier(FileDropPoint(on: dropPoint))
                        .modifier(ChooseLayoutAction(choose: chooseLayout))
                }
                if let subtitle {
                    Text(subtitle).font(AppFont.text(12)).foregroundStyle(palette.muted)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.center)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)       // between the buttons, which keep their size
            HStack(spacing: HeaderButtonLook.spacing) {
                if palette.red, let leaveRed {
                    IconButton(symbol: "xmark", label: String(localized: "Exit Aresium mode"), palette: palette,
                               action: leaveRed)
                }
                if let select {
                    IconButton(symbol: "checkmark.circle", label: String(localized: "Select"), palette: palette,
                               action: select)
                        .tourAnchor(.selectIcon)
                        .accessibilityIdentifier("selectPayments")
                }
                if let sums {
                    SumCategoryButton(on: sums.on, palette: palette, action: sums.toggle)
                        .tourAnchor(.sumIcon)
                        .transition(.opacity)
                }
                if let search {
                    IconButton(symbol: "magnifyingglass", label: String(localized: "Search"), palette: palette,
                               action: search)
                        .tourAnchor(.search)
                }
                if let imports {
                    ImportButton(store: imports.store, palette: palette, choices: imports.choices)
                        .tourAnchor(.importButton)
                }
                IconButton(symbol: "gearshape", label: String(localized: "Settings"), palette: palette, action: openSettings)
                    .tourAnchor(.settings)
            }
        }.padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 10)
    }
}

private struct ChooseLayoutAction: ViewModifier {
    let choose: (() -> Void)?

    func body(content: Content) -> some View {
        if let choose { content.accessibilityAction(named: Text("Change layout"), choose) } else { content }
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

struct ValueRow: View {
    let title: String
    let category: Category?
    let total: Double
    let palette: Palette
    var amount: Text? = nil
    /// A month still running: its name and amount in the second ink, as Numbers' months say.
    var quiet = false
    /// The list's widest amount (`ValueRow.amountWidth`), so the amounts line up in one column; nil: as wide as its own.
    var amountWidth: CGFloat? = nil
    var share: String? = nil

    /// The room the widest of a list's totals takes, as `number` sets them.
    static func amountWidth(_ totals: [Double], at typeSize: DynamicTypeSize) -> CGFloat {
        LongestWord.amounts(totals.map { Money.total($0) }, face: .spaceGrotesk, size: 15, at: typeSize)
    }

    /// Where the words start: the divider under a row begins there.
    static func textInset(category: Bool) -> CGFloat { category ? Spacing.inner + 28 + 12 : Spacing.inner }

    /// A row on its card is its mark, its name and its amount; the bar under the name went, since the
    /// split bar above the rows (a month) or the graph (a category's, a name's months) shows the sizes at a glance.
    var body: some View {
        HStack(spacing: 12) {
            if let category { CategoryTile(icon: category.icon, color: category.color, palette: palette) }
            RowColumns {
                if let share {
                    let percentage = Text(verbatim: share).font(TypeScale.secondary).foregroundStyle(palette.secondary)
                    Text("\(Text(verbatim: title)) \(percentage)")
                        .font(TypeScale.rowTitle).fixedSize(horizontal: false, vertical: true)
                } else {
                    WholeWords(title).font(TypeScale.rowTitle)
                }
            } amount: {
                number.frame(minWidth: amountWidth, alignment: .trailing)
            }
            Image(systemName: "chevron.right").scaledFont(12, weight: .semibold).foregroundStyle(palette.muted)
                .accessibilityHidden(true)
        }.foregroundStyle(quiet ? palette.secondary : palette.ink)
            .padding(.horizontal, Spacing.inner).padding(.vertical, category == nil ? 13 : 10)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
    }

    private var number: some View { (amount ?? Text(Money.total(total))).font(TypeScale.rowAmount).fixedSize() }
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

struct DashboardStatus: View {
    let store: DashboardStore
    let palette: Palette
    var body: some View {
        if store.isLoading {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading dashboard…").font(AppFont.text(12))
            }.foregroundStyle(palette.secondary).padding(8)
        }
        if let error = store.error {
            HStack(alignment: .top) {
                Text(error).font(AppFont.text(12)).frame(maxWidth: .infinity, alignment: .leading)
                Button("Retry") { Task { await store.reload() } }.font(AppFont.text(12, weight: .bold))
                    .disabled(store.isLoading)
            }.foregroundStyle(palette.ink).padding(12).background(palette.card2, in: RoundedRectangle(cornerRadius: AresiumRadius.medium))
                .padding(.horizontal, 14).accessibilityElement(children: .contain)
        }
    }
}

/// The graph's title under its x axis, or none (`SeriesChart.showsXTitle`).
private struct XAxisTitle: ViewModifier {
    let title: String
    let shown: Bool

    func body(content: Content) -> some View {
        if shown { content.chartXAxisLabel(title, alignment: .center) } else { content }
    }
}

struct SeriesChart: View {
    static let dashboardHeight: CGFloat = 235
    private static let stretch = "stretch"

    let points: [ChartPoint]
    let color: Color
    let palette: Palette
    let xTitle: String
    /// A tap on a point opens it (the month graphs: Overview's month page, a category's month, a name's month); nil: the
    /// graph only shows its numbers (the day graphs).
    var onPick: ((Int) -> Void)? = nil
    var axis: [ChartPoint]? = nil
    var marked: Int? = nil
    var signed = false
    /// `xTitle` under the axis: omitted to reduce clutter, the months and days name themselves.
    var showsXTitle = false
    /// Money spent or received (a month's, a day's) as bars, amounts of their own; false: a level that
    /// goes on (the accounts) as a line.
    var bars = true
    @State private var reading: Int?
    /// The chip's width, measured, so it stays inside the graph at either end.
    @State private var chipWidth: CGFloat = 0
    /// The overlay's size and the plot's frame in it, kept as they change (they do not while the graph scrolls with its
    /// list), for the finger's place and the marks.
    @State private var layout = ChartLayout()
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The graph's words grow up to here: its height stays, and beyond this they would take the place of the line.
    private static let largestText = DynamicTypeSize.accessibility1
    /// The plot's padding at either end (`chartXScale`).
    private static let plotPadding: CGFloat = 16

    /// From the first point to the last, as measured; before that, about an iPhone's.
    private var pointsWidth: CGFloat {
        (layout.plot.width > 0 ? layout.plot.width : 320) - 2 * Self.plotPadding
    }

    private func labelWidth(_ text: String) -> CGFloat {
        let size = UIFontMetrics(forTextStyle: .body).scaledValue(for: 10, compatibleWith: UITraitCollection(
            preferredContentSizeCategory: UIContentSizeCategory(min(typeSize, Self.largestText))))
        return CGFloat(text.count) * 0.6 * size
    }

    /// A bar's width: about three fifths of the room between two places, between 3 and 22 pt.
    private var barWidth: CGFloat {
        let places = axis ?? points
        guard let first = places.first?.index, let last = places.last?.index, last > first else { return 22 }
        return min(22, max(3, pointsWidth / CGFloat(last - first) * 0.6))
    }

    /// Completed months step back while another month is marked or read.
    private func barColor(_ point: ChartPoint) -> Color {
        guard !point.running else { return .clear }
        let focus = reading ?? marked
        return focus == nil || focus == point.index ? color : color.opacity(0.42)
    }

    /// A running month keeps the series colour as an outline. Its BarMark still supplies the axes and VoiceOver.
    @ViewBuilder private func runningBar(_ point: ChartPoint, proxy: ChartProxy) -> some View {
        let plot = layout.plot
        if !plot.isEmpty, let x = proxy.position(forX: point.index),
           let y = proxy.position(forY: point.value), let zero = proxy.position(forY: 0.0) {
            let height = abs(zero - y)
            let focus = reading ?? marked
            let weight: CGFloat = focus == nil || focus == point.index ? 2 : 1
            RoundedRectangle(cornerRadius: min(4, barWidth / 3), style: .continuous)
                .strokeBorder(color, lineWidth: min(weight, barWidth / 2, height / 2))
                .frame(width: barWidth, height: height)
                .position(x: plot.minX + x, y: plot.minY + (y + zero) / 2)
                .allowsHitTesting(false)
        }
    }

    var body: some View {
        // One point (only one month of data so far): a line and its area need two, so they would draw nothing and leave
        // an empty plot. That point stands as a stem from zero with a dot, in the middle of the plot.
        if let axis, let first = axis.first?.index, let last = axis.last?.index, first < last {
            chart.chartXScale(domain: first...last, range: .plotDimension(padding: Self.plotPadding))
        } else if let domain = ChartAxis.singlePointDomain(axis ?? points) {
            chart.chartXScale(domain: domain, range: .plotDimension(padding: Self.plotPadding))
        } else {
            chart.chartXScale(range: .plotDimension(padding: Self.plotPadding))
        }
    }

    private var chart: some View {
        let scale = ChartAxis.values(points.map(\.value))
        return Chart {
            if bars {
                // A month's or a day's money as a bar of its own, so a month alone (the first with
                // data) is a short bar, not a lone dot, and no line falls to a month still running: that bar is outlined.
                ForEach(points) { point in
                    BarMark(x: .value(xTitle, point.index), y: .value("EUR", point.value), width: .fixed(barWidth))
                        .foregroundStyle(barColor(point))
                        .cornerRadius(min(4, barWidth / 3), style: .continuous)
                        .accessibilityLabel(point.label).accessibilityValue(amount(point.value))
                }
            } else if points.count == 1, let point = points.first {
                RuleMark(x: .value(xTitle, point.index), yStart: .value("EUR", 0), yEnd: .value("EUR", point.value))
                    .foregroundStyle(color).lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round))
                PointMark(x: .value(xTitle, point.index), y: .value("EUR", point.value))
                    .foregroundStyle(color).symbolSize(70)
                    .accessibilityLabel(point.label).accessibilityValue(amount(point.value))
            } else {
                ForEach(ChartStretches.segments(points)) { part in
                    if part.points.count == 1, let point = part.points.first {
                        PointMark(x: .value(xTitle, point.index), y: .value("EUR", point.value))
                            .foregroundStyle(color).symbolSize(30)
                            .accessibilityLabel(point.label).accessibilityValue(amount(point.value))
                    }
                    ForEach(part.stretches.done) { point in
                        AreaMark(x: .value(xTitle, point.index), y: .value("EUR", point.value),
                                 series: .value(Self.stretch, "done \(part.id)"), stacking: .unstacked)
                            .foregroundStyle(LinearGradient(colors: [color.opacity(0.22), color.opacity(0)],
                                                            startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value(xTitle, point.index), y: .value("EUR", point.value),
                                 series: .value(Self.stretch, "done \(part.id)"))
                            .foregroundStyle(color).lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                            .accessibilityHidden(part.points.count == 1)
                            .accessibilityLabel(point.label).accessibilityValue(amount(point.value))
                    }
                    ForEach(part.stretches.running) { point in
                        AreaMark(x: .value(xTitle, point.index), y: .value("EUR", point.value),
                                 series: .value(Self.stretch, "running \(part.id)"), stacking: .unstacked)
                            .foregroundStyle(LinearGradient(colors: [color.opacity(0.08), color.opacity(0)],
                                                            startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value(xTitle, point.index), y: .value("EUR", point.value),
                                 series: .value(Self.stretch, "running \(part.id)"))
                            .foregroundStyle(color.opacity(0.4))
                            .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                            // Its first point is the done stretch's last, read there already.
                            .accessibilityHidden(point.index != part.stretches.running.last?.index)
                            .accessibilityLabel(point.label).accessibilityValue(amount(point.value))
                    }
                }
            }
        }
        // From zero to a round number above the highest in three or four round steps, one faint line each; below
        // zero only where the values go there.
        .chartYScale(domain: scale.domain)
        .chartXAxis {
            let places = axis ?? points
            AxisMarks(preset: .aligned, values: ChartAxis.ticks(places, width: pointsWidth, label: labelWidth)) { value in
                AxisValueLabel(centered: false, anchor: .top, offsetsMarks: false) {
                    if let index = value.as(Int.self), let point = places.first(where: { $0.index == index }) {
                        Text(point.label).font(AppFont.amount(10, weight: index == marked ? .bold : .medium))
                            .foregroundStyle(index == marked ? palette.ink : palette.muted)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: scale.ticks) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(palette.grid)
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(signed ? Money.signedTotal(number) : Money.total(number)).font(AppFont.amount(10, weight: .medium))
                            .foregroundStyle(palette.muted)
                    }
                }
            }
        }
        .modifier(XAxisTitle(title: xTitle, shown: showsXTitle))
        .chartOverlay { proxy in
            ZStack(alignment: .topLeading) {
                // The finger's layer: a hold reads the graph (`ChartHold`), a tap opens a month where one opens.
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .gesture(ChartHold { location in read(location, proxy: proxy) })
                    .gesture(SpatialTapGesture().onEnded { event in
                        guard let onPick, reading == nil,
                              let index = index(at: event.location, proxy: proxy, insidePlot: true, in: axis ?? points)
                        else { return }
                        onPick(index)
                    }, isEnabled: onPick != nil)
                if bars {
                    ForEach(points.filter(\.running)) { point in runningBar(point, proxy: proxy) }
                }
                if let reading, let point = points.first(where: { $0.index == reading }) {
                    readingMarks(point, proxy: proxy)
                } else if let marked {
                    markedMarks(marked, proxy: proxy)
                }
            }
            .onGeometryChange(for: ChartLayout.self) { geometry in
                ChartLayout(size: geometry.size, plot: proxy.plotFrame.map { geometry[$0] } ?? .zero)
            } action: { layout = $0 }
            .accessibilityHidden(true)            // VoiceOver reads the points themselves
        }
        .sensoryFeedback(.selection, trigger: reading) { _, new in new != nil }
        #if DEBUG
        .task(id: points.count) {
            // Screenshots: `-readGraph <index>` shows the chip on that point, as a held finger would.
            if let index = LaunchArguments.value("-readGraph").flatMap(Int.init),
               points.contains(where: { $0.index == index }) { reading = index }
        }
        #endif
        .dynamicTypeSize(...Self.largestText)
        .padding(.horizontal, 18).padding(.vertical, 12)
    }

    /// The point under a place in the overlay: the nearest one along the plot (`ChartReading.nearest`); with
    /// `insidePlot`, only for a place inside the plot (a tap on the axes opens nothing).
    private func index(at location: CGPoint, proxy: ChartProxy, insidePlot: Bool, in places: [ChartPoint]? = nil) -> Int? {
        let plot = layout.plot
        guard !plot.isEmpty else { return nil }
        if insidePlot && !plot.contains(location) { return nil }
        guard let x: Double = proxy.value(atX: location.x - plot.minX) else { return nil }
        return ChartReading.nearest(to: x, in: places ?? points)?.index
    }

    /// An amount as the graph writes it: whole euros, with its sign for a change.
    private func amount(_ value: Double) -> String { signed ? Money.signedTotal(value) : Money.total(value) }

    /// The finger held, moved or let go (nil): the point it reads, set only when it changes (one haptic tick per point).
    private func read(_ location: CGPoint?, proxy: ChartProxy) {
        let index = location.flatMap { self.index(at: $0, proxy: proxy, insidePlot: false) }
        guard index != reading else { return }
        reading = index
        #if DEBUG
        ChartReading.logReading(index.flatMap { index in points.first { $0.index == index } })
        #endif
    }

    /// The website's hover marks in the app's inks: a dashed guide from the plot's foot up to the chip, a dot on the line
    /// ringed in the wall's colour, and the chip just above the plot, inside the graph's width; on bars the bar itself.
    @ViewBuilder
    private func readingMarks(_ point: ChartPoint, proxy: ChartProxy) -> some View {
        let plot = layout.plot
        if !plot.isEmpty, let px = proxy.position(forX: point.index), let py = proxy.position(forY: point.value) {
            let x = plot.minX + px, y = plot.minY + py
            let chipBottom = plot.minY - 2
            if bars {
                // The bar read is drawn in full (`barColor`); a guide from its top up to the chip.
                guide(at: x, from: y - 3, to: chipBottom)
            } else {
                guide(at: x, to: chipBottom)
                dot(at: CGPoint(x: x, y: y))
            }
            // The chip's foot on a point just above the plot (an overlay of a point, so its height needs no measuring);
            // sideways it follows the finger and stops at the graph's edges.
            let half = chipWidth / 2
            Color.clear.frame(width: 1, height: 1)
                .overlay(alignment: .bottom) {
                    ChartChip(point: point, color: color, palette: palette, signed: signed)
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { chipWidth = $0 }
                }
                .position(x: min(max(half, x), max(half, layout.size.width - half)), y: chipBottom)
        }
    }

    @ViewBuilder
    private func markedMarks(_ index: Int, proxy: ChartProxy) -> some View {
        let plot = layout.plot
        // Bars mark their place by their colour alone (`barColor`).
        if !bars, !plot.isEmpty, let px = proxy.position(forX: index) {
            let x = plot.minX + px
            guide(at: x, to: plot.minY)
            if let point = points.first(where: { $0.index == index }), let py = proxy.position(forY: point.value) {
                dot(at: CGPoint(x: x, y: plot.minY + py))
            }
        }
    }

    /// The dashed guide from the plot's foot (or `bottom`) up to `top`.
    private func guide(at x: CGFloat, from bottom: CGFloat? = nil, to top: CGFloat) -> some View {
        Path { path in
            path.move(to: CGPoint(x: x, y: bottom ?? layout.plot.maxY))
            path.addLine(to: CGPoint(x: x, y: top))
        }
        .stroke(palette.guide, style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
    }

    /// A dot on the line, ringed in the wall's colour.
    private func dot(at place: CGPoint) -> some View {
        Circle().fill(color).frame(width: 9, height: 9)
            .overlay(Circle().stroke(palette.background, lineWidth: 2))
            .position(place)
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

/// Where a graph's plot lies in its overlay (`SeriesChart.layout`).
private nonisolated struct ChartLayout: Equatable, Sendable {
    var size = CGSize.zero
    var plot = CGRect.zero
}

/// The chip of a graph read by a finger (the website's `.chart-tip`, one line on the phone): the day or month in muted
/// figures, a dot in the line's colour and the amount to the cent in ink, on the second card over the wall with its
/// hairline and the cards' shadow (`ChartReading.chip`).
private struct ChartChip: View {
    let point: ChartPoint
    let color: Color
    let palette: Palette
    var signed = false

    var body: some View {
        let chip = ChartReading.chip(point, signed: signed)
        let shape = RoundedRectangle(cornerRadius: AresiumRadius.small, style: .continuous)
        HStack(spacing: 7) {
            Text(verbatim: chip.title).font(AppFont.amount(11, weight: .bold)).foregroundStyle(palette.muted)
            Circle().fill(color).frame(width: 6, height: 6)
            Text(verbatim: chip.amount).font(AppFont.amount(12.5, weight: .semibold)).foregroundStyle(palette.ink)
        }
        .lineLimit(1)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background { shape.fill(palette.background).overlay(shape.fill(palette.card2)) }
        .overlay(shape.strokeBorder(palette.line))
        .shadow(color: Ink.shadow.opacity(0.7), radius: 5, y: 2)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)        // a chip, as the axes' labels: it must stay one line
        .allowsHitTesting(false)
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
