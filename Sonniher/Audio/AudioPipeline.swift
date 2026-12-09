import AVFoundation
import SoundAnalysis

/// What the pipeline needs to know for one night.
struct DetectionSettings {
    var sensitivity: Sensitivity
    var keepClips: Set<SoundCategory>
    var maxClipSeconds: TimeInterval
    var preRollSeconds: TimeInterval = 3
    /// Seconds after the start of the night before detection begins.
    var startDelay: TimeInterval
    /// Seconds after the start of the night when listening stops on its own.
    var autoStopAfter: TimeInterval?

    init(settings: AppSettings, startDelayMinutes: Int) {
        sensitivity = settings.sensitivity
        keepClips = Set(SoundCategory.allCases.filter { settings.keepsClips(for: $0) })
        maxClipSeconds = TimeInterval(max(5, settings.maxClipSeconds))
        startDelay = TimeInterval(max(0, startDelayMinutes) * 60)
        autoStopAfter = settings.autoStopHours > 0 ? TimeInterval(settings.autoStopHours * 3600) : nil
    }
}

struct PipelineStats: Equatable {
    var categorySeconds: [String: Double]
    var weightedSnoreMinutes: Double
    var listeningSeconds: Double
    var noiseFloor: Float?
}

@MainActor
protocol AudioPipelineDelegate: AnyObject {
    func pipeline(_ pipeline: AudioPipeline, didMeasureLevel aboveFloor: Float, armed: Bool)
    func pipeline(_ pipeline: AudioPipeline, didStartEventAt date: Date)
    func pipeline(_ pipeline: AudioPipeline, didFinish event: SoundEvent)
    func pipeline(_ pipeline: AudioPipeline, didFinish bin: TimelineBin)
    func pipeline(_ pipeline: AudioPipeline, didUpdate stats: PipelineStats)
    func pipelineReachedAutoStop(_ pipeline: AudioPipeline)
}

enum PipelineError: LocalizedError {
    case noMicrophone

    var errorDescription: String? {
        switch self {
        case .noMicrophone: return String(localized: "No microphone input is available.")
        }
    }
}

/// Listens to the microphone, classifies sounds on device with SoundAnalysis and writes a clip per event.
///
/// `start`, `pause` and `stop` are called on the main thread. Audio is processed on a private serial queue,
/// and results reach the delegate on the main thread in the order they happened.
final class AudioPipeline: NSObject {
    weak var delegate: AudioPipelineDelegate?

    let directory: URL
    let origin: Date
    let settings: DetectionSettings

    private(set) var isRunning = false
    private var engine: AVAudioEngine?
    private let queue = DispatchQueue(label: "app.sonniher.audio-pipeline", qos: .userInitiated)
    private let overlapFactor = 0.5

    // Everything below is only touched on `queue`.
    private let detector: EventDetector
    private var timeline = TimelineAccumulator()
    private var ring: PCMRingBuffer
    private var analyzer: SNAudioStreamAnalyzer?
    private var currentRequest: SNClassifySoundRequest?
    private var format: AVAudioFormat?
    private var isListening = false
    private var sampleRate: Double = 48_000
    private var framePosition: AVAudioFramePosition = 0
    private var runOffset: TimeInterval = 0
    private var listeningSeconds: Double = 0
    private var activeClip: ActiveClip?
    private var closedClips: [UUID: ClosedClip] = [:]
    private var lastLevelReport: TimeInterval = -1
    private var lastStatsReport: TimeInterval = -1
    private var autoStopSent = false

    private struct ActiveClip {
        let eventID: UUID
        let fileName: String
        let writer: ClipWriter
        let startTime: TimeInterval
    }

    private struct ClosedClip {
        let fileName: String
        let startTime: TimeInterval
        let duration: TimeInterval
    }

    init(directory: URL, origin: Date, settings: DetectionSettings) {
        self.directory = directory
        self.origin = origin
        self.settings = settings
        self.detector = EventDetector(config: EventDetector.Config(sensitivity: settings.sensitivity))
        // Pre-roll, plus one classifier window, plus slack for analysis latency.
        self.ring = PCMRingBuffer(capacity: settings.preRollSeconds + 4)
        super.init()
    }

    // MARK: - Control (main thread)

    /// Starts (or resumes) listening. The audio session must already be active.
    func start() throws {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw PipelineError.noMicrophone }

