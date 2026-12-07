import SwiftUI
import WidgetKit

@main
struct CPUBarWidgets: WidgetBundle {
    var body: some Widget {
        CPUBarWidget()
    }
}

struct CPUBarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Snapshot.widgetKind, provider: Provider()) { entry in
            WidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("CPUBar")
        .description("CPU load and temperature.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Timeline

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot?

    /// The app sends a new snapshot every few seconds; an older one means it isn't running.
    var isStale: Bool {
        snapshot.map { date.timeIntervalSince($0.date) >= Provider.staleAfter } ?? false
    }
}

struct Provider: TimelineProvider {
    static let staleAfter: TimeInterval = 60

    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        let snapshot = Snapshot.read() ?? (context.isPreview ? .preview : nil)
        completion(Entry(date: .now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // The app reloads the timeline whenever it writes a new snapshot, so there is nothing
        // to schedule, except flipping to the stale look if those reloads stop coming.
        let snapshot = Snapshot.read()
        var entries = [Entry(date: .now, snapshot: snapshot)]
        if let snapshot {
            let staleDate = snapshot.date.addingTimeInterval(Self.staleAfter)
            if staleDate > .now { entries.append(Entry(date: staleDate, snapshot: snapshot)) }
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}

// MARK: - Views

struct WidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let snapshot = entry.snapshot {
            VStack(alignment: .leading, spacing: 0) {
                switch family {
                case .systemSmall: SmallView(snapshot: snapshot)
                case .systemMedium: MediumView(snapshot: snapshot)
                default: LargeView(snapshot: snapshot)
                }
                if entry.isStale {
                    Text("Updated \(Text(snapshot.date, style: .relative)) ago")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.top, 6)
                }
            }
            .opacity(entry.isStale ? 0.6 : 1)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "cpu").font(.title)
                Text("Open CPUBar to see CPU load and temperature.")
                    .font(.caption)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.secondary)
        }
    }
}

private struct SmallView: View {
    let snapshot: Snapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LoadSection(snapshot: snapshot, title: "Load", valueSize: 20, showsAxis: false)
            TemperatureSection(snapshot: snapshot, title: "Temp", valueSize: 20, showsAxis: false)
        }
    }
}

private struct MediumView: View {
    let snapshot: Snapshot

    var body: some View {
        HStack(spacing: 16) {
            LoadSection(snapshot: snapshot, title: "Load", valueSize: 22, showsAxis: true)
            TemperatureSection(snapshot: snapshot, title: "Temp", valueSize: 22, showsAxis: true)
        }
    }
}

private struct LargeView: View {
    let snapshot: Snapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(snapshot.chipName).font(.headline)
            Divider()
            LoadSection(snapshot: snapshot, title: "CPU Load", valueSize: 24, showsAxis: true)
            Text("User \(percent(snapshot.user)) · System \(percent(snapshot.system))")
                .font(.caption)
                .foregroundStyle(.secondary)
            Divider()
            TemperatureSection(snapshot: snapshot, title: "CPU Temperature", valueSize: 24, showsAxis: true)
            HStack(alignment: .top) {
                Metric(title: "Hottest", value: celsius(snapshot.hottest))
                Spacer(minLength: 4)
                Metric(title: "SSD", value: celsius(snapshot.ssd))
                Spacer(minLength: 4)
                Metric(title: "Battery", value: celsius(snapshot.battery))
            }
        }
    }
}

private struct LoadSection: View {
    let snapshot: Snapshot
    let title: LocalizedStringKey
    let valueSize: CGFloat
    let showsAxis: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeader(title: title, value: percent(snapshot.load), color: .accentColor, valueSize: valueSize)
            HistoryChart(values: snapshot.loadHistory, domain: 0...100, color: .accentColor, showsAxis: showsAxis)
        }
    }
}

private struct TemperatureSection: View {
    let snapshot: Snapshot
    let title: LocalizedStringKey
    let valueSize: CGFloat
    let showsAxis: Bool

    var body: some View {
        let color = temperatureColor(snapshot.temperature)
        VStack(alignment: .leading, spacing: 4) {
            SectionHeader(title: title, value: celsius(snapshot.temperature), color: color, valueSize: valueSize)
            HistoryChart(
                values: snapshot.temperatureHistory,
                domain: temperatureDomain(snapshot.temperatureHistory),
                color: color,
                showsAxis: showsAxis
            )
        }
    }
}

// MARK: - Preview data

extension Snapshot {
    /// Plausible numbers for the widget gallery and placeholders.
    static var preview: Snapshot {
        let load: [Double] = (0..<HistoryChart.length).map { index in
            let x = Double(index)
            return 25 + 15 * sin(x / 9) + 8 * sin(x / 2.3)
        }
        let temperature: [Double] = load.map { 45 + $0 * 0.3 }
        return Snapshot(
            date: .now,
            chipName: "Apple M4 Pro",
            load: load.last! / 100,
            user: load.last! / 100 * 0.7,
            system: load.last! / 100 * 0.3,
            temperature: temperature.last,
            hottest: temperature.last.map { $0 + 6 },
            ssd: 41,
            battery: 32,
            loadHistory: load,
            temperatureHistory: temperature
        )
    }
}
