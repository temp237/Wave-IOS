import SwiftUI

struct RootView: View {
    @EnvironmentObject private var library: Library
    @State private var tab = UserDefaults.standard.bool(forKey: "synced") ? 0 : 3

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                TrackListView(title: "Library", tracks: library.tracks, emptyText: "Sync with your PC to copy your music here.")
            }
            .withMiniPlayer()
            .tabItem { Label("Library", systemImage: "music.note") }
            .tag(0)

            PlaylistsView()
                .withMiniPlayer()
                .tabItem { Label("Playlists", systemImage: "music.note.list") }
                .tag(1)

            NavigationStack {
                TrackListView(title: "Custom Play", tracks: library.playable(library.data.custom), emptyText: "Whitelist playlists in Custom Play on your PC, then sync.")
            }
            .withMiniPlayer()
            .tabItem { Label("Custom Play", systemImage: "list.star") }
            .tag(2)

            SyncView()
                .withMiniPlayer()
                .tabItem { Label("Sync", systemImage: "arrow.triangle.2.circlepath") }
                .tag(3)
        }
    }
}

struct PlaylistsView: View {
    @EnvironmentObject private var library: Library

    var body: some View {
        NavigationStack {
            List(library.playlists) { playlist in
                let tracks = library.playable(playlist.tracks)
                NavigationLink(value: playlist) {
                    HStack(spacing: 12) {
                        CoverView(track: tracks.first { !$0.cover.isEmpty }, size: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(playlist.name).lineLimit(1)
                            Text(tracks.count == 1 ? "1 song" : "\(tracks.count) songs")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.waveBackground)
            .overlay {
                if library.playlists.isEmpty {
                    ContentUnavailableView("No playlists", systemImage: "music.note.list", description: Text("Playlists you make on your PC show up here after a sync."))
                }
            }
            .navigationTitle("Playlists")
            .navigationDestination(for: Playlist.self) { playlist in
                TrackListView(title: playlist.name, tracks: library.playable(playlist.tracks), emptyText: "This playlist is empty.")
            }
        }
    }
}
