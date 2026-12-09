import AVFoundation
import UIKit

/// Live loudness for the recording screen, kept separate so the rest of the app doesn't redraw 4 times a second.
@MainActor
final class LiveMeter: ObservableObject {
    @Published var level: Float = 0
    @Published var hearing = false
}

/// Runs one night: audio session, the listening pipeline, interruptions, and saving as it goes.
@MainActor
final class NightRecorder: ObservableObject {
    enum Status: Equatable {
        case idle
        case waiting(until: Date)
        case listening
        case interrupted
    }

    enum RecorderError: LocalizedError {
        case permissionDenied

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return String(localized: "Sonniher needs microphone access to hear sounds at night. You can turn it on in Settings.")
            }
        }
    }

    @Published private(set) var session: SleepSession?
    @Published private(set) var status: Status = .idle
    @Published private(set) var lastEvent: SoundEvent?
    /// Set when a night ends, so the morning report can open.
    @Published var finishedSessionID: UUID?

    let meter = LiveMeter()

    var isRecording: Bool { session != nil }

    private let store: SessionStore
    private let settingsStore: SettingsStore
    private var pipeline: AudioPipeline?
    private var observers: [NSObjectProtocol] = []
    private var lastSave = Date.distantPast
    private var lastStart = Date.distantPast
    private var pauseStartedAt: Date?
    private var retryTask: Task<Void, Never>?

    init(store: SessionStore, settings: SettingsStore) {
        self.store = store
        self.settingsStore = settings
    }

    static var hasPermission: Bool {
        AVAudioApplication.shared.recordPermission == .granted
    }

    static func requestPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    // MARK: - Start and stop

    func start(factors: [String], startDelayMinutes: Int) async throws {
        guard session == nil else { return }
        guard await Self.requestPermission() else { throw RecorderError.permissionDenied }
        guard session == nil else { return }

        let settings = settingsStore.settings
        let night = SleepSession(startDelayMinutes: startDelayMinutes, sensitivity: settings.sensitivity, factors: factors)
        let directory = try store.prepareDirectory(for: night.id)
        let pipeline = AudioPipeline(
            directory: directory,
            origin: night.start,
            settings: DetectionSettings(settings: settings, startDelayMinutes: startDelayMinutes)
        )
        pipeline.delegate = self

        try activateAudioSession()
        do {
            try pipeline.start()
        } catch {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            throw error
        }

        lastStart = Date()
        self.pipeline = pipeline
        session = night
        lastEvent = nil
        status = currentListeningStatus(for: night)
        store.save(night)
        lastSave = Date()
        observeSystemEvents()
        UIApplication.shared.isIdleTimerDisabled = settings.keepScreenOn
    }

    func stop() {
        guard let pipeline else {
            #if DEBUG
            if session != nil { finalize() }
            #endif
            return
        }
        self.pipeline = nil
        retryTask?.cancel()
        retryTask = nil
        removeObservers()
        pipeline.stop { [weak self] in
            self?.finalize()
        }
    }

    #if DEBUG
    /// Shows the recording screen with a sample night (screenshots and UI tests only).
    func showDemoRecording() {
        guard session == nil else { return }
        let night = DemoData.makeActiveNight()
        session = night
        lastEvent = night.events.last
        status = .listening
        meter.level = 7
    }
    #endif

    private func finalize() {
        guard var night = session else { return }
        let now = Date()
        if let pausedAt = pauseStartedAt {
            night.pauses.append(DateInterval(start: pausedAt, end: max(now, pausedAt)))
            pauseStartedAt = nil
        }
        night.end = now
        night.lastUpdate = now
        store.save(night)
        session = nil
        status = .idle
        meter.level = 0
        meter.hearing = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        UIApplication.shared.isIdleTimerDisabled = false
        finishedSessionID = night.id
    }

    // MARK: - Audio session

    private func activateAudioSession() throws {
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
        if let builtInMic = audioSession.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try? audioSession.setPreferredInput(builtInMic)
        }
        try audioSession.setActive(true)
    }

    private func currentListeningStatus(for night: SleepSession) -> Status {
        let detectionStart = night.start.addingTimeInterval(TimeInterval(night.startDelayMinutes * 60))
        return detectionStart > Date() ? .waiting(until: detectionStart) : .listening
    }

    // MARK: - Interruptions (calls, alarms, Siri, route changes)

    private func observeSystemEvents() {
        removeObservers()
        let center = NotificationCenter.default
        let audioSession = AVAudioSession.sharedInstance()

        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                            object: audioSession, queue: .main) { [weak self] note in
            let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            MainActor.assumeIsolated { self?.handleInterruption(typeValue: typeValue) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification,
                                            object: audioSession, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.restartListening() }
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange,
                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleConfigurationChange() }
        })
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.resumeListening() }
        })
    }

    private func removeObservers() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
    }

    private func handleInterruption(typeValue: UInt?) {
        guard session != nil, let typeValue, let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        switch type {
        case .began:
            pipeline?.pause()
            if pauseStartedAt == nil { pauseStartedAt = Date() }
            status = .interrupted
            meter.level = 0
            meter.hearing = false
            saveNow()
        case .ended:
            resumeListening()
        @unknown default:
            break
        }
    }

    private func handleConfigurationChange() {
        // Starting the engine can itself post a configuration change; ignore those.
        guard session != nil, Date().timeIntervalSince(lastStart) > 2 else { return }
        restartListening()
    }

    private func restartListening() {
        guard session != nil, let pipeline else { return }
        pipeline.pause()
        resumeListening()
    }

    private func resumeListening() {
        guard let night = session, let pipeline, !pipeline.isRunning else { return }
        do {
            try activateAudioSession()
            try pipeline.start()
            lastStart = Date()
            retryTask?.cancel()
            retryTask = nil
            if let pausedAt = pauseStartedAt {
                session?.pauses.append(DateInterval(start: pausedAt, end: max(Date(), pausedAt)))
                pauseStartedAt = nil
            }
            status = currentListeningStatus(for: night)
            saveNow()
        } catch {
            if pauseStartedAt == nil { pauseStartedAt = Date() }
            status = .interrupted
            scheduleRetry()
        }
    }

    private func scheduleRetry() {
        guard retryTask == nil else { return }
        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            guard !Task.isCancelled else { return }
            self?.retryTask = nil
            self?.resumeListening()
        }
    }

    // MARK: - Saving

    private func saveNow() {
        guard let session else { return }
        store.save(session)
        lastSave = Date()
    }

    private func saveIfDue() {
        if Date().timeIntervalSince(lastSave) >= 30 { saveNow() }
    }
}

