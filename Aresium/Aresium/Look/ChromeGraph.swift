import Accessibility
import Charts
import SwiftUI

/// A chrome line over months (`MonthGraph`): the wire in the chrome's gradient with a dark edge under it and a fine
/// light over it, a faint area under the finished months, the running month's stretch dashed, a dot on the chosen month,
/// two grid lines with their values at the end, the base line, and the months' initials under it (every month of the
/// graph's axis, a point or not; the chosen one in ink). A hold reads a month (a chip with its name and amount, one tick each time it moves to another); a tap chooses
/// one. VoiceOver reads the points and offers the graph as an audio graph.
struct ChromeGraph: View {
    let graph: MonthGraph
    /// A tap on a month: its point's index; nil: the graph only shows.
    var choose: ((Int) -> Void)? = nil
    /// Its test and screenshot name.
    var identifier = "categoryGraph"
    @Environment(\.chrome) private var chrome
    @Environment(\.windowLook) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The month a held finger reads; nil while none does.
    @State private var reading: Int?
    @State private var width: CGFloat = 0
    /// The reading chip's size, to keep it inside the graph.
    @State private var chipSize = CGSize.zero

    /// The plot's height and its room above (the dot), and the room the grid values take at the end.
    static let plotHeight: CGFloat = 110
    static let above: CGFloat = 6
    static let inset: CGFloat = 6
    /// The room under the plot for the months' initials, and the room at the end for the grid's values.
    static let labels: CGFloat = 30
    static let values: CGFloat = 52
    /// The series' name of each line and area (each segment's own, never shown).
    private static let part = "part"

