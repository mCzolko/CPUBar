import Foundation

/// The latest readings and recent history, written by the app for the widget to show.
///
/// The widget is sandboxed and only refreshes when WidgetKit lets it, so instead of sampling
/// on its own it reads this file from the app group container the two share.
struct Snapshot: Codable {
    var date: Date
    var chipName: String
    var load: Double
    var user: Double
    var system: Double
    var temperature: Double?
    var hottest: Double?
    var ssd: Double?
    var battery: Double?
    var loadHistory: [Double]
    var temperatureHistory: [Double]

    static let appGroup = "4L3Y4WJU6R.cz.decosoft.cpubar"
    static let widgetKind = "CPUBar"

    private static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("snapshot.json")
    }

    static func read() -> Snapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    func write() throws {
        guard let url = Self.fileURL else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}
