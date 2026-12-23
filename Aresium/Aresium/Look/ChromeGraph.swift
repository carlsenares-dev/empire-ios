import Accessibility
import Charts
import SwiftUI

/// A chrome line over months (`MonthGraph`): the wire in the chrome's gradient with a dark edge under it and a fine
/// light over it, a faint area under the finished months, the running month's stretch dashed, a dot on the chosen month,
/// two grid lines with their values at the end, the base line, and the months' initials under it (every month of the
/// graph's axis, a point or not; the chosen one in ink). A hold reads a month (a chip with its name and amount, one
/// tick each time it moves to another); a tap chooses one: on the plot the nearest point's, on the initials the month
/// standing there, a point or not. VoiceOver reads the points and offers the graph as an audio graph.
struct ChromeGraph: View {
    let graph: MonthGraph
    /// A tap on a month: its index, also one without a point (a tap under the plot), which the page may not be able to
    /// show; nil: the graph only shows.
    var choose: ((Int) -> Void)? = nil
    /// Its test and screenshot name.
    var identifier = "categoryGraph"
    @Environment(\.chrome) private var chrome
    @Environment(\.windowLook) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The month a held finger reads; nil while none does.
    @State private var reading: Int?
    @State private var width: CGFloat = 0
    /// The widest grid value as drawn (at the text size, capped), so its column never cuts one.
    @State private var widestValue: CGFloat = 0
    /// The reading chip's size, to keep it inside the graph.
    @State private var chipSize = CGSize.zero
    /// The plot's frame in the graph's own space (`space`), as the chart lays it out.
    @State private var plotFrame = CGRect.zero

    /// The plot's height and its room above (the dot), and the room the grid values take at the end.
    static let plotHeight: CGFloat = 110
    static let above: CGFloat = 6
    static let inset: CGFloat = 6
    /// The room under the plot for the months' initials, and the room at the end for the grid's values.
    static let labels: CGFloat = 30
    /// How far under the plot the initials' middle stands. A tap less than half as far under it still means the plot.
    private static let initials: CGFloat = 18
    static let values: CGFloat = 52
    /// The series' name of each line and area (each segment's own, never shown).
    private static let part = "part"
    /// The graph's own coordinate space: the plot, its months' initials under it and the values' column.
    private static let space = "chromeGraph"