    var body: some View {
        chart
            .frame(height: Self.plotHeight + Self.above)
            .padding(.bottom, Self.labels)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)          // the axes' labels must stay on their line
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .accessibilityChartDescriptor(MonthGraphDescriptor(graph: graph))
            .accessibilityIdentifier(identifier)
            .sensoryFeedback(.selection, trigger: reading) { _, new in new != nil }
            #if DEBUG
            .task(id: graph.points.count) {
                // Screenshots: `-readGraph <index>` shows the chip on that point, as a held finger would.
                if let index = LaunchArguments.value("-readGraph").flatMap(Int.init),
                   graph.points.contains(where: { $0.index == index }) { reading = index }
            }
            #endif
    }

    private var chart: some View {
        let points = graph.points
        let shown = reading ?? graph.chosen
        let inked = reading ?? graph.marked
        let plot = max(width - Self.values - 2 * Self.inset, 1)
        // All years' labels, as the months': only those that keep clear of each other.
        let ticks = graph.labels.map {
            ChartAxis.spaced($0, from: graph.axis.first?.index ?? 0, to: graph.axis.last?.index ?? 0, width: plot,
                             label: { _ in 28 })
        } ?? Set(ChartAxis.ticks(graph.axis, width: plot, label: { _ in 24 }, keeping: graph.marked))
        return Chart {
            RuleMark(y: .value("EUR", 0))
                .foregroundStyle(chrome.graphBase.color)
                .lineStyle(StrokeStyle(lineWidth: 1))
                .accessibilityHidden(true)
            ForEach(graph.stretches) { part in
                let done = part.stretches.done, running = part.stretches.running
                ForEach(done) { point in
                    AreaMark(x: .value("Month", point.index), yStart: .value("EUR", 0), yEnd: .value("EUR", point.value),
                             series: .value(Self.part, "area \(part.id)"))
                        .foregroundStyle(LinearGradient(colors: [chrome.graphArea.color, chrome.graphArea.color.opacity(0)],
                                                        startPoint: .top, endPoint: .bottom))
                        .accessibilityHidden(true)
                }
                ForEach(running) { point in
                    LineMark(x: .value("Month", point.index), y: .value("EUR", point.value),
                             series: .value(Self.part, "running \(part.id)"))
                        .foregroundStyle(chrome.graphDash.color)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 4]))
                        // Its first point is the finished stretch's last, read there already.
                        .accessibilityHidden(point.index != running.last?.index)
                        .accessibilityLabel(point.title).accessibilityValue(MonthGraph.amount(point.value))
                }
                if done.count > 1 {
                    ForEach(done) { point in
                        LineMark(x: .value("Month", point.index), y: .value("EUR", point.value),
                                 series: .value(Self.part, "edge \(part.id)"))
                            .foregroundStyle(chrome.graphUnderEdge.color)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .offset(y: 1.4)
                            .accessibilityHidden(true)
                    }
                    ForEach(done) { point in
                        LineMark(x: .value("Month", point.index), y: .value("EUR", point.value),
                                 series: .value(Self.part, "wire \(part.id)"))
                            .foregroundStyle(chrome.wire.style(in: CGSize(width: max(width, 1), height: Self.plotHeight)))
                            .lineStyle(StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round))
                            .accessibilityLabel(point.title).accessibilityValue(MonthGraph.amount(point.value))
                    }
                    ForEach(done) { point in
                        LineMark(x: .value("Month", point.index), y: .value("EUR", point.value),
                                 series: .value(Self.part, "light \(part.id)"))
                            .foregroundStyle(chrome.graphHighlight.color)
                            .lineStyle(StrokeStyle(lineWidth: 0.8, lineCap: .round, lineJoin: .round))
                            .offset(y: -0.7)
                            .accessibilityHidden(true)
                    }
                } else if let point = done.first, running.isEmpty {
                    // A month alone between gaps: a short stem of wire, so it still shows.
                    PointMark(x: .value("Month", point.index), y: .value("EUR", point.value))
                        .symbol { Circle().fill(chrome.wire.style(in: CGSize(width: 5, height: 5))).frame(width: 5) }
                        .accessibilityLabel(point.title).accessibilityValue(MonthGraph.amount(point.value))
                }
            }
            if let shown, let point = points.first(where: { $0.index == shown }) {
                PointMark(x: .value("Month", point.index), y: .value("EUR", point.value))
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
                        // One line: a five-digit balance ("20.000 €") narrows a little rather than wrapping.
                        Text(verbatim: graph.gridLabel(number)).font(.system(size: 11)).monospacedDigit()
                            .foregroundStyle(chrome.graphLabel.color)
                            .lineLimit(1).minimumScaleFactor(0.75)
                            .frame(width: Self.values - 6, alignment: .trailing)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                let frame = proxy.plotFrame.map { geometry[$0] } ?? .zero
                ZStack(alignment: .topLeading) {
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .gesture(ChartHold { location in read(location, proxy: proxy, plot: frame) })
                        .gesture(SpatialTapGesture().onEnded { event in
                            guard let choose, reading == nil,
                                  let index = index(at: event.location, proxy: proxy, plot: frame) else { return }
                            choose(index)
                        }, isEnabled: choose != nil)
                    ForEach(graph.axis.filter { ticks.contains($0.index) }) { point in
                        if let x = proxy.position(forX: point.index) {
                            Text(verbatim: graph.labels?[point.index] ?? point.label).font(.system(size: 11, weight: .medium))
                                .foregroundStyle(point.index == inked ? chrome.graphChosenLabel.color
                                                    : chrome.graphLabel.color)
                                .fixedSize()
                                .position(x: frame.minX + x, y: frame.maxY + 18)
                                .allowsHitTesting(false)
                        }
                    }
                    if let reading, let point = points.first(where: { $0.index == reading }),
                       let x = proxy.position(forX: point.index), let y = proxy.position(forY: point.value) {
                        // Moved by an offset, which leaves the layout under it alone where it reaches above the graph.
                        chip(point)
                            .onGeometryChange(for: CGSize.self) { $0.size } action: { chipSize = $0 }
                            .offset(chipCorner(over: CGPoint(x: frame.minX + x, y: frame.minY + y),
                                               in: geometry.size.width))
                            .opacity(chipSize == .zero ? 0 : 1)
                    }
                }
            }
            .accessibilityHidden(true)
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

    /// The month nearest to a place in the overlay, along the plot (`ChartReading.nearest`).
    private func index(at location: CGPoint, proxy: ChartProxy, plot: CGRect) -> Int? {
        guard !plot.isEmpty, let x: Double = proxy.value(atX: location.x - plot.minX) else { return nil }
        return ChartReading.nearest(to: x, in: graph.points)?.index
    }

    /// The finger held, moved or let go (nil): the month it reads, set only when it changes.
    private func read(_ location: CGPoint?, proxy: ChartProxy, plot: CGRect) {
        let index = location.flatMap { index(at: $0, proxy: proxy, plot: plot) }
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
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return HStack(spacing: 7) {
            Text(verbatim: text.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(AresiumColor.muted)
            Text(verbatim: text.amount).font(.system(size: 12.5, weight: .semibold)).monospacedDigit()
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
