import Foundation
import Network

/// Advertises this Mac on the local network and sends its readings to the Macs that connect.
@MainActor
final class NearbyServer {
    @MainActor
    private final class Subscriber {
        let connection: NWConnection
        var isReady = false
        var isSending = false

        init(_ connection: NWConnection) { self.connection = connection }
    }

    private static let handshakeTimeout: Duration = .seconds(10)
    private static let restartDelay: Duration = .seconds(5)

    private let name: String
    private let key: NearbyKey
    private var listener: NWListener?
    private var subscribers: [ObjectIdentifier: Subscriber] = [:]
    private var latest: Reading?
    private var isStopped = false

    init(name: String, key: NearbyKey) {
        self.name = name
        self.key = key
        listen()
    }

    func stop() {
        isStopped = true
        listener?.cancel()
        subscribers.values.forEach { $0.connection.cancel() }
        subscribers = [:]
    }

    func publish(_ reading: Reading) {
        latest = reading
        let ready = subscribers.values.filter(\.isReady)
        guard !ready.isEmpty, let message = try? NearbyConnection.message(reading) else { return }
        ready.forEach { send(message, to: $0) }
    }

    private func listen() {
        guard !isStopped else { return }
        guard let listener = try? NWListener(using: NearbyConnection.parameters(key: key)) else { return restart() }
        self.listener = listener
        listener.service = .init(name: name, type: NearbyConnection.serviceType, domain: "local.")
        listener.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                if case .failed = state { self?.restart() }
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated { self?.accept(connection) }
        }
        listener.start(queue: .main)
    }

    private func restart() {
        listener?.cancel()
        listener = nil
        Task { [weak self] in
            try? await Task.sleep(for: Self.restartDelay)
            self?.listen()
        }
    }

    private func accept(_ connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        let subscriber = Subscriber(connection)
        subscribers[id] = subscriber
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .ready: self?.welcome(subscriber)
                case .waiting, .failed: connection.cancel()
                case .cancelled: self?.subscribers[id] = nil
                default: break
                }
            }
        }
        connection.start(queue: .main)
        // Don't let someone without the key hold a connection open by never finishing the handshake.
        Task {
            try? await Task.sleep(for: Self.handshakeTimeout)
            if !subscriber.isReady { connection.cancel() }
        }
    }

    private func welcome(_ subscriber: Subscriber) {
        subscriber.isReady = true
        // Clients never send anything, so whatever this receives means the client is done.
        let connection = subscriber.connection
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { _, _, _, _ in connection.cancel() }
        if let latest, let message = try? NearbyConnection.message(latest) {
            send(message, to: subscriber)
        }
    }

    /// Skips the reading if the previous one is still on its way; the next one replaces it anyway.
    private func send(_ message: Data, to subscriber: Subscriber) {
        guard !subscriber.isSending else { return }
        subscriber.isSending = true
        subscriber.connection.send(content: message, completion: .contentProcessed { _ in
            MainActor.assumeIsolated { subscriber.isSending = false }
        })
    }
}
