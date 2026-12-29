import Foundation

struct Track: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let duration: Double
    let cover: String
    let ext: String
    let rev: String

    var artistLabel: String { artist.isEmpty ? "Unknown artist" : artist }

    var isSafe: Bool {
        Self.isPlainName(id) && Self.isPlainName(ext) && (cover.isEmpty || Self.isPlainName(cover))
    }

    static func missing(_ ids: [String], from tracks: [String: Track], downloaded: [String: String]) -> [Track] {
        var seen = Set<String>()
        return ids.compactMap { id in
            guard seen.insert(id).inserted, let track = tracks[id], !track.rev.isEmpty, downloaded[id] != track.rev else { return nil }
            return track
        }
    }

    private static func isPlainName(_ text: String) -> Bool {
        !text.isEmpty && text.count <= 128 && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }
}

struct Playlist: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let tracks: [String]
}

struct LibraryData: Codable {
    var tracks: [Track] = []
    var playlists: [Playlist] = []
    var custom: [String] = []
}

func timeText(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return "\(total / 60):" + String(format: "%02d", total % 60)
}
