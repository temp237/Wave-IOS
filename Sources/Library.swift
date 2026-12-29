import SwiftUI

@MainActor
final class Library: ObservableObject {
    private struct Request {
        let key: String
        let ids: [String]
    }

    private struct Job: Sendable {
        let path: String
        let destination: URL
        let track: Track?
    }

    @Published private(set) var data = LibraryData()
    @Published private(set) var downloaded: [String: String] = [:]
    @Published private(set) var connection: Connection?
    @Published private(set) var isRefreshing = false
    @Published private(set) var speed = 0.0
    @Published private var requests: [Request] = []
    @Published var problem: String?

    var looksOften = false

    private let cable = CableBridge()
    private var byId: [String: Track] = [:]
    private var lastScan = Date.distantPast
    private let folder: URL
    private let images = NSCache<NSString, UIImage>()

    init() {
        var folder = URL.applicationSupportDirectory.appending(path: "Wave", directoryHint: .isDirectory)
        for name in ["audio", "covers"] {
            try? FileManager.default.createDirectory(at: folder.appending(path: name), withIntermediateDirectories: true)
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        self.folder = folder

        if let saved: LibraryData = load("library.json") { show(saved) }
        downloaded = load("downloaded.json") ?? [:]
    }

    var tracks: [Track] { data.tracks.filter { downloaded[$0.id] != nil } }
    var playlists: [Playlist] { data.playlists }
    var isDownloading: Bool { !requests.isEmpty }

    func track(_ id: String) -> Track? { byId[id] }

    func playable(_ ids: [String]) -> [Track] {
        ids.compactMap { downloaded[$0] == nil ? nil : byId[$0] }
    }

    func missing(_ ids: [String]) -> [Track] {
        Track.missing(ids, from: byId, downloaded: downloaded)
    }

    func isRequested(_ key: String) -> Bool {
        requests.contains { $0.key == key }
    }

    func audioURL(_ track: Track) -> URL {
        folder.appending(path: "audio/\(track.id).\(track.ext)")
    }

    private func coverURL(_ key: String) -> URL {
        folder.appending(path: "covers/\(key).jpg")
    }

    func cover(_ track: Track?) -> UIImage? {
        guard let key = track?.cover, !key.isEmpty else { return nil }
        if let image = images.object(forKey: key as NSString) { return image }
        guard let image = UIImage(contentsOfFile: coverURL(key).path) else { return nil }
        images.setObject(image, forKey: key as NSString)
        return image
    }

    func appBecameActive() {
        lastScan = .distantPast
        if !isDownloading { cable.restart() }
    }

    func watchConnection() async {
        while !Task.isCancelled {
            if !isDownloading, !isRefreshing, UIApplication.shared.applicationState == .active {
                let scans = looksOften || Date.now.timeIntervalSince(lastScan) > 60
                if scans { lastScan = .now }
                let host = UserDefaults.standard.string(forKey: "host") ?? ""
                let found = await ServerFinder.find(cable: cable, lastHost: host, scans: scans)
                if !isDownloading, connection != found {
                    let isNew = connection == nil
                    connection = found
                    if case .wifi(let host) = found { UserDefaults.standard.set(host, forKey: "host") }
                    if isNew { await refresh() }
                }
            }
            try? await Task.sleep(for: .seconds(3))
        }
    }

    func refresh() async {
        guard !isRefreshing, !isDownloading, let connection else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            var remote = try await connection.server.library()
            remote.tracks.removeAll { !$0.isSafe }
            if remote.tracks.isEmpty && !data.tracks.isEmpty {
                throw WaveError(message: "Your PC sent an empty library, so nothing was changed here.")
            }
            removeOutdated(comparedTo: remote)
            show(remote)
            try save(remote, "library.json")
        } catch {
            problem = "Couldn't load your playlists. \(error.localizedDescription)"
        }
    }

    func download(_ ids: [String], key: String) {
        guard connection != nil, !isRefreshing, !isRequested(key) else { return }
        let isIdle = requests.isEmpty
        requests.append(Request(key: key, ids: ids))
        if isIdle { Task { await runRequests() } }
    }

