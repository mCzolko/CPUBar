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
                .frame(height: 56)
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
            HistoryChart(values: monitor.temperatureHistory, domain: temperatureDomain(monitor.temperatureHistory), color: color)
                .frame(height: 56)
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