    var body: some View {
        chart
            .frame(height: Self.plotHeight + Self.above)
            .padding(.bottom, Self.labels)
            .background { gridValuesMeasure }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)          // the axes' labels must stay on their line
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .accessibilityChartDescriptor(MonthGraphDescriptor(graph: graph))
            .accessibilityIdentifier(identifier)
            // Over the chart and the initials under it, outside the chart's own frame: a tap on an initial chooses its
            // month as a tap on the plot does, and VoiceOver finds each month's column there.
            .overlay(alignment: .topLeading) { touches }
            .coordinateSpace(.named(Self.space))
            .sensoryFeedback(.selection, trigger: reading) { _, new in new != nil }
            #if DEBUG
            .task(id: graph.points.count) {
                // Screenshots: `-readGraph <index>` shows the chip on that point, as a held finger would.
                if let index = LaunchArguments.value("-readGraph").flatMap(Int.init),
                   graph.points.contains(where: { $0.index == index }) { reading = index }
            }
            #endif
    }

    /// The room at the end for the grid's values: at least `values`, else the widest value and its spacing.
    private var valuesWidth: CGFloat { max(Self.values, ceil(widestValue) + 6) }

    private func gridValue(_ number: Double) -> some View {
        Text(verbatim: graph.gridLabel(number)).scaledFont(11, cap: 1.3, tabularDigits: true)
    }

    /// The grid's values, hidden, as the axis draws them: the widest sets `widestValue`.
    private var gridValuesMeasure: some View {
        ZStack {
            ForEach(graph.grid, id: \.self) { number in gridValue(number).fixedSize() }
        }
        .hidden()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { widestValue = $0 }
    }

    private var chart: some View {
        let points = graph.points
        let shown = reading ?? graph.chosen
        let inked = reading ?? graph.marked
        let plot = max(width - valuesWidth - 2 * Self.inset, 1)
        let unit = HomeCurrency.current.code
        // All years' labels, as the months': only those that keep clear of each other.
        let ticks = graph.labels.map {
            ChartAxis.spaced($0, from: graph.axis.first?.index ?? 0, to: graph.axis.last?.index ?? 0, width: plot,
                             label: { _ in 28 })
        } ?? Set(ChartAxis.ticks(graph.axis, width: plot, label: { _ in 24 }, keeping: graph.marked))
        return Chart {
            RuleMark(y: .value(unit, 0))
                .foregroundStyle(chrome.graphBase.color)
                .lineStyle(StrokeStyle(lineWidth: 1))
                .accessibilityHidden(true)
            ForEach(graph.stretches) { part in
                let done = part.stretches.done, running = part.stretches.running
                ForEach(done) { point in
                    AreaMark(x: .value("Month", point.index), yStart: .value(unit, 0), yEnd: .value(unit, point.value),
                             series: .value(Self.part, "area \(part.id)"))
                        .foregroundStyle(LinearGradient(colors: [chrome.graphArea.color, chrome.graphArea.color.opacity(0)],
                                                        startPoint: .top, endPoint: .bottom))
                        .accessibilityHidden(true)
                }
                ForEach(running) { point in
                    LineMark(x: .value("Month", point.index), y: .value(unit, point.value),
                             series: .value(Self.part, "running \(part.id)"))
                        .foregroundStyle(chrome.graphDash.color)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 4]))
                        .accessibilityHidden(true)                  // read in the overlay (`monthElement`)
                }
                if done.count > 1 {
                    ForEach(done) { point in
                        LineMark(x: .value("Month", point.index), y: .value(unit, point.value),
                                 series: .value(Self.part, "edge \(part.id)"))
                            .foregroundStyle(chrome.graphUnderEdge.color)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .offset(y: 1.4)
                            .accessibilityHidden(true)
                    }
                    ForEach(done) { point in
                        LineMark(x: .value("Month", point.index), y: .value(unit, point.value),
                                 series: .value(Self.part, "wire \(part.id)"))
                            .foregroundStyle(chrome.wire.style(in: CGSize(width: max(width, 1), height: Self.plotHeight)))
                            .lineStyle(StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round))
                            .accessibilityHidden(true)
                    }
                    ForEach(done) { point in
                        LineMark(x: .value("Month", point.index), y: .value(unit, point.value),
                                 series: .value(Self.part, "light \(part.id)"))
                            .foregroundStyle(chrome.graphHighlight.color)
                            .lineStyle(StrokeStyle(lineWidth: 0.8, lineCap: .round, lineJoin: .round))
                            .offset(y: -0.7)
                            .accessibilityHidden(true)
                    }
                } else if let point = done.first, running.isEmpty {
                    // A month alone between gaps: a short stem of wire, so it still shows.
                    PointMark(x: .value("Month", point.index), y: .value(unit, point.value))
                        .symbol { Circle().fill(chrome.wire.style(in: CGSize(width: 5, height: 5))).frame(width: 5) }
                        .accessibilityHidden(true)
                }
            }
            if let shown, let point = points.first(where: { $0.index == shown }) {
                PointMark(x: .value("Month", point.index), y: .value(unit, point.value))
                    .symbol { GraphDot() }
                    .accessibilityHidden(true)
            }
        }
        .chartXScale(domain: xDomain, range: .plotDimension(startPadding: Self.inset, endPadding: Self.inset))
        .chartYScale(domain: graph.bottom...graph.top)
        // The months' initials are drawn under their points in the overlay, the chosen one in ink.
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: graph.grid) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(chrome.graphGrid.color)
                AxisValueLabel(horizontalSpacing: 6) {
                    if let number = value.as(Double.self) {
                        // One line in a column as wide as the widest value (five figures at the largest text).
                        gridValue(number).foregroundStyle(chrome.graphLabel.color)
                            .lineLimit(1)
                            .frame(width: valuesWidth - 6, alignment: .trailing)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                let frame = proxy.plotFrame.map { geometry[$0] } ?? .zero
                ZStack(alignment: .topLeading) {
                    // The plot's frame for the touches over the whole graph (`touches`).
                    Color.clear
                        .onGeometryChange(for: CGRect.self) { space in
                            let origin = space.frame(in: .named(Self.space)).origin
                            return (proxy.plotFrame.map { space[$0] } ?? .zero).offsetBy(dx: origin.x, dy: origin.y)
                        } action: { plotFrame = $0 }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    ForEach(graph.axis.filter { ticks.contains($0.index) }) { point in
                        if let x = proxy.position(forX: point.index) {
                            Text(verbatim: graph.labels?[point.index] ?? point.label).scaledFont(11, weight: .medium, cap: 1.3)
                                .foregroundStyle(point.index == inked ? chrome.graphChosenLabel.color
                                                    : chrome.graphLabel.color)
                                .fixedSize()
                                .position(x: frame.minX + x, y: frame.maxY + Self.initials)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    if let reading, let point = points.first(where: { $0.index == reading }),
                       let x = proxy.position(forX: point.index), let y = proxy.position(forY: point.value) {
                        // Moved by an offset, which leaves the layout under it alone where it reaches above the graph.
                        chip(point)
                            .accessibilityHidden(true)
                            .onGeometryChange(for: CGSize.self) { $0.size } action: { chipSize = $0 }
                            .offset(chipCorner(over: CGPoint(x: frame.minX + x, y: frame.minY + y),
                                               in: geometry.size.width))
                            .opacity(chipSize == .zero ? 0 : 1)
                    }
                }
            }
        }
        // With Reduce Motion the dot and the labels change in place.
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: graph)
    }

    /// The months' range, every month of the axis (a month at either end without a point keeps its place): one month
    /// alone stands in the middle of the plot.
    private var xDomain: ClosedRange<Int> {
        guard let first = graph.axis.first?.index, let last = graph.axis.last?.index, first < last else {
            let index = graph.axis.first?.index ?? 0
            return (index - 1)...(index + 1)
        }
        return first...last
    }

    /// The touches over the whole graph: a hold reads the month under the finger, a tap chooses one (`tapped`), and
    /// VoiceOver gets each month with a point as an element of its own.
    private var touches: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.clear).contentShape(Rectangle())
                .gesture(ChartHold { location in read(location) })
                .gesture(SpatialTapGesture(coordinateSpace: .named(Self.space)).onEnded { event in
                    guard let choose, reading == nil, let index = tapped(at: event.location) else { return }
                    choose(index)
                }, isEnabled: choose != nil)
                .accessibilityHidden(true)
            ForEach(graph.points) { point in monthElement(point) }
        }
    }

    /// Where a month stands along the graph: the chart's x scale (`xDomain` over the plot, `inset` in from each end).
    private func position(of index: Int) -> CGFloat {
        let domain = xDomain, span = plotFrame.width - 2 * Self.inset
        return plotFrame.minX + Self.inset + span * CGFloat(index - domain.lowerBound) / CGFloat(domain.upperBound - domain.lowerBound)
    }

    /// A month for VoiceOver: its column of the plot with its initial under it, centred on its point, read with its
    /// amount; activated, it chooses the month.
    private func monthElement(_ point: ChartPoint) -> some View {
        let column = max(plotFrame.width / CGFloat(max(graph.axis.count, 1)), 1)
        // The element is the column itself, placed afterwards, so its frame is the column's.
        return Rectangle().fill(.clear)
            .frame(width: column, height: plotFrame.height + Self.labels)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: point.title))
            .accessibilityValue(Text(verbatim: MonthGraph.amount(point.value)))
            .accessibilityAddTraits(choose == nil ? [] : .isButton)
            .accessibilityAction { choose?(point.index) }
            .accessibilityHidden(plotFrame.isEmpty)
            .position(x: position(of: point.index), y: plotFrame.minY + (plotFrame.height + Self.labels) / 2)
            .allowsHitTesting(false)
    }

    /// A place in the graph's space on the chart's index scale, along the plot; nil before the chart is laid out.
    private func scale(at location: CGPoint) -> Double? {
        let domain = xDomain, span = plotFrame.width - 2 * Self.inset
        guard !plotFrame.isEmpty, span > 0 else { return nil }
        return Double(domain.lowerBound)
            + Double((location.x - plotFrame.minX - Self.inset) / span) * Double(domain.upperBound - domain.lowerBound)
    }

    /// The month a tap chooses (`ChartReading.tapped`): under the plot are the months' initials.
    private func tapped(at location: CGPoint) -> Int? {
        scale(at: location).flatMap {
            ChartReading.tapped(at: $0, onInitials: location.y > plotFrame.maxY + Self.initials / 2,
                                points: graph.points, axis: graph.axis)
        }
    }

    /// The finger held, moved or let go (nil): the month it reads, set only when it changes.
    private func read(_ location: CGPoint?) {
        let index = location.flatMap { scale(at: $0) }.flatMap { ChartReading.nearest(to: $0, in: graph.points)?.index }
        guard index != reading else { return }
        reading = index
        #if DEBUG
        ChartReading.logReading(index.flatMap { index in graph.points.first { $0.index == index } })
        #endif
    }

    /// Where the chip's corner goes: centred over the point and inside the graph's width; just above the point, or under
    /// it where the room above the graph would not hold it clear of the dot.
    private func chipCorner(over point: CGPoint, in width: CGFloat) -> CGSize {
        let half = chipSize.width / 2
        let above = point.y - 13 - chipSize.height
        return CGSize(width: min(max(point.x, half), max(half, width - half)) - half,
                      height: above >= -14 ? above : point.y + 13)
    }

    /// The read month's name and amount.
    private func chip(_ point: ChartPoint) -> some View {
        let text = (title: point.title, amount: MonthGraph.preciseAmount(point.value))
        let shape = RoundedRectangle(cornerRadius: AresiumRadius.small, style: .continuous)
        return HStack(spacing: 7) {
            Text(verbatim: text.title).scaledFont(11, weight: .semibold).foregroundStyle(AresiumColor.muted)
            Text(verbatim: text.amount).scaledFont(12.5, weight: .semibold, tabularDigits: true)
                .foregroundStyle(AresiumColor.ink)
        }
        .lineLimit(1)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background { shape.fill(AresiumColor.top) }
        .overlay { shape.strokeBorder(AresiumColor.line, lineWidth: 0.5) }
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityIdentifier("graphReading")
    }
}

