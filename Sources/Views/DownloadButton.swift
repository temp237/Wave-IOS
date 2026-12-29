import SwiftUI

struct DownloadButton: View {
    @EnvironmentObject private var library: Library

    let key: String
    let name: String
    let ids: [String]

    var body: some View {
        let missing = library.missing(ids).count
        if library.isRequested(key) {
            HStack(spacing: 6) {
                Text("\(missing) left").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                ProgressView()
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Downloading \(name), \(missing) songs left")
        } else if missing > 0 {
            Button { library.download(ids, key: key) } label: {
                Image(systemName: "arrow.down.circle").font(.title2).frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .disabled(library.connection == nil || library.isRefreshing)
            .accessibilityLabel("Download \(name)")
        } else if !library.playable(ids).isEmpty {
            Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(Color.waveAccent)
                .frame(width: 44, height: 44)
                .accessibilityLabel("\(name) is downloaded")
        }
    }
}
