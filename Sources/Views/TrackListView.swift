import SwiftUI

struct TrackListView: View {
    @EnvironmentObject private var player: Player
    @State private var search = ""

    let title: String
    let tracks: [Track]
    let emptyText: String

    private var shown: [Track] {
        let text = search.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return tracks }
        return tracks.filter { "\($0.title) \($0.artist) \($0.album)".localizedCaseInsensitiveContains(text) }
    }

    var body: some View {
        let shown = shown
        List {
            if !shown.isEmpty {
                HStack(spacing: 12) {
                    Button { player.play(shown, at: 0) } label: {
                        Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(.black)
                    Button { player.shuffle(shown) } label: {
                        Label("Shuffle", systemImage: "shuffle").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, track in
                Button { player.play(shown, at: index) } label: {
                    TrackRow(track: track, isCurrent: track.id == player.queue.current)
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
                .swipeActions(edge: .leading) {
                    Button { player.add(track) } label: { Label("Queue", systemImage: "text.append") }
                        .tint(.waveAccent)
                }
                .contextMenu {
                    Button { player.add(track) } label: { Label("Add to queue", systemImage: "text.append") }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.waveBackground)
        .overlay {
            if tracks.isEmpty {
                ContentUnavailableView("Nothing here yet", systemImage: "music.note", description: Text(emptyText))
            } else if shown.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
        .searchable(text: $search)
        .navigationTitle(title)
    }
}

struct TrackRow: View {
    let track: Track
    var isCurrent = false

    var body: some View {
        HStack(spacing: 12) {
            CoverView(track: track, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .lineLimit(1)
                    .foregroundStyle(isCurrent ? Color.waveAccent : Color.primary)
                Text(track.artistLabel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(timeText(track.duration))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }
}

struct CoverView: View {
    @EnvironmentObject private var library: Library
    let track: Track?
    let size: CGFloat

    var body: some View {
        Group {
            if let image = library.cover(track) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Color.wavePanel
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.35))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size > 100 ? 12 : 6))
        .accessibilityHidden(true)
    }
}