/// The dot on the chosen month: a ring in the wall's colour round the chrome's dot.
private struct GraphDot: View {
    @Environment(\.chrome) private var chrome

    var body: some View {
        ZStack {
            Circle().fill(AresiumColor.ground)
            Circle().strokeBorder(chrome.graphRing.color, lineWidth: 1)
            Circle().fill(chrome.dot.style(in: CGSize(width: 10, height: 10))).frame(width: 10, height: 10)
        }
        .frame(width: 19, height: 19)
    }
}

/// The graph as an audio graph and a data table for VoiceOver: each month by name with its amount.
struct MonthGraphDescriptor: AXChartDescriptorRepresentable {
    let graph: MonthGraph

    func makeChartDescriptor() -> AXChartDescriptor {
        let points = graph.points
        let xAxis = AXCategoricalDataAxisDescriptor(title: String(localized: "Month"), categoryOrder: points.map(\.title))
        let yAxis = AXNumericDataAxisDescriptor(title: String(localized: "Amount"), range: graph.bottom...graph.top,
                                                gridlinePositions: graph.grid) { MonthGraph.amount($0) }
        let series = AXDataSeriesDescriptor(name: String(localized: "Amount"), isContinuous: true,
                                            dataPoints: points.map { AXDataPoint(x: $0.title, y: $0.value) })
        return AXChartDescriptor(title: nil, summary: nil, xAxis: xAxis, yAxis: yAxis, additionalAxes: [],
                                 series: [series])
    }
}
