import Foundation

struct WaveError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct WaveServer {
    let host: String
    var port = 47810

    private static let probe: URLSession = {
        let settings = URLSessionConfiguration.ephemeral
        settings.timeoutIntervalForRequest = 2
        settings.timeoutIntervalForResource = 3
        return URLSession(configuration: settings)
    }()

    private static let transfers: URLSession = {
        let settings = URLSessionConfiguration.ephemeral
        settings.httpMaximumConnectionsPerHost = Self.parallelDownloads
        settings.timeoutIntervalForRequest = 20
        return URLSession(configuration: settings)
    }()

    static let parallelDownloads = 8

    private struct Reply: Decodable {
        let app: String?
        let error: String?
    }

    private func request(_ path: String) throws -> URLRequest {
        var parts = URLComponents()
        parts.scheme = "http"
        parts.host = host
        parts.port = port
        parts.path = path
        guard let url = parts.url else { throw WaveError(message: "Couldn't reach your PC.") }
        return URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
    }

    private func check(_ response: URLResponse, _ body: Data?) throws {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status != 200 else { return }
        let reply = body.flatMap { try? JSONDecoder().decode(Reply.self, from: $0) }
        throw WaveError(message: reply?.error ?? "Your PC answered with error \(status).")
    }

    func isWave() async -> Bool {
        guard let request = try? request("/ping"), let (data, _) = try? await Self.probe.data(for: request) else { return false }
        return (try? JSONDecoder().decode(Reply.self, from: data))?.app == "Wave"
    }

    func library() async throws -> LibraryData {
        let (data, response) = try await URLSession.shared.data(for: request("/library"))
        try check(response, data)
        return try JSONDecoder().decode(LibraryData.self, from: data)
    }

    func download(_ path: String, to destination: URL) async throws -> Int {
        let (file, response) = try await Self.transfers.download(for: request(path))
        defer { try? FileManager.default.removeItem(at: file) }
        try check(response, nil)
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: file, to: destination)
        return size
    }
}
