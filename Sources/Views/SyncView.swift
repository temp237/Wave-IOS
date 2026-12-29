import SwiftUI

struct SyncView: View {
    @EnvironmentObject private var library: Library

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let connection = library.connection {
                        Label(connection.label, systemImage: connection == .cable ? "cable.connector" : "wifi")
                            .foregroundStyle(Color.waveAccent)
                    } else {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Looking for your PC…")
                        }
                    }
                    if library.speed > 0 {
                        LabeledContent("Speed", value: String(format: "%.1f MB/s", library.speed / 1_000_000))
                    }
                    Button(library.isRefreshing ? "Checking…" : "Check for changes") { Task { await library.refresh() } }
                        .disabled(library.connection == nil || library.isRefreshing || library.isDownloading)
                } header: {
                    Text("Your PC")
                } footer: {
                    Text("Plug this iPhone into your PC or join the same Wi-Fi. Wave needs to be open on the PC, with Phone sync turned on in its settings.")
                }

                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("All songs")
                            Text("\(library.tracks.count) of \(library.data.tracks.count) on this iPhone")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        DownloadButton(key: "all", name: "all songs", ids: library.data.tracks.map(\.id))
                    }
                } footer: {
                    Text("To download just one playlist, use its button in the Playlists tab. Keep Wave open while it downloads.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.waveBackground)
            .navigationTitle("Sync")
        }
        .onAppear { library.looksOften = true }
        .onDisappear { library.looksOften = false }
    }
}
