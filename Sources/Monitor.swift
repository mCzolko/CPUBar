import AppKit
import Observation
import SwiftUI
import SystemConfiguration

enum BarDisplay: String, CaseIterable, Identifiable {
    case both, load, temperature
    var id: Self { self }

    var title: String {
        switch self {
        case .both: String(localized: "Both")
        case .load: String(localized: "Load")
        case .temperature: String(localized: "Temp")
        }
    }
}

@MainActor
@Observable
final class Monitor {
    static let interval: Duration = .seconds(2)
    static let historyLength = HistoryChart.length

    private(set) var load = CPULoad()
    private(set) var thermals = Thermals()
    private(set) var loadHistory: [Double] = []
    private(set) var temperatureHistory: [Double] = []
    private(set) var statusImage = NSImage()

    let nearby = NearbyMacs()

    @ObservationIgnored private let computerName = SCDynamicStoreCopyComputerName(nil, nil) as String? ?? "Mac"
    @ObservationIgnored private let chipName = CPUInfo.chipName
    @ObservationIgnored private let coreGroups: [Reading.CoreGroup]

    var display: BarDisplay {
        didSet {
            UserDefaults.standard.set(display.rawValue, forKey: "display")
            renderStatusImage()
        }
    }

    @ObservationIgnored private let sampler = CPULoadSampler()
    @ObservationIgnored private let thermalReader = ThermalReader()
    @ObservationIgnored private let widgetFeed = WidgetFeed()

    init() {
        display = UserDefaults.standard.string(forKey: "display").flatMap(BarDisplay.init) ?? .both
        let kinds = CPUInfo.coreKinds()
        coreGroups = CoreKind.allCases.compactMap { kind in
            let cores = kinds.filter { $0.value == kind }.keys.sorted()
            return cores.isEmpty ? nil : Reading.CoreGroup(kind: kind, cores: cores)
        }
        _ = sampler.sample() // prime the tick counters
        renderStatusImage()
        Task { [weak self] in
            while let self {
                self.update()
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    private func update() {
        if let load = sampler.sample() {
            self.load = load
            loadHistory.appendBounded(load.total * 100, limit: Self.historyLength)
        }
        thermals = thermalReader.read()
        if let temperature = thermals.cpuAverage {
            temperatureHistory.appendBounded(temperature, limit: Self.historyLength)
        }
        renderStatusImage()
        widgetFeed.publish(snapshot)
        nearby.publish(reading)
    }

    var reading: Reading {
        Reading(
            computerName: computerName,
            chipName: chipName,
            coreGroups: coreGroups,
            load: load,
            thermals: thermals,
            loadHistory: loadHistory,
            temperatureHistory: temperatureHistory
        )
    }

    private var snapshot: Snapshot {
        Snapshot(
            date: .now,
            chipName: chipName,
            load: load.total,
            user: load.user,
            system: load.system,
            temperature: thermals.cpuAverage,
            hottest: thermals.cpuMax,
            ssd: thermals.ssd,
            battery: thermals.battery,
            loadHistory: loadHistory,
            temperatureHistory: temperatureHistory
        )
    }

    private func renderStatusImage() {
        let renderer = ImageRenderer(content: StatusLabel(
            load: load.total,
            temperature: thermals.cpuAverage,
            display: display
        ))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        guard let image = renderer.nsImage else { return }
        image.isTemplate = true
        statusImage = image
    }
}

/// The text drawn in the menu bar. Rendered to a template image so its width never jitters.
private struct StatusLabel: View {
    let load: Double
    let temperature: Double?
    let display: BarDisplay

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "cpu")
                .font(.system(size: 13))
            if display != .temperature {
                Text(percent(load))
                    .frame(width: 36, alignment: .trailing)
            }
            if display != .load {
                Text(temperature.map { "\(Int($0.rounded())) °C" } ?? "– °C")
                    .frame(width: 38, alignment: .trailing)
            }
        }
        .font(.system(size: 12, weight: .medium).monospacedDigit())
        .foregroundStyle(.black)
        .frame(height: 18)
    }
}

extension Array {
    mutating func appendBounded(_ element: Element, limit: Int) {
        append(element)
        if count > limit { removeFirst(count - limit) }
    }
}
