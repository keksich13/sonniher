import AVFoundation

/// Playback position, published 10 times a second. Kept apart from `ClipPlayer` so only the scrub bar redraws.
@MainActor
final class PlaybackProgress: ObservableObject {
    @Published var currentTime: TimeInterval = 0
}

/// Plays event clips, one at a time or as a queue ("play all").
@MainActor
final class ClipPlayer: NSObject, ObservableObject {
    struct Item: Equatable {
        let id: UUID
        let url: URL
    }

    @Published private(set) var currentID: UUID?
    @Published private(set) var isPlaying = false
    @Published private(set) var duration: TimeInterval = 0
    let progress = PlaybackProgress()
    @Published private(set) var queueCount = 0

    private var player: AVAudioPlayer?
    private var upNext: [Item] = [] {
        didSet { queueCount = upNext.count }
    }
    private var timer: Timer?

    func toggle(_ item: Item) {
        if currentID == item.id, let player {
            if player.isPlaying { pause() } else { resume() }
        } else {
            upNext = []
            play(item)
        }
    }

    func playAll(_ items: [Item]) {
        guard let first = items.first else { return }
        upNext = Array(items.dropFirst())
        play(first)
    }

    func pause() {
        player?.pause()
        isPlaying = false
        stopTimer()
    }

    func resume() {
        guard let player else { return }
        prepareAudioSession()
        player.play()
        isPlaying = true
        startTimer()
    }

    func seek(to time: TimeInterval) {
        guard let player else { return }
        player.currentTime = min(max(0, time), player.duration)
        progress.currentTime = player.currentTime
    }

    func skip() {
        next()
    }

    func stop() {
        player?.stop()
        player = nil
        upNext = []
        currentID = nil
        isPlaying = false
        progress.currentTime = 0
        duration = 0
        stopTimer()
    }

    private func play(_ item: Item) {
        stopTimer()
        player?.stop()
        do {
            prepareAudioSession()
            let newPlayer = try AVAudioPlayer(contentsOf: item.url)
            newPlayer.delegate = self
            newPlayer.prepareToPlay()
            newPlayer.play()
            player = newPlayer
            currentID = item.id
            duration = newPlayer.duration
            progress.currentTime = 0
            isPlaying = true
            startTimer()
        } catch {
            next()
        }
    }

    fileprivate func next() {
        if upNext.isEmpty {
            stop()
        } else {
            play(upNext.removeFirst())
        }
    }

    private func prepareAudioSession() {
        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.playback, mode: .default)
        try? audioSession.setActive(true)
    }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let player = self.player else { return }
                self.progress.currentTime = player.currentTime
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}

extension ClipPlayer: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.next()
        }
    }
}
