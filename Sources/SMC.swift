import Foundation
import IOKit

/// Minimal read-only access to the System Management Controller (no root needed).
final class SMC {
    private static let handleYPCEvent: UInt32 = 2
    private static let readBytes: UInt8 = 5
    private static let readKeyInfo: UInt8 = 9

    private var connection: io_connect_t = 0

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
    }

    deinit {
        IOServiceClose(connection)
    }

    /// Reads a key holding a 32-bit float (`flt `), which is how Apple Silicon stores temperatures.
    func readFloat(_ key: String) -> Double? {
        var input = SMCKeyData()
        input.key = Self.fourCC(key)
        input.data8 = Self.readKeyInfo
        guard let info = call(input),
              info.keyInfo.dataType == Self.fourCC("flt "),
              info.keyInfo.dataSize == 4
        else { return nil }

        input.keyInfo.dataSize = info.keyInfo.dataSize
        input.data8 = Self.readBytes
        guard var output = call(input) else { return nil }
        return withUnsafeBytes(of: &output.bytes) { Double($0.load(as: Float32.self)) }
    }

    private func call(_ input: SMCKeyData) -> SMCKeyData? {
        var input = input
        var output = SMCKeyData()
        var size = MemoryLayout<SMCKeyData>.stride
        let status = IOConnectCallStructMethod(connection, Self.handleYPCEvent, &input, size, &output, &size)
        return status == KERN_SUCCESS && output.result == 0 ? output : nil
    }

    private static func fourCC(_ key: String) -> UInt32 {
        key.utf8.reduce(0) { $0 << 8 | UInt32($1) }
    }
}
