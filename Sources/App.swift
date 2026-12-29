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
    /// Which of the nearby Macs the panel shows; `nil` is this one.
    @State private var selectedMac: NearbyMacs.Mac.ID?
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var coreRowWidth: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !monitor.nearby.macs.isEmpty {
                macList
                Divider()
            }
            HStack(alignment: .firstTextBaseline) {
                Text(reading.chipName).font(.headline)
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
        .onAppear { monitor.nearby.startWatching() }
        .onDisappear { monitor.nearby.stopWatching() }
    }

    private var shownMac: NearbyMacs.Mac? {
        monitor.nearby.macs.first { $0.id == selectedMac }
    }

    private var reading: Reading {
        shownMac?.reading ?? monitor.reading
    }

    private var macList: some View {
        VStack(spacing: 2) {
            MacRow(name: String(localized: "This Mac"), reading: monitor.reading, isSelected: shownMac == nil) {
                selectedMac = nil
            }
            ForEach(monitor.nearby.macs) { mac in
                MacRow(name: mac.reading.computerName, reading: mac.reading, isSelected: mac.id == shownMac?.id) {
                    selectedMac = mac.id
                }
            }
        }
        .padding(.horizontal, -8) // the names line up with the rest of the panel
    }

    private var coreSummary: String {
        let total = reading.coreGroups.reduce(0) { $0 + $1.cores.count }
        let parts = reading.coreGroups.map { "\($0.cores.count)\($0.kind.letter)" }
        return String(localized: "\(total) cores (\(parts.joined(separator: " + ")))")
    }

    // MARK: Load

    private var loadSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "CPU Load", value: percent(reading.load.total), color: .accentColor)
            HistoryChart(values: reading.loadHistory, domain: 0...100, color: .accentColor)
                .frame(height: 56)
            Text("User \(percent(reading.load.user)) · System \(percent(reading.load.system))")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .bottom, spacing: CoreGroupView.groupSpacing) {
                ForEach(reading.coreGroups, id: \.kind) { group in
                    CoreGroupView(
                        kind: group.kind,
                        values: group.cores.map { reading.load.perCore[safe: $0] ?? 0 },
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
        let groups = CGFloat(reading.coreGroups.count)
        let bars = CGFloat(reading.coreGroups.reduce(0) { $0 + $1.cores.count })
        guard bars > 0 else { return 0 }
        let gaps = CoreGroupView.groupSpacing * (groups - 1) + CoreGroupView.barSpacing * (bars - groups)
        return max(4, (coreRowWidth - gaps) / bars)
    }

    // MARK: Temperature

    private var temperatureSection: some View {
        let thermals = reading.thermals
        let color = temperatureColor(thermals.cpuAverage)
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "CPU Temperature", value: celsius(thermals.cpuAverage), color: color)
            HistoryChart(values: reading.temperatureHistory, domain: temperatureDomain(reading.temperatureHistory), color: color)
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
            NearbySettings(nearby: monitor.nearby)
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

/// Sets up the key that lets Macs see each other's readings.
private struct NearbySettings: View {
    private enum Outcome { case copied, notAKey, failed }

    let nearby: NearbyMacs
    @State private var outcome: Outcome?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Other Macs")
                Spacer()
                if let key = nearby.key {
                    Button("Copy Key") { copy(key) }
                    Button("Turn Off") { use(nil) }
                } else {
                    Button("Create Key") {
                        let key = NearbyKey()
                        if use(key) { copy(key) }
                    }
                    PasteButton(payloadType: String.self) { texts in
                        guard let key = texts.lazy.compactMap(NearbyKey.init(text:)).first else {
                            outcome = .notAKey
                            return
                        }
                        use(key)
                    }
                }
            }
            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onDisappear { outcome = nil }
    }

    private var hint: LocalizedStringKey? {
        switch outcome {
        case .copied: "Key copied. Paste it in CPUBar on the other Mac."
        case .notAKey: "There's no CPUBar key in the clipboard."
        case .failed: "The key couldn't be saved."
        case nil:
            if nearby.key == nil {
                "Create a key and paste it in CPUBar on the other Mac."
            } else if nearby.isDenied {
                "Allow CPUBar in System Settings → Privacy & Security → Local Network."
            } else if nearby.macs.isEmpty {
                "No other Mac found on this network yet."
            } else {
                nil
            }
        }
    }

    private func copy(_ key: NearbyKey) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(key.text, forType: .string)
        outcome = .copied
    }

    @discardableResult
    private func use(_ key: NearbyKey?) -> Bool {
        do {
            try nearby.use(key)
            outcome = nil
            return true
        } catch {
            outcome = .failed
            return false
        }
    }
}

// MARK: - Components

private struct MacRow: View {
    let name: String
    let reading: Reading
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: 4) {
                Text(name)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(percent(reading.load.total))
                    .frame(width: 44, alignment: .trailing)
                Text(celsius(reading.thermals.cpuAverage))
                    .foregroundStyle(temperatureColor(reading.thermals.cpuAverage))
                    .frame(width: 48, alignment: .trailing)
            }
            .font(.callout.monospacedDigit())
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.quaternary.opacity(isSelected ? 1 : 0), in: .rect(cornerRadius: 6))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