    private func bestServer() -> WaveServer? {
        var best = connection
        if cable.isConnected {
            best = .cable
        } else if connection == .cable {
            best = UserDefaults.standard.string(forKey: "host").map { .wifi($0) }
        }
        if connection != best { connection = best }
        return best?.server
    }

    private func runRequests() async {
        UIApplication.shared.isIdleTimerDisabled = true
        defer {
            UIApplication.shared.isIdleTimerDisabled = false
            speed = 0
        }
        var failed = 0
        while let request = requests.first {
            let result = await copy(missing(request.ids))
            failed += result.failed
            do {
                try save(downloaded, "downloaded.json")
            } catch {
                problem = "Couldn't save your downloads. \(error.localizedDescription)"
            }
            if result.lostConnection {
                self.connection = nil
                requests = []
                problem = "Lost the connection to your PC. Tap download again to carry on where it stopped."
                return
            }
            requests.removeFirst()
        }
        requests = []
        if failed > 0 {
            problem = "\(failed) \(failed == 1 ? "song" : "songs") couldn't be downloaded. Tap download again to retry."
        }
    }

    private func copy(_ tracks: [Track]) async -> (failed: Int, lostConnection: Bool) {
        let covers = Set(tracks.map(\.cover)).filter {
            !$0.isEmpty && !FileManager.default.fileExists(atPath: coverURL($0).path)
        }
        var jobs = covers.map { Job(path: "/cover/\($0)", destination: coverURL($0), track: nil) }
        jobs += tracks.map { Job(path: "/audio/\($0.id)", destination: audioURL($0), track: $0) }

        var remaining = jobs.makeIterator()
        var failed = 0
        var failedInARow = 0
        let started = Date.now
        var recent: [(at: Date, bytes: Int)] = []
        await withTaskGroup(of: (Track?, Int?).self) { group in
            func start() {
                guard failedInARow < WaveServer.parallelDownloads, let job = remaining.next() else { return }
                group.addTask { [self] in
                    for _ in 0..<2 {
                        guard let server = await bestServer() else { break }
                        if let bytes = try? await server.download(job.path, to: job.destination) { return (job.track, bytes) }
                    }
                    return (job.track, nil)
                }
            }
            for _ in 0..<WaveServer.parallelDownloads { start() }
            while let (track, bytes) = await group.next() {
                let isDone = bytes != nil
                let now = Date.now
                recent.append((now, bytes ?? 0))
                recent.removeAll { now.timeIntervalSince($0.at) > 5 }
                speed = Double(recent.reduce(0) { $0 + $1.bytes }) / min(5, max(0.5, now.timeIntervalSince(started)))
                failedInARow = isDone ? 0 : failedInARow + 1
                if let track {
                    if isDone {
                        downloaded[track.id] = track.rev
                        if downloaded.count % 20 == 0 { try? save(downloaded, "downloaded.json") }
                    } else {
                        failed += 1
                    }
                }
                start()
            }
        }
        guard failedInARow > 0 else { return (failed, false) }
        guard let server = bestServer() else { return (failed, true) }
        return (failed, !(await server.isWave()))
    }

    private func removeOutdated(comparedTo remote: LibraryData) {
        let kept = Dictionary(remote.tracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for old in data.tracks where kept[old.id]?.ext != old.ext {
            try? FileManager.default.removeItem(at: audioURL(old))
            downloaded[old.id] = nil
        }
        let covers = Set(remote.tracks.map(\.cover))
        for key in Set(data.tracks.map(\.cover)).subtracting(covers) where !key.isEmpty {
            try? FileManager.default.removeItem(at: coverURL(key))
        }
        try? save(downloaded, "downloaded.json")
    }

    private func show(_ new: LibraryData) {
        data = new
        byId = Dictionary(new.tracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private func load<T: Decodable>(_ name: String) -> T? {
        guard let bytes = try? Data(contentsOf: folder.appending(path: name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: bytes)
    }

    private func save<T: Encodable>(_ value: T, _ name: String) throws {
        try JSONEncoder().encode(value).write(to: folder.appending(path: name), options: .atomic)
    }
}
