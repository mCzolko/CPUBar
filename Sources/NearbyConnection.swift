import Foundation
import Network
import Security

/// How two Macs talk: TLS keyed by the shared `NearbyKey`, carrying JSON readings, each preceded
/// by its length as a 32-bit big-endian integer. Readings only flow from the server to the client.
enum NearbyConnection {
    static let serviceType = "_cpubar._tcp"
    private static let headerLength = 4
    /// Far above a real reading (about 4 kB); just keeps a broken peer from making us buffer forever.
    private static let maxLength = 256 * 1024

    static func parameters(key: NearbyKey) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        sec_protocol_options_add_pre_shared_key(options, dispatchData(key.data), dispatchData(Data("cpubar".utf8)))
        // Network framework only does pre-shared keys in TLS 1.2 and needs the cipher suite spelled out.
        sec_protocol_options_append_tls_ciphersuite(options, tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)

        // Notice within about 10 s that the other Mac fell asleep or left the network.
        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = 5
        tcp.connectionDropTime = 10
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 4
        tcp.keepaliveInterval = 2
        tcp.keepaliveCount = 3
        return NWParameters(tls: tls, tcp: tcp)
    }

    private static func dispatchData(_ data: Data) -> dispatch_data_t {
        data.withUnsafeBytes { DispatchData(bytes: $0) } as dispatch_data_t
    }

    static func message(_ reading: Reading) throws -> Data {
        let body = try JSONEncoder().encode(reading)
        return withUnsafeBytes(of: UInt32(body.count).bigEndian) { Data($0) } + body
    }

    /// Connects to another Mac and yields its readings until the connection ends for any reason,
    /// including the other Mac having a different key.
    static func readings(from endpoint: NWEndpoint, key: NearbyKey) -> AsyncStream<Reading> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let connection = NWConnection(to: endpoint, using: parameters(key: key))

            @Sendable func receiveNext() {
                connection.receive(minimumIncompleteLength: headerLength, maximumLength: headerLength) { header, _, _, _ in
                    guard let header, header.count == headerLength else { return continuation.finish() }
                    let length = header.reduce(0) { $0 << 8 | Int($1) }
                    guard 1...maxLength ~= length else { return continuation.finish() }
                    connection.receive(minimumIncompleteLength: length, maximumLength: length) { body, _, _, _ in
                        guard let body, body.count == length,
                              let reading = try? JSONDecoder().decode(Reading.self, from: body)
                        else { return continuation.finish() }
                        continuation.yield(reading)
                        receiveNext()
                    }
                }
            }

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: receiveNext()
                // Waiting means the attempt failed and would be retried on a network change; the caller retries instead.
                case .waiting, .failed, .cancelled: continuation.finish()
                default: break
                }
            }
            continuation.onTermination = { _ in connection.cancel() }
            connection.start(queue: DispatchQueue(label: "cz.decosoft.cpubar.nearby"))
        }
    }
}
