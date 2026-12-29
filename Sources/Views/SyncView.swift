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
                    Button("Sync now") { Task { await library.sync() } }
                        .disabled(library.connection == nil || library.progress != nil)
                } header: {
                    Text("Your PC")
                } footer: {
                    Text("Plug this iPhone into your PC or join the same Wi-Fi. Wave needs to be open on the PC, with Phone sync turned on in its settings.")
                }

                if library.progress != nil || !library.message.isEmpty {
                    Section("Status") {
                        Text(library.message)
                        if let progress = library.progress, progress.total > 0 {
                            ProgressView(value: Double(progress.done), total: Double(progress.total)) {
                                Text("\(progress.done) of \(progress.total) files")
                            }
                        }
                    }
                }

                Section { LabeledContent("Songs on this iPhone", value: "\(library.tracks.count)") }
            }
            .scrollContentBackground(.hidden)
            .background(Color.waveBackground)
            .navigationTitle("Sync")
        }
        .task { await library.watchConnection() }
    }
}
