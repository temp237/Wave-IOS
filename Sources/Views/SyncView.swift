import SwiftUI

struct SyncView: View {
    @EnvironmentObject private var library: Library
    @State private var code = ""
    @State private var isPairing = false

    private var isBusy: Bool { isPairing || library.progress != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Address, like 192.168.1.20", text: $library.host)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(isBusy)
                    if library.isPaired {
                        Button("Sync now") { Task { await library.sync() } }
                            .disabled(isBusy || library.host.isEmpty)
                    }
                } header: {
                    Text("Your PC")
                } footer: {
                    Text("In Wave on your PC, open Settings and turn on Phone sync to see the address. Both devices need to be on the same Wi-Fi.")
                }

                Section(library.isPaired ? "Pair again" : "Pair") {
                    TextField("6-digit code", text: $code)
                        .keyboardType(.numberPad)
                        .disabled(isBusy)
                    Button("Pair") {
                        Task {
                            isPairing = true
                            await library.pair(code: code)
                            isPairing = false
                            code = ""
                        }
                    }
                    .disabled(isBusy || library.host.isEmpty || code.count != 6)
                }

                if isBusy || !library.message.isEmpty {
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
    }
}
