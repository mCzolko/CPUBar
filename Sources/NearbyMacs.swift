import dnssd
import Foundation
import Network
import Observation

/// Other Macs on the local network that run CPUBar with the same key.
///
/// Nothing touches the network until there is a key. With one, this Mac is always there for the
/// others to find, but looks for them and receives their readings only while the panel is open.
@MainActor
@Observable
final class NearbyMacs {
    struct Mac: Identifiable {
        let id: String
        var reading: Reading
    }

    /// Macs that proved to have the key and are sending readings.
    private(set) var macs: [Mac] = []
    private(set) var key: NearbyKey?
    /// The user turned off CPUBar's access to the local network.
    private(set) var isDenied = false

    /// What this Mac is called on the network. Random, so that it gives away nothing to strangers;
    /// the real name is a part of the encrypted readings.
    @ObservationIgnored private let serviceName = UUID().uuidString
    @ObservationIgnored private var server: NearbyServer?
    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var followers: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var isWatching = false

    private static let retryDelay: Duration = .seconds(3)

    init() {
        key = NearbyKey.load()
        startServer()
    }

    /// Starts sharing with Macs that have the given key; `nil` turns sharing off.
    func use(_ newKey: NearbyKey?) throws {
        if let newKey { try newKey.save() } else { try NearbyKey.delete() }
        stopBrowsing()
        server?.stop()
        server = nil
        key = newKey
        startServer()
        if isWatching { startBrowsing() }
    }

    func publish(_ reading: Reading) {
        server?.publish(reading)
    }

    func startWatching() {
        guard !isWatching else { return }
        isWatching = true
        startBrowsing()
    }

    func stopWatching() {
        isWatching = false
        stopBrowsing()
    }

    private func startServer() {
        guard let key else { return }
        server = NearbyServer(name: serviceName, key: key)
    }

    // MARK: Browsing

    private func startBrowsing() {
        guard let key else { return }
        let browser = NWBrowser(for: .bonjour(type: NearbyConnection.serviceType, domain: "local."), using: .tcp)
        self.browser = browser
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                guard let self, self.browser === browser else { return }
                if case .waiting(.dns(DNSServiceErrorType(kDNSServiceErr_PolicyDenied))) = state {
                    self.isDenied = true
                } else {
                    self.isDenied = false
                }
            }
        }
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated {
                guard let self, self.browser === browser else { return }
                self.follow(results.map(\.endpoint), key: key)
            }
        }
        browser.start(queue: .main)
    }

    private func stopBrowsing() {
        browser?.cancel()
        browser = nil
        followers.values.forEach { $0.cancel() }
        followers = [:]
        macs = []
        isDenied = false
    }

    private func follow(_ endpoints: [NWEndpoint], key: NearbyKey) {
        var found: [String: NWEndpoint] = [:]
        for endpoint in endpoints {
            if case .service(let name, _, _, _) = endpoint, name != serviceName { found[name] = endpoint }
        }
        for (id, task) in followers where found[id] == nil {
            task.cancel()
            followers[id] = nil
            macs.removeAll { $0.id == id }
        }
        for (id, endpoint) in found where followers[id] == nil {
            followers[id] = Task { [weak self] in
                while !Task.isCancelled {
                    for await reading in NearbyConnection.readings(from: endpoint, key: key) {
                        guard !Task.isCancelled else { return }
                        self?.update(id, reading)
                    }
                    guard !Task.isCancelled else { return }
                    self?.macs.removeAll { $0.id == id }
                    try? await Task.sleep(for: Self.retryDelay)
                }
            }
        }
    }

    private func update(_ id: String, _ reading: Reading) {
        if let index = macs.firstIndex(where: { $0.id == id }) {
            macs[index].reading = reading
        } else {
            macs.append(Mac(id: id, reading: reading))
            macs.sort { $0.reading.computerName.localizedStandardCompare($1.reading.computerName) == .orderedAscending }
        }
    }
}
