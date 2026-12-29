import SwiftUI

extension View {
    func withMiniPlayer() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { MiniPlayer() }
    }
}

struct MiniPlayer: View {
    @EnvironmentObject private var player: Player
    @State private var isOpen = false

    var body: some View {
        if let track = player.current {
            HStack(spacing: 12) {
                Button { isOpen = true } label: {
                    HStack(spacing: 12) {
                        CoverView(track: track, size: 40)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(track.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(track.artistLabel).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens Now Playing")
                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title3).frame(width: 44, height: 44)
                }
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.title3).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Next")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.wavePanel, in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 8)
            .padding(.bottom, 6)
            .sheet(isPresented: $isOpen) { NowPlayingView() }
        }
    }
}

struct NowPlayingView: View {
    @EnvironmentObject private var player: Player
    @State private var dragging: Double?
    @State private var showsQueue = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)
            CoverView(track: player.current, size: 300)
            VStack(spacing: 4) {
                Text(player.current?.title ?? "Nothing playing").font(.title2.bold()).lineLimit(2).multilineTextAlignment(.center)
                Text(player.current?.artistLabel ?? "").foregroundStyle(.secondary).lineLimit(1)
            }
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                let length = max(player.duration, 1)
                let position = min(dragging ?? player.position, length)
                VStack(spacing: 4) {
                    Slider(
                        value: Binding(get: { position }, set: { dragging = $0 }),
                        in: 0...length,
                        onEditingChanged: { editing in
                            if editing {
                                dragging = player.position
                            } else {
                                if let dragging { player.seek(to: dragging) }
                                dragging = nil
                            }
                        }
                    )
                    .accessibilityLabel("Position")
                    .accessibilityValue(timeText(position))
                    HStack {
                        Text(timeText(position))
                        Spacer()
                        Text(timeText(player.duration))
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            }
            HStack {
                control("shuffle", "Shuffle", on: player.queue.isShuffled) { player.toggleShuffle() }
                Spacer()
                control("backward.fill", "Previous", size: 28) { player.previous() }
                Spacer()
                control(player.isPlaying ? "pause.circle.fill" : "play.circle.fill", player.isPlaying ? "Pause" : "Play", size: 64) { player.toggle() }
                Spacer()
                control("forward.fill", "Next", size: 28) { player.next() }
                Spacer()
                control(player.queue.repeatMode == .one ? "repeat.1" : "repeat", repeatLabel, on: player.queue.repeatMode != .off) { player.cycleRepeat() }
            }
            Button { showsQueue = true } label: { Label("Queue", systemImage: "list.bullet") }
            if !player.problem.isEmpty {
                Text(player.problem).font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.waveBackground)
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showsQueue) { QueueView() }
    }

    private var repeatLabel: String {
        switch player.queue.repeatMode {
        case .off: "Repeat off"
        case .all: "Repeat all"
        case .one: "Repeat one song"
        }
    }

    private func control(_ symbol: String, _ label: String, size: CGFloat = 20, on: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size))
                .foregroundStyle(on ? Color.waveAccent : Color.secondary)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(label)
    }
}

struct QueueView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library

    var body: some View {
        let upcoming = Array(player.queue.upcoming.prefix(200).enumerated())
        NavigationStack {
            List {
                ForEach(upcoming, id: \.offset) { offset, id in
                    if let track = library.track(id) {
                        Button { player.jump(toUpcoming: offset) } label: { TrackRow(track: track) }
                            .buttonStyle(.plain)
                            .listRowBackground(Color.clear)
                            .swipeActions {
                                Button("Remove", role: .destructive) { player.removeUpcoming(offset) }
                            }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.waveBackground)
            .overlay {
                if upcoming.isEmpty { ContentUnavailableView("Nothing after this", systemImage: "list.bullet") }
            }
            .navigationTitle("Next up")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
