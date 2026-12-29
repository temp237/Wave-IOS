import SwiftUI

@MainActor
final class Library: ObservableObject {
    struct Progress {
        var done = 0
        var total = 0
    }

    @Published private(set) var data = LibraryData()
    @Published private(set) var downloaded: [String: String] = [:]
    @Published private(set) var progress: Progress?
    @Published private(set) var message = ""
    @Published private(set) var connection: Connection?

    private let cable = CableBridge()

    private var byId: [String: Track] = [:]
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

    func track(_ id: String) -> Track? { byId[id] }

    func playable(_ ids: [String]) -> [Track] {
        ids.compactMap { downloaded[$0] == nil ? nil : byId[$0] }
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
        if progress == nil { cable.restart() }
    }

    func watchConnection() async {
        while !Task.isCancelled {
            if progress == nil {
                let found = await ServerFinder.find(cable: cable, lastHost: UserDefaults.standard.string(forKey: "host") ?? "")
                if Task.isCancelled { return }
                if progress == nil, connection != found { connection = found }
                if case .wifi(let host) = found { UserDefaults.standard.set(host, forKey: "host") }
            }
            try? await Task.sleep(for: .seconds(3))
        }
    }

    func sync() async {
        guard progress == nil, let connection else { return }
        progress = Progress()
        message = "Reading your PC's library…"
        UIApplication.shared.isIdleTimerDisabled = true
        defer {
            progress = nil
            UIApplication.shared.isIdleTimerDisabled = false
        }
        do {
            let server = connection.server
            var remote = try await server.library()
            remote.tracks.removeAll { !$0.isSafe }
            if remote.tracks.isEmpty && !data.tracks.isEmpty {
                throw WaveError(message: "Your PC sent an empty library, so nothing was changed here.")
            }
            removeOutdated(comparedTo: remote)
            show(remote)
            try save(remote, "library.json")
            let failed = await download(from: server)
            try save(downloaded, "downloaded.json")
            UserDefaults.standard.set(true, forKey: "synced")
            message = failed == 0 ? "Up to date" : "\(failed) \(failed == 1 ? "file" : "files") couldn't be copied. Sync again to retry."
        } catch {
            message = error.localizedDescription
        }
    }

    private func download(from server: WaveServer) async -> Int {
        let audio = data.tracks.filter { !$0.rev.isEmpty && downloaded[$0.id] != $0.rev }
        let covers = Set(data.tracks.map(\.cover)).filter {
            !$0.isEmpty && !FileManager.default.fileExists(atPath: coverURL($0).path)
        }
        var jobs = covers.map { (path: "/cover/\($0)", to: coverURL($0), track: Track?.none) }
        jobs += audio.map { (path: "/audio/\($0.id)", to: audioURL($0), track: Optional($0)) }
        progress = Progress(done: 0, total: jobs.count)
        message = "Copying your music…"

        var failed = 0
        var next = 0
        await withTaskGroup(of: (Track?, Bool).self) { group in
            func start() {
                guard next < jobs.count else { return }
                let job = jobs[next]
                next += 1
                group.addTask {
                    do {
                        try await server.download(job.path, to: job.to)
                        return (job.track, true)
                    } catch {
                        return (job.track, false)
                    }
                }
            }
            for _ in 0..<3 { start() }
            while let (track, ok) = await group.next() {
                if !ok {
                    failed += 1
                } else if let track {
                    downloaded[track.id] = track.rev
                }
                progress?.done += 1
                if (progress?.done ?? 0) % 20 == 0 { try? save(downloaded, "downloaded.json") }
                start()
            }
        }
        objectWillChange.send()
        return failed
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
