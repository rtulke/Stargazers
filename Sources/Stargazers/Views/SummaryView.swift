import Charts
import StargazersCore
import SwiftUI

/// Total stars, growth in the selected period and its distribution over time.
struct SummaryView: View {
    let growth: Growth
    let period: Period
    @State private var hovered: GrowthBucket?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Stars received")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(growth.stars, format: .number)
                        .font(.system(size: 34, weight: .semibold, design: .rounded))
                        .contentTransition(.numericText())
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    GrowthLabel(growth: growth)
                        .font(.title3.weight(.semibold))
                    caption
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
            chart
                .frame(height: 64)
        }
        .animation(.snappy, value: period)
    }

    @ViewBuilder
    private var caption: some View {
        if let hovered {
            Text("from \(format(hovered.start)): \((hovered.gained - hovered.lost).signed)")
        } else if let rate = growth.rate, growth.net != 0 {
            Text("\(rate.formatted(.percent.precision(.fractionLength(1)).sign(strategy: .always()))) in \(periodName)")
        } else {
            Text("in \(periodName)")
        }
    }

    private func format(_ date: Date) -> String {
        switch period {
        case .day: date.formatted(.dateTime.weekday().hour().minute())
        case .week, .month: date.formatted(.dateTime.weekday().day().month())
        case .year: date.formatted(.dateTime.day().month().year())
        }
    }

    private var periodName: String {
        switch period {
        case .day: String(localized: "24 hours")
        case .week: String(localized: "7 days")
        case .month: String(localized: "30 days")
        case .year: String(localized: "12 months")
        }
    }

    private var chart: some View {
        Chart(growth.buckets) { bucket in
            let x = Double(bucket.index)
            RectangleMark(
                xStart: .value("Start", x - 0.35), xEnd: .value("End", x + 0.35),
                yStart: .value("Base", 0), yEnd: .value("Gained", bucket.gained)
            )
            .foregroundStyle(Color.accentColor)
            .opacity(hovered == nil || hovered?.index == bucket.index ? 1 : 0.4)
            .cornerRadius(2)
            if bucket.lost > 0 {
                RectangleMark(
                    xStart: .value("Start", x - 0.35), xEnd: .value("End", x + 0.35),
                    yStart: .value("Base", 0), yEnd: .value("Lost", -bucket.lost)
                )
                .foregroundStyle(Color.red)
                .cornerRadius(2)
            }
        }
        .chartXScale(domain: -0.5...(Double(growth.buckets.count) - 0.5))
        .chartYScale(domain: yDomain)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(values: [0]) { _ in AxisGridLine() }
            AxisMarks(position: .trailing, values: [yDomain.upperBound]) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                AxisValueLabel()
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(.rect)
                    .onContinuousHover { phase in
                        guard case .active(let location) = phase, let plot = proxy.plotFrame,
                            let value: Double = proxy.value(atX: location.x - geometry[plot].minX)
                        else {
                            hovered = nil
                            return
                        }
                        let index = Int(value.rounded())
                        hovered = growth.buckets.indices.contains(index) ? growth.buckets[index] : nil
                    }
            }
        }
        .accessibilityLabel("Star growth over time")
    }

    private var yDomain: ClosedRange<Int> {
        let top = growth.buckets.map(\.gained).max() ?? 0
        let bottom = growth.buckets.map(\.lost).max() ?? 0
        return -bottom...max(top, 1)
    }
}

/// Net growth with a direction symbol, so the meaning never depends on color alone.
struct GrowthLabel: View {
    let growth: Growth

    var body: some View {
        HStack(spacing: 4) {
            if growth.net != 0 {
                Image(systemName: growth.net > 0 ? "arrow.up.right" : "arrow.down.right")
                    .imageScale(.small)
                    .foregroundStyle(growth.net > 0 ? .green : .red)
            }
            Text((growth.isPartial ? "≥ " : "") + growth.net.signed)
                .foregroundStyle(growth.net == 0 ? .tertiary : .primary)
        }
        .monospacedDigit()
        .help("Gained: \(growth.gained), lost: \(growth.lost)")
    }
}
