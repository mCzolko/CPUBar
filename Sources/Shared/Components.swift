import Charts
import SwiftUI

// Views and formatting shared by the menu bar panel and the widget.

struct SectionHeader: View {
    let title: LocalizedStringKey
    let value: String
    let color: Color
    var valueSize: CGFloat = 24

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .textCase(.uppercase)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: valueSize, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(color)
                .contentTransition(.numericText())
        }
    }
}

struct HistoryChart: View {
    /// Number of samples the chart has room for; 3 minutes at the 2 s sampling interval.
    nonisolated static let length = 90

    let values: [Double]
    let domain: ClosedRange<Double>
    let color: Color
    var showsAxis = true

    var body: some View {
        // Newest sample sits at the right edge; the chart fills in from there.
        let offset = Self.length - values.count
        Chart(Array(values.enumerated()), id: \.offset) { index, value in
            AreaMark(
                x: .value("Time", offset + index),
                yStart: .value("Min", domain.lowerBound),
                yEnd: .value("Value", value)
            )
            .foregroundStyle(color.opacity(0.18))
            .interpolationMethod(.monotone)
            LineMark(x: .value("Time", offset + index), y: .value("Value", value))
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 1.5))
                .interpolationMethod(.monotone)
        }
        .chartXScale(domain: 0...(Self.length - 1))
        .chartYScale(domain: domain)
        .chartXAxis(.hidden)
        .chartYAxis {
            if showsAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(.quaternary)
                    AxisValueLabel().font(.system(size: 9))
                }
            }
        }
    }
}

struct Metric: View {
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout.monospacedDigit())
        }
    }
}

// MARK: - Formatting

/// "39%" in English, "39 %" in Czech.
func percent(_ fraction: Double) -> String {
    String(localized: "\(Int((fraction * 100).rounded()))%")
}

func celsius(_ value: Double?) -> String {
    value.map { "\(Int($0.rounded())) °C" } ?? "–"
}

func temperatureColor(_ value: Double?) -> Color {
    guard let value else { return .secondary }
    switch value {
    case ..<60: return .green
    case ..<80: return .orange
    default: return .red
    }
}

/// Y range for a temperature chart: the samples plus some headroom, at least 20 °C tall.
func temperatureDomain(_ values: [Double]) -> ClosedRange<Double> {
    let low = ((values.min() ?? 40) - 5).rounded(.down)
    let high = ((values.max() ?? 60) + 5).rounded(.up)
    return low...max(high, low + 20)
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
