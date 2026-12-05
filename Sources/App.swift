import Charts
import ServiceManagement
import SwiftUI

@main
struct CPUBarApp: App {
    @State private var monitor = Monitor()

    var body: some Scene {
        MenuBarExtra {
            PanelView(monitor: monitor)
        } label: {
            Image(nsImage: monitor.statusImage)
        }
        .menuBarExtraStyle(.window)
    }
}

struct PanelView: View {
    @Bindable var monitor: Monitor
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var coreRowWidth: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(monitor.chipName).font(.headline)
                Spacer()
                Text(coreSummary).font(.caption).foregroundStyle(.secondary)
            }

            Divider()
            loadSection
            Divider()
            temperatureSection
            Divider()
            settings
        }
        .padding(16)
        .frame(width: 320)
    }

    private var coreSummary: String {
        let total = monitor.coreGroups.reduce(0) { $0 + $1.cores.count }
        let parts = monitor.coreGroups.map { "\($0.cores.count)\($0.kind.letter)" }
        return String(localized: "\(total) cores (\(parts.joined(separator: " + ")))")
    }

    // MARK: Load

    private var loadSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "CPU Load", value: percent(monitor.load.total), color: .accentColor)
            HistoryChart(values: monitor.loadHistory, domain: 0...100, color: .accentColor)
            Text("User \(percent(monitor.load.user)) · System \(percent(monitor.load.system))")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .bottom, spacing: CoreGroupView.groupSpacing) {
                ForEach(monitor.coreGroups, id: \.kind) { group in
                    CoreGroupView(
                        kind: group.kind,
                        values: group.cores.map { monitor.load.perCore[safe: $0] ?? 0 },
                        barWidth: coreBarWidth
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { coreRowWidth = $0 }
            .padding(.top, 2)
        }
    }

    /// Bar width that makes all core bars together span the full row.
    private var coreBarWidth: CGFloat {
        let groups = CGFloat(monitor.coreGroups.count)
        let bars = CGFloat(monitor.coreGroups.reduce(0) { $0 + $1.cores.count })
        guard bars > 0 else { return 0 }
        let gaps = CoreGroupView.groupSpacing * (groups - 1) + CoreGroupView.barSpacing * (bars - groups)
        return max(4, (coreRowWidth - gaps) / bars)
    }

    // MARK: Temperature

    private var temperatureSection: some View {
        let thermals = monitor.thermals
        let color = temperatureColor(thermals.cpuAverage)
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "CPU Temperature", value: celsius(thermals.cpuAverage), color: color)
            HistoryChart(values: monitor.temperatureHistory, domain: temperatureDomain, color: color)
            HStack(alignment: .top) {
                Metric(title: "Hottest", value: celsius(thermals.cpuMax))
                Spacer(minLength: 4)
                Metric(title: "SSD", value: celsius(thermals.ssd))
                Spacer(minLength: 4)
                Metric(title: "Battery", value: celsius(thermals.battery))
                Spacer(minLength: 4)
                Metric(title: "TVA0", value: celsius(thermals.tva0))
                Spacer(minLength: 4)
                Metric(title: "TAOL", value: celsius(thermals.taol))
            }
        }
    }

    private var temperatureDomain: ClosedRange<Double> {
        let values = monitor.temperatureHistory
        let low = ((values.min() ?? 40) - 5).rounded(.down)
        let high = ((values.max() ?? 60) + 5).rounded(.up)
        return low...max(high, low + 20)
    }

    // MARK: Settings

    private var settings: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Menu bar")
                Spacer()
                Picker("Show in menu bar", selection: $monitor.display) {
                    ForEach(BarDisplay.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            HStack {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .toggleStyle(.checkbox)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .font(.callout)
    }
}

// MARK: - Components

private struct SectionHeader: View {
    let title: LocalizedStringKey
    let value: String
    let color: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .textCase(.uppercase)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 24, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(color)
                .contentTransition(.numericText())
        }
    }
}

private struct HistoryChart: View {
    let values: [Double]
    let domain: ClosedRange<Double>
    let color: Color

    var body: some View {
        // Newest sample sits at the right edge; the chart fills in from there.
        let offset = Monitor.historyLength - values.count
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
        .chartXScale(domain: 0...(Monitor.historyLength - 1))
        .chartYScale(domain: domain)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(.quaternary)
                AxisValueLabel().font(.system(size: 9))
            }
        }
        .frame(height: 56)
    }
}

private struct CoreGroupView: View {
    static let groupSpacing: CGFloat = 14
    static let barSpacing: CGFloat = 3

    let kind: CoreKind
    let values: [Double]
    let barWidth: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .bottom, spacing: Self.barSpacing) {
                ForEach(values.indices, id: \.self) { index in
                    CoreBar(value: values[index], width: barWidth)
                }
            }
            Text(kind.title)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .help("\(kind.title) cores: \(values.map(percent).joined(separator: ", "))")
    }
}

private struct CoreBar: View {
    let value: Double
    let width: CGFloat

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 2).fill(.quaternary)
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.accentColor)
                .frame(height: max(2, 30 * value))
        }
        .frame(width: width, height: 30)
        .animation(.easeOut(duration: 0.4), value: value)
    }
}

private struct Metric: View {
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

private func celsius(_ value: Double?) -> String {
    value.map { "\(Int($0.rounded())) °C" } ?? "–"
}

private func temperatureColor(_ value: Double?) -> Color {
    guard let value else { return .secondary }
    switch value {
    case ..<60: return .green
    case ..<80: return .orange
    default: return .red
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
