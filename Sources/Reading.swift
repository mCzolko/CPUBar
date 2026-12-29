import Foundation

/// Everything the panel shows about one Mac: this one, or another one nearby that sent it over.
struct Reading: Codable, Sendable {
    /// Logical CPU indices of one core kind.
    struct CoreGroup: Codable, Sendable {
        var kind: CoreKind
        var cores: [Int]
    }

    var computerName: String
    var chipName: String
    /// Fastest cores first.
    var coreGroups: [CoreGroup]
    var load: CPULoad
    var thermals: Thermals
    var loadHistory: [Double]
    var temperatureHistory: [Double]
}
