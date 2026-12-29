import Darwin
import Foundation
import IOKit

enum CoreKind: Int, CaseIterable, Codable {
    case superCore, performance, efficiency

    var title: String {
        switch self {
        case .superCore: String(localized: "Super")
        case .performance: String(localized: "Performance")
        case .efficiency: String(localized: "Efficiency")
        }
    }

    var letter: String {
        switch self {
        case .superCore: "S"
        case .performance: "P"
        case .efficiency: "E"
        }
    }
}

struct CPULoad: Codable {
    var total: Double = 0
    var user: Double = 0
    var system: Double = 0
    var perCore: [Double] = []
}

/// Samples CPU usage from per-core tick counters (deltas between two calls).
final class CPULoadSampler {
    private var previous: [[UInt32]] = []

    func sample() -> CPULoad? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride))
        }

        let states = Int(CPU_STATE_MAX)
        let current: [[UInt32]] = (0..<Int(cpuCount)).map { cpu in
            (0..<states).map { UInt32(bitPattern: info[cpu * states + $0]) }
        }
        defer { previous = current }
        guard previous.count == current.count else { return nil }

        var load = CPULoad()
        var sumUser: UInt64 = 0, sumSystem: UInt64 = 0, sumTotal: UInt64 = 0
        for (now, before) in zip(current, previous) {
            // Tick counters are 32-bit and may wrap, hence the wrapping subtraction.
            let d = zip(now, before).map { UInt64($0 &- $1) }
            let user = d[Int(CPU_STATE_USER)] + d[Int(CPU_STATE_NICE)]
            let system = d[Int(CPU_STATE_SYSTEM)]
            let total = user + system + d[Int(CPU_STATE_IDLE)]
            load.perCore.append(total == 0 ? 0 : Double(user + system) / Double(total))
            sumUser += user
            sumSystem += system
            sumTotal += total
        }
        if sumTotal > 0 {
            load.user = Double(sumUser) / Double(sumTotal)
            load.system = Double(sumSystem) / Double(sumTotal)
            load.total = load.user + load.system
        }
        return load
    }
}

enum CPUInfo {
    static var chipName: String {
        sysctlString("machdep.cpu.brand_string") ?? String(localized: "CPU")
    }

    /// Core kind for each logical CPU, read from the `cluster-type` of the cpu nodes in the IORegistry.
    static func coreKinds() -> [Int: CoreKind] {
        let levels = sysctlInt("hw.nperflevels") ?? 2
        var kinds: [Int: CoreKind] = [:]
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOPlatformDevice"), &iterator) == KERN_SUCCESS else {
            return kinds
        }
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard let typeData = property(entry, "cluster-type") as? Data,
                  let id = property(entry, "logical-cpu-id") as? Int,
                  let type = String(data: typeData, encoding: .ascii)?.trimmingCharacters(in: .controlCharacters)
            else { continue }
            switch type {
            case "E": kinds[id] = .efficiency
            case "M": kinds[id] = .performance
            case "P": kinds[id] = levels >= 3 ? .superCore : .performance
            default: break
            }
        }
        return kinds
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname(name, &value, &size, nil, 0) == 0 ? Int(value) : nil
    }
}
