import Foundation

struct Thermals: Codable {
    var cpuAverage: Double?
    var cpuMax: Double?
    var ssd: Double?
    var battery: Double?
    /// Undocumented SMC sensors that track the surroundings; TVA0 looks closest to room temperature.
    var tva0: Double?
    var taol: Double?
}

/// Reads Apple Silicon temperature sensors through the private IOHIDEventSystem API (no root needed).
final class ThermalReader {
    private static let temperatureEventType: Int64 = 15 // kIOHIDEventTypeTemperature
    private static let temperatureField: Int32 = 15 << 16

    // The services are only valid while their client is alive, so keep it around.
    private let client: AnyObject?
    private let services: [(name: String, service: AnyObject)]
    private let smc = SMC()

    init() {
        client = IOHIDEventSystemClientCreate(kCFAllocatorDefault)
        guard let client else {
            services = []
            return
        }
        // Usage page 0xff00 / usage 5 = AppleVendor temperature sensors.
        IOHIDEventSystemClientSetMatching(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        let list = (IOHIDEventSystemClientCopyServices(client) as? [AnyObject]) ?? []
        services = list.compactMap { service in
            guard let name = IOHIDServiceClientCopyProperty(service, "Product" as CFString) as? String else { return nil }
            return (name, service)
        }
    }

    func read() -> Thermals {
        var die: [Double] = [], ssd: [Double] = [], battery: [Double] = []
        for (name, service) in services {
            guard let event = IOHIDServiceClientCopyEvent(service, Self.temperatureEventType, 0, 0) else { continue }
            let value = IOHIDEventGetFloatValue(event, Self.temperatureField)
            // Some sensors report garbage (e.g. -9201 °C) when idle or unused.
            guard value > 0, value < 130 else { continue }
            if name.hasPrefix("PMU"), name.contains("tdie") {
                die.append(value)
            } else if name.hasPrefix("NAND") {
                ssd.append(value)
            } else if name.hasPrefix("gas gauge battery") {
                battery.append(value)
            }
        }
        return Thermals(
            cpuAverage: die.average,
            cpuMax: die.max(),
            ssd: ssd.max(),
            battery: battery.average,
            tva0: smc?.readFloat("TVA0"),
            taol: smc?.readFloat("TAOL")
        )
    }
}

extension Array where Element == Double {
    var average: Double? { isEmpty ? nil : reduce(0, +) / Double(count) }
}
