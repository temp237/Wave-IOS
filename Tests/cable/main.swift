import Foundation
import Network

setbuf(stdout, nil)

let songSize = 8_000_000
let song = Data((0..<songSize).map { UInt8(truncatingIfNeeded: $0 &* 31) })

final class FakePC {
    let queue = DispatchQueue(label: "pc")
    let closesFirst: Bool
    var isOn = true

    init(closesFirst: Bool) {
        self.closesFirst = closesFirst
    }

    func plugIn() {
        for _ in 0..<8 { connect() }
    }

    func connect() {
        guard isOn else { return }
        let link = NWConnection(host: "127.0.0.1", port: 47812, using: .tcp)
        link.stateUpdateHandler = { state in
            switch state {
            case .waiting, .failed:
                link.cancel()
                self.queue.asyncAfter(deadline: .now() + 0.2) { self.connect() }
            default: break
            }
        }
        link.start(queue: queue)
        read(link, Data())
    }

    func read(_ link: NWConnection, _ earlier: Data) {
        link.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isDone, error in
            let request = earlier + (data ?? Data())
            if request.range(of: Data("\r\n\r\n".utf8)) != nil {
                self.answer(link, isPing: request.starts(with: Data("GET /ping".utf8)))
            } else if isDone || error != nil {
                link.cancel()
            } else {
                self.read(link, request)
            }
        }
    }

    func answer(_ link: NWConnection, isPing: Bool) {
        let body = isPing ? Data(#"{"app":"Wave"}"#.utf8) : song
        let head = Data("HTTP/1.1 200 OK\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8)
        link.send(content: head + body, contentContext: closesFirst ? .finalMessage : .defaultMessage, isComplete: closesFirst, completion: .contentProcessed { _ in })
        link.receive(minimumIncompleteLength: 1, maximumLength: 1024) { _, _, _, _ in
            link.cancel()
            self.connect()
        }
    }
}

func check(_ condition: Bool, _ name: String) {
    guard condition else {
        print("::error::Failed: \(name)")
        exit(1)
    }
    print("ok: \(name)")
}

func waitUntil(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<100 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(50))
    }
    return false
}

let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let server = WaveServer(host: "127.0.0.1", port: Int(CableBridge.localPort))
let bridge = CableBridge()
check(!bridge.isConnected, "no cable at first")

for closesFirst in [true, false] {
    bridge.restart()
    let pc = FakePC(closesFirst: closesFirst)
    pc.queue.async { pc.plugIn() }
    check(await waitUntil { bridge.isConnected }, "notices the cable, closesFirst=\(closesFirst)")
    check(await server.isWave(), "finds Wave through the cable")

    let count = 40
    let started = Date.now
    try await withThrowingTaskGroup(of: Void.self) { group in
        var next = 0
        func start() {
            guard next < count else { return }
            let file = folder.appending(path: "\(next)")
            next += 1
            group.addTask {
                do {
                    let size = try await server.download("/audio/a", to: file)
                    check(size == songSize, "file \(file.lastPathComponent) is \(size) of \(songSize) bytes")
                    check(try Data(contentsOf: file) == song, "file \(file.lastPathComponent) is undamaged")
                } catch {
                    check(false, "download \(file.lastPathComponent), closesFirst=\(closesFirst): \(error)")
                }
            }
        }
        for _ in 0..<WaveServer.parallelDownloads { start() }
        while try await group.next() != nil { start() }
    }
    let speed = Double(count * songSize) / 1_000_000 / Date.now.timeIntervalSince(started)
    print("::notice::Cable path with closesFirst=\(closesFirst): \(Int(speed)) MB/s")
    check(speed > 60, "the app's side of the cable is faster than USB 2")
    pc.queue.sync { pc.isOn = false }
}
bridge.restart()
check(await waitUntil { !bridge.isConnected }, "notices unplugging")
try? FileManager.default.removeItem(at: folder)
