import Foundation

enum Connection: Equatable {
    case cable
    case wifi(String)

    var server: WaveServer {
        switch self {
        case .cable: WaveServer(host: "127.0.0.1", port: Int(CableBridge.localPort))
        case .wifi(let host): WaveServer(host: host)
        }
    }

    var label: String {
        switch self {
        case .cable: "Connected by cable"
        case .wifi: "Connected over Wi-Fi"
        }
    }
}

enum ServerFinder {
    static func find(cable: CableBridge, lastHost: String, scans: Bool) async -> Connection? {
        if cable.isConnected, await Connection.cable.server.isWave() { return .cable }
        if !lastHost.isEmpty, await WaveServer(host: lastHost).isWave() { return .wifi(lastHost) }
        guard scans else { return nil }
        return await scan(hosts: wifiAddress().map { Subnet.hosts(address: $0.address, mask: $0.mask) } ?? [])
    }

    private static func scan(hosts: [String]) async -> Connection? {
        await withTaskGroup(of: String?.self) { group in
            var remaining = hosts.makeIterator()
            func start() {
                guard let host = remaining.next() else { return }
                group.addTask { await WaveServer(host: host).isWave() ? host : nil }
            }
            for _ in 0..<64 { start() }
            while let result = await group.next() {
                if let host = result {
                    group.cancelAll()
                    return .wifi(host)
                }
                if Task.isCancelled { return nil }
                start()
            }
            return nil
        }
    }

    private static func wifiAddress() -> (address: UInt32, mask: UInt32)? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return nil }
        defer { freeifaddrs(first) }
        var next = first
        while let item = next?.pointee {
            next = item.ifa_next
            guard String(cString: item.ifa_name) == "en0",
                  let address = item.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  let mask = item.ifa_netmask else { continue }
            return (ipv4(address), ipv4(mask))
        }
        return nil
    }

    private static func ipv4(_ address: UnsafeMutablePointer<sockaddr>) -> UInt32 {
        address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
    }
}