        try beginRun(format: format, clockOffset: Date().timeIntervalSince(origin))

        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            guard let self, let copy = buffer.deepCopy() else { return }
            self.queue.async { self.process(copy) }
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            queue.sync {
                self.isListening = false
                self.analyzer = nil
                self.currentRequest = nil
            }
            throw error
        }
        self.engine = engine
        isRunning = true
    }

    /// Starts listening to audio passed to `ingest(_:)` instead of the microphone, on the recording's own clock.
    /// Used by the end-to-end tests to run real audio through the same detection, clips and timeline.
    func startOffline(format: AVAudioFormat) throws {
        try beginRun(format: format, clockOffset: 0)
        isRunning = true
    }

    /// Feeds audio after `startOffline(format:)`, as if the microphone had just delivered it, and waits until
    /// it and the classifier results it produced have been handled (so results line up with the audio like live).
    func ingest(_ buffer: AVAudioPCMBuffer) {
        guard let copy = buffer.deepCopy() else { return }
        queue.sync { self.process(copy) }
        queue.sync {}
    }

    /// Waits until all audio passed to `ingest(_:)` has been classified and handled. No audio can follow.
    func finishOfflineInput() {
        queue.sync { self.analyzer?.completeAnalysis() }
        queue.sync {}
    }

    private func beginRun(format: AVAudioFormat, clockOffset: TimeInterval) throws {
        let analyzer = SNAudioStreamAnalyzer(format: format)
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        Self.configureWindow(of: request, preferredSeconds: 1.5)
        request.overlapFactor = overlapFactor
        try analyzer.add(request, withObserver: self)

        queue.sync {
            let previousEnd = self.currentTime
            self.analyzer = analyzer
            self.currentRequest = request
            self.format = format
            self.sampleRate = format.sampleRate
            self.framePosition = 0
            self.runOffset = max(clockOffset, previousEnd)
            self.ring.removeAll()
            self.isListening = true
        }
    }

    /// Stops listening, for example during a phone call. Any open event is closed. Call `start()` to resume.
    func pause() {
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
        isRunning = false
        queue.sync {
            self.isListening = false
            self.handle(self.detector.flush(time: self.currentTime))
            self.closeActiveClip()
            self.analyzer?.removeAllRequests()
            self.analyzer = nil
            self.currentRequest = nil
            self.reportStats()
        }
    }

    /// Stops for good. `completion` runs on the main thread after every result has been delivered.
    func stop(completion: @escaping @MainActor () -> Void) {
        pause()
        queue.sync {
            if let bin = self.timeline.flush() { self.emit(bin) }
            self.reportStats()
        }
        onMain(completion)
    }

    /// Short windows react quickly to a single cough or word; the built-in classifier allows a range of sizes.
    private static func configureWindow(of request: SNClassifySoundRequest, preferredSeconds: Double) {
        switch request.windowDurationConstraint {
        case .enumeratedDurations(let options):
            let best = options.min { first, second in
                abs(first.seconds - preferredSeconds) < abs(second.seconds - preferredSeconds)
            }
            if let best { request.windowDuration = best }
        case .durationRange(let range):
            let lower = range.start.seconds
            let upper = range.end.seconds
            let seconds = min(max(preferredSeconds, lower), upper)
            request.windowDuration = CMTime(seconds: seconds, preferredTimescale: 48_000)
        @unknown default:
            break
        }
    }

    // MARK: - Processing (queue)

    private var currentTime: TimeInterval {
        runOffset + Double(framePosition) / sampleRate
    }

    private func process(_ buffer: AVAudioPCMBuffer) {
        guard isListening, buffer.frameLength > 0 else { return }
        let frames = buffer.frameLength
        let duration = Double(frames) / sampleRate
        let start = currentTime
        let end = start + duration

        ring.append(buffer, at: start, duration: duration)
        if let clip = activeClip {
            clip.writer.write(buffer)
            if clip.writer.duration >= settings.maxClipSeconds { closeActiveClip() }
        }

        let armed = end >= settings.startDelay
        detector.isArmed = armed
        if armed { listeningSeconds += duration }

        let level = buffer.rmsLevel()
        handle(detector.ingestLevel(time: end, level: level, duration: duration))
        let aboveFloor = detector.noiseFloor.levelAboveFloor(level)
        // The buffer's middle decides its minute, so a buffer ending exactly on a minute boundary stays in its minute.
        if let bin = timeline.ingest(time: start + duration / 2, aboveFloor: aboveFloor) { emit(bin) }

        analyzer?.analyze(buffer, atAudioFramePosition: framePosition)
        framePosition += AVAudioFramePosition(frames)

        if end - lastLevelReport >= 0.25 {
            lastLevelReport = end
            onMain { [weak self] in
                guard let self else { return }
                self.delegate?.pipeline(self, didMeasureLevel: aboveFloor, armed: armed)
            }
        }
        if end - lastStatsReport >= 10 {
            reportStats()
        }
        if let stopAt = settings.autoStopAfter, !autoStopSent, end >= stopAt {
            autoStopSent = true
            onMain { [weak self] in
                guard let self else { return }
                self.delegate?.pipelineReachedAutoStop(self)
            }
        }
    }

    fileprivate func ingestClassification(request: SNRequest, end: Double, window: Double,
                                          items: [(identifier: String, confidence: Double)]) {
        guard isListening, (request as AnyObject) === currentRequest, end.isFinite, window.isFinite, window > 0 else { return }
        let time = runOffset + end
        let hop = window * (1 - overlapFactor)
        handle(detector.ingestClassification(time: time, window: window, hop: hop, classifications: items))
        for category in detector.lastHits {
            timeline.add(category: category, seconds: hop)
        }
    }

    private func handle(_ outputs: [EventDetector.Output]) {
        for output in outputs {
            switch output {
            case let .started(id, at):
                openClip(for: id, at: at)
                let date = origin.addingTimeInterval(at)
                onMain { [weak self] in
                    guard let self else { return }
                    self.delegate?.pipeline(self, didStartEventAt: date)
                }
            case let .ended(detected):
                finish(detected)
            }
        }
    }

    private func openClip(for eventID: UUID, at time: TimeInterval) {
        closeActiveClip()
        guard let format else { return }
        let fileName = "\(eventID.uuidString).m4a"
        do {
            let writer = try ClipWriter(url: directory.appendingPathComponent(fileName), format: format)
            let preRoll = ring.buffers(endingAfter: time - settings.preRollSeconds)
            for item in preRoll { writer.write(item.buffer) }
            activeClip = ActiveClip(eventID: eventID, fileName: fileName, writer: writer,
                                    startTime: preRoll.first?.time ?? time)
        } catch {
            activeClip = nil
        }
    }

    private func closeActiveClip() {
        guard let clip = activeClip else { return }
        clip.writer.close()
        closedClips[clip.eventID] = ClosedClip(fileName: clip.fileName, startTime: clip.startTime,
                                               duration: clip.writer.duration)
        activeClip = nil
    }

    private func finish(_ detected: EventDetector.Detected) {
        if activeClip?.eventID == detected.id { closeActiveClip() }
        let clip = closedClips.removeValue(forKey: detected.id)
        var fileName = clip?.fileName
        if let name = fileName, !settings.keepClips.contains(detected.category) || (clip?.duration ?? 0) < 0.2 {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
            fileName = nil
        }
        let event = SoundEvent(
            id: detected.id,
            category: detected.category,
            detectedCategory: detected.category,
            topLabel: detected.topLabel,
            start: origin.addingTimeInterval(detected.start),
            duration: detected.duration,
            peakLevel: detected.peakLevel,
            confidence: detected.confidence,
            clipFileName: fileName,
            clipLeadIn: fileName == nil ? 0 : max(0, detected.start - (clip?.startTime ?? detected.start)),
            clipDuration: fileName == nil ? 0 : (clip?.duration ?? 0),
            isFavorite: false
        )
        onMain { [weak self] in
            guard let self else { return }
            self.delegate?.pipeline(self, didFinish: event)
        }
    }

    private func emit(_ bin: TimelineAccumulator.Bin) {
        let timelineBin = TimelineBin(
            start: origin.addingTimeInterval(TimeInterval(bin.minute) * timeline.binLength),
            peakLevel: bin.peak,
            meanLevel: bin.mean,
            seconds: Dictionary(uniqueKeysWithValues: bin.seconds.map { ($0.key.rawValue, $0.value) })
        )
        onMain { [weak self] in
            guard let self else { return }
            self.delegate?.pipeline(self, didFinish: timelineBin)
        }
    }

    private func reportStats() {
        lastStatsReport = currentTime
        let stats = PipelineStats(
            categorySeconds: Dictionary(uniqueKeysWithValues: detector.categorySeconds.map { ($0.key.rawValue, $0.value) }),
            weightedSnoreMinutes: detector.weightedSnoreMinutes,
            listeningSeconds: listeningSeconds,
            noiseFloor: detector.noiseFloor.floor
        )
        onMain { [weak self] in
            guard let self else { return }
            self.delegate?.pipeline(self, didUpdate: stats)
        }
    }

    /// Delivers work to the main thread in FIFO order.
    private func onMain(_ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { work() }
        }
    }
}

extension AudioPipeline: SNResultsObserving {
    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult else { return }
        let items = result.classifications.prefix(12).map { (identifier: $0.identifier, confidence: $0.confidence) }
        let end = result.timeRange.end.seconds
        let window = result.timeRange.duration.seconds
        queue.async { [weak self] in
            self?.ingestClassification(request: request, end: end, window: window, items: items)
        }
    }

    func request(_ request: SNRequest, didFailWithError error: Error) {}

    func requestDidComplete(_ request: SNRequest) {}
}
