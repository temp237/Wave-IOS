import Foundation
import Network

final class CableBridge {
    static let localPort: UInt16 = 47811
    private static let cablePort: UInt16 = 47812

    private final class Link {
        let cable: NWConnection
        var local: NWConnection?

        init(_ cable: NWConnection) {
            self.cable = cable
        }
    }

    private let queue = DispatchQueue(label: "app.wave.phone.cable")
    private var listeners: [NWListener] = []
    private var links: [Link] = []
    private var waiting: [NWConnection] = []

    var isConnected: Bool {
        queue.sync { !links.isEmpty }
    }

    func restart() {
        queue.async { [self] in
            listeners.forEach { $0.cancel() }
            links.forEach(close)
            waiting.forEach { $0.cancel() }
            waiting = []
            listeners = [
                listen(on: Self.cablePort) { [weak self] in self?.acceptCable($0) },
                listen(on: Self.localPort) { [weak self] in self?.acceptLocal($0) },
            ].compactMap { $0 }
        }
    }

    private func listen(on port: UInt16, accept: @escaping (NWConnection) -> Void) -> NWListener? {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
        guard let listener = try? NWListener(using: parameters) else { return nil }
        listener.newConnectionHandler = accept
        listener.stateUpdateHandler = { state in
            if case .failed(let error) = state { print("::warning::Listener \(port) failed: \(error)") }
        }
        listener.start(queue: queue)
        return listener
    }

    private func acceptCable(_ connection: NWConnection) {
        let link = Link(connection)
        links.append(link)
        connection.stateUpdateHandler = { [weak self, weak link] state in
            if case .failed = state, let link { self?.close(link) }
        }
        connection.start(queue: queue)
        readCable(link)
        match()
    }

    private func acceptLocal(_ connection: NWConnection) {
        connection.start(queue: queue)
        waiting.append(connection)
        match()
    }

    private func match() {
        while let local = waiting.first, let link = links.first(where: { $0.local == nil }) {
            waiting.removeFirst()
            link.local = local
            local.stateUpdateHandler = { [weak self, weak link] state in
                if case .failed = state, let link { self?.close(link) }
            }
            readLocal(link)
        }
    }

    private func readCable(_ link: Link) {
        link.cable.receive(minimumIncompleteLength: 1, maximumLength: 1024 * 1024) { [weak self] data, _, isDone, error in
            guard let self else { return }
            guard let local = link.local, error == nil else {
                close(link)
                return
            }
            local.send(content: data, contentContext: isDone ? .finalMessage : .defaultMessage, isComplete: isDone, completion: .contentProcessed { error in
                if isDone || error != nil {
                    self.close(link)
                } else {
                    self.readCable(link)
                }
            })
        }
    }

    private func readLocal(_ link: Link) {
        link.local?.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isDone, error in
            guard let self else { return }
            guard !isDone, error == nil else {
                close(link)
                return
            }
            link.cable.send(content: data, completion: .contentProcessed { error in
                if error == nil {
                    self.readLocal(link)
                } else {
                    self.close(link)
                }
            })
        }
    }

    private func close(_ link: Link) {
        link.cable.cancel()
        link.local?.cancel()
        links.removeAll { $0 === link }
    }
}
