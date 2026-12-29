import SwiftUI

struct RootView: View {
    @EnvironmentObject private var library: Library
    @State private var tab = 3

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                TrackListView(title: "Library", tracks: library.tracks, emptyText: "Songs you download show up here.")
            }
            .withMiniPlayer()
            .tabItem { Label("Library", systemImage: "music.note") }
            .tag(0)

            PlaylistsView()
                .withMiniPlayer()
                .tabItem { Label("Playlists", systemImage: "music.note.list") }
                .tag(1)

            NavigationStack {
                TrackListView(title: "Custom Play", tracks: library.playable(library.data.custom), emptyText: library.data.custom.isEmpty ? "Whitelist playlists in Custom Play on your PC first." : "Tap the download button to copy these songs here.")
                    .toolbar { DownloadButton(key: "custom", name: "Custom Play", ids: library.data.custom) }
            }
            .withMiniPlayer()
            .tabItem { Label("Custom Play", systemImage: "list.star") }
            .tag(2)

            SyncView()
                .withMiniPlayer()
                .tabItem { Label("Sync", systemImage: "arrow.triangle.2.circlepath") }
                .tag(3)
        }
        .task { await library.watchConnection() }
        .onAppear { if !library.playlists.isEmpty { tab = 1 } }
        .alert("Wave", isPresented: Binding(get: { library.problem != nil }, set: { if !$0 { library.problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(library.problem ?? "")
        }
    }
}

struct PlaylistsView: View {
    @EnvironmentObject private var library: Library

    var body: some View {
        NavigationStack {
            List(library.playlists) { playlist in
                let tracks = library.playable(playlist.tracks)
                HStack(spacing: 4) {
                    NavigationLink(value: playlist) {
                        HStack(spacing: 12) {
                            CoverView(track: tracks.first { !$0.cover.isEmpty }, size: 48)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name).lineLimit(1)
                                Text(subtitle(playlist, onPhone: tracks.count))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    DownloadButton(key: playlist.id, name: playlist.name, ids: playlist.tracks)
                }
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .refreshable { await library.refresh() }
            .scrollContentBackground(.hidden)
            .background(Color.waveBackground)
            .overlay {
                if library.playlists.isEmpty {
                    ContentUnavailableView("No playlists", systemImage: "music.note.list", description: Text("Playlists you make on your PC show up here once this iPhone connects to it."))
                }
            }
            .navigationTitle("Playlists")
            .navigationDestination(for: Playlist.self) { playlist in
                TrackListView(title: playlist.name, tracks: library.playable(playlist.tracks), emptyText: playlist.tracks.isEmpty ? "This playlist is empty." : "Tap the download button to copy these songs here.")
                    .toolbar { DownloadButton(key: playlist.id, name: playlist.name, ids: playlist.tracks) }
            }
        }
    }

    private func subtitle(_ playlist: Playlist, onPhone: Int) -> String {
        let total = playlist.tracks.count
        let songs = total == 1 ? "1 song" : "\(total) songs"
        return onPhone == 0 || onPhone == total ? songs : "\(onPhone) of \(songs) on this iPhone"
    }
}