extension NightRecorder: AudioPipelineDelegate {
    func pipeline(_ pipeline: AudioPipeline, didMeasureLevel aboveFloor: Float, armed: Bool) {
        guard session != nil, status != .interrupted else { return }
        meter.level = aboveFloor
        if armed, case .waiting = status { status = .listening }
    }

    func pipeline(_ pipeline: AudioPipeline, didStartEventAt date: Date) {
        meter.hearing = true
    }

    func pipeline(_ pipeline: AudioPipeline, didFinish event: SoundEvent) {
        meter.hearing = false
        guard session != nil else { return }
        session?.events.append(event)
        session?.lastUpdate = Date()
        lastEvent = event
        saveNow()
    }

    func pipeline(_ pipeline: AudioPipeline, didFinish bin: TimelineBin) {
        guard session != nil else { return }
        session?.timeline.append(bin)
        saveIfDue()
    }

    func pipeline(_ pipeline: AudioPipeline, didUpdate stats: PipelineStats) {
        guard session != nil else { return }
        session?.categorySeconds = stats.categorySeconds
        session?.weightedSnoreMinutes = stats.weightedSnoreMinutes
        session?.listeningSeconds = stats.listeningSeconds
        session?.noiseFloor = stats.noiseFloor
        session?.lastUpdate = Date()
        saveIfDue()
    }

    func pipelineReachedAutoStop(_ pipeline: AudioPipeline) {
        stop()
    }
}
