import AVFoundation
import MediaPlayer
import SwiftUI

@MainActor
final class Player: NSObject, ObservableObject {
    @Published private(set) var queue = PlayQueue()
    @Published private(set) var isPlaying = false
    @Published private(set) var problem = ""

    private let library: Library
    private var audio: AVAudioPlayer?

    init(library: Library) {
        self.library = library
        super.init()
        bindRemote()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(interrupted), name: AVAudioSession.interruptionNotification, object: nil)
        center.addObserver(self, selector: #selector(routeChanged), name: AVAudioSession.routeChangeNotification, object: nil)
    }

    var current: Track? { queue.current.flatMap(library.track) }
    var position: Double { audio?.currentTime ?? 0 }
    var duration: Double { audio?.duration ?? current?.duration ?? 0 }

    func play(_ tracks: [Track], at index: Int) {
        queue.set(tracks.map(\.id), start: index)
        startCurrent()
    }

    func shuffle(_ tracks: [Track]) {
        guard !tracks.isEmpty else { return }
        queue.setShuffled(true)
        play(tracks, at: Int.random(in: tracks.indices))
    }

    func add(_ track: Track) {
        let wasEmpty = queue.current == nil
        queue.add(track.id)
        if wasEmpty { startCurrent() }
    }

    func toggle() {
        isPlaying ? pause() : resume()
    }

    func resume() {
        guard let audio else {
            if queue.current != nil { startCurrent() }
            return
        }
        try? AVAudioSession.sharedInstance().setActive(true)
        isPlaying = audio.play()
        updateNowPlaying()
    }

    func pause() {
        audio?.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func next(automatic: Bool = false) {
        if queue.advance(automatic: automatic) {
            startCurrent()
        } else {
            pause()
            seek(to: 0)
        }
    }

    func previous() {
        if position > 3 || !queue.goBack() {
            seek(to: 0)
        } else {
            startCurrent()
        }
    }

    func jump(toUpcoming offset: Int) {
        if queue.jump(toUpcoming: offset) { startCurrent() }
    }

    func removeUpcoming(_ offset: Int) {
        queue.removeUpcoming(offset)
    }

    func toggleShuffle() {
        queue.setShuffled(!queue.isShuffled)
    }

    func cycleRepeat() {
        switch queue.repeatMode {
        case .off: queue.repeatMode = .all
        case .all: queue.repeatMode = .one
        case .one: queue.repeatMode = .off
        }
    }

    func seek(to seconds: Double) {
        audio?.currentTime = min(max(0, seconds), max(0, duration - 0.1))
        updateNowPlaying()
    }

    private func startCurrent() {
        problem = ""
        for _ in 0..<max(1, queue.order.count) {
            if open() { return }
            if !queue.advance(automatic: false) { break }
        }
        audio = nil
        isPlaying = false
        updateNowPlaying()
    }

    private func open() -> Bool {
        audio?.stop()
        guard let track = current else { return false }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            let player = try AVAudioPlayer(contentsOf: library.audioURL(track))
            player.delegate = self
            guard player.play() else { throw WaveError(message: "it wouldn't start") }
            audio = player
            isPlaying = true
            updateNowPlaying()
            return true
        } catch {
            problem = "Skipped “\(track.title)”: \(error.localizedDescription)"
            return false
        }
    }

    private func updateNowPlaying() {
        let center = MPNowPlayingInfoCenter.default()
        guard let track = current else {
            center.nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artistLabel,
            MPMediaItemPropertyAlbumTitle: track.album,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if let image = library.cover(track) {
            info[MPMediaItemPropertyArtwork] = Self.artwork(image)
        }
        center.nowPlayingInfo = info
    }

    private nonisolated static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    private func bindRemote() {
        let remote = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ action: @escaping @MainActor (Player) -> Void) {
            command.addTarget { [weak self] _ in
                Task { @MainActor in
                    if let self { action(self) }
                }
                return .success
            }
        }
        on(remote.playCommand) { $0.resume() }
        on(remote.pauseCommand) { $0.pause() }
        on(remote.togglePlayPauseCommand) { $0.toggle() }
        on(remote.nextTrackCommand) { $0.next() }
        on(remote.previousTrackCommand) { $0.previous() }
        remote.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let time = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            Task { @MainActor in self?.seek(to: time) }
            return .success
        }
    }

    @objc private nonisolated func interrupted(_ note: Notification) {
        let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
        let options = AVAudioSession.InterruptionOptions(rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
        let shouldResume = options.contains(.shouldResume)
        Task { @MainActor in
            if type == .began {
                pause()
            } else if type == .ended && shouldResume {
                resume()
            }
        }
    }

    @objc private nonisolated func routeChanged(_ note: Notification) {
        let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init)
        guard reason == .oldDeviceUnavailable else { return }
        Task { @MainActor in pause() }
    }
}

extension Player: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor in
            guard let audio, ObjectIdentifier(audio) == finished else { return }
            next(automatic: true)
        }
    }
}
