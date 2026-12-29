import Foundation

struct WaveError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct WaveServer {
    let host: String
    var token = ""

    private struct Reply: Decodable {
        let token: String?
        let error: String?
    }

    private func request(_ path: String) throws -> URLRequest {
        var parts = URLComponents()
        parts.scheme = "http"
        parts.host = host
        parts.port = 47810
        parts.path = path
        guard !host.isEmpty, let url = parts.url else { throw WaveError(message: "That address doesn't look right.") }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        if !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return request
    }

    private func check(_ response: URLResponse, _ body: Data?) throws {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status != 200 else { return }
        if status == 401 { throw WaveError(message: "This iPhone isn't paired any more. Pair it again.") }
        let reply = body.flatMap { try? JSONDecoder().decode(Reply.self, from: $0) }
        throw WaveError(message: reply?.error ?? "Your PC answered with error \(status).")
    }

    func pair(code: String) async throws -> String {
        var request = try request("/pair")
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.httpBody = try JSONEncoder().encode(["code": code])
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response, data)
        guard let token = try JSONDecoder().decode(Reply.self, from: data).token else {
            throw WaveError(message: "Your PC didn't send a pairing key.")
        }
        return token
    }

    func library() async throws -> LibraryData {
        let (data, response) = try await URLSession.shared.data(for: request("/library"))
        try check(response, data)
        return try JSONDecoder().decode(LibraryData.self, from: data)
    }

    func download(_ path: String, to destination: URL) async throws {
        let (file, response) = try await URLSession.shared.download(for: request(path))
        defer { try? FileManager.default.removeItem(at: file) }
        try check(response, nil)
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: file, to: destination)
    }
}
