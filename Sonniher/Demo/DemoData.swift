#if DEBUG
import AVFoundation
import Foundation

/// Sample nights for screenshots and UI tests. Launch with `-SonniherDemo` (and `-SonniherDemoRecording`
/// to open the recording screen). Only compiled into Debug builds.
enum DemoData {
    static var isEnabled: Bool { arguments.contains("-SonniherDemo") }
    static var showsRecording: Bool { arguments.contains("-SonniherDemoRecording") }
    private static var arguments: [String] { ProcessInfo.processInfo.arguments }

    /// Demo launches start from default settings and skip onboarding, so UI tests always see the same app.
    /// `-SonniherKeepSettings` keeps the settings of the previous launch; `-SonniherShowOnboarding` shows onboarding.
    static func prepareDefaults() {
        guard isEnabled else { return }
        let defaults = UserDefaults.standard
        if !arguments.contains("-SonniherKeepSettings") {
            defaults.removeObject(forKey: SettingsStore.defaultsKey)
        }
        defaults.set(!arguments.contains("-SonniherShowOnboarding"), forKey: "sonniher.onboarded")
    }

    @MainActor
    static func makeStore() -> SessionStore {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SonniherDemo-\(UUID().uuidString)", isDirectory: true)
        let store = SessionStore(root: root)
        var rng = SeededGenerator(seed: 7)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        for daysAgo in (1...14).reversed() {
            let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today
            let start = day.addingTimeInterval(23 * 3600 + Double.random(in: -2400...1800, using: &rng))
            let factors = demoFactors(daysAgo: daysAgo)
            var night = makeNight(start: start, factors: factors, rng: &rng)
            if daysAgo == 1 {
                night.note = String(localized: "Dreamt about a train. Woke up once around 3.", comment: "Sample note in demo data")
                night.wakeRating = 4
                writeClips(for: &night, in: (try? store.prepareDirectory(for: night.id)) ?? root, rng: &rng)
            }
            store.save(night)
        }
        return store
    }

    /// An in-progress night for the recording screen.
    static func makeActiveNight() -> SleepSession {
        var rng = SeededGenerator(seed: 11)
        let start = Date().addingTimeInterval(-(2 * 3600 + 17 * 60))
        var night = makeNight(start: start, factors: ["congestion"], rng: &rng, length: 2 * 3600 + 17 * 60)
        night.end = nil
        night.lastUpdate = Date()
        return night
    }

    private static func demoFactors(daysAgo: Int) -> [String] {
        switch daysAgo % 7 {
        case 0: return ["alcohol", "late_meal"]
        case 2: return ["nasal_strip", "side_sleeping"]
        case 3: return ["alcohol"]
        case 5: return ["nasal_strip"]
        case 6: return ["congestion", "tired"]
        default: return []
        }
    }

    private static func makeNight(start: Date, factors: [String], rng: inout SeededGenerator,
                                  length: TimeInterval? = nil) -> SleepSession {
        let duration = length ?? Double.random(in: 6.5...8.3, using: &rng) * 3600
        var night = SleepSession(start: start, startDelayMinutes: 15, sensitivity: .medium, factors: factors)
        night.end = start.addingTimeInterval(duration)
        night.lastUpdate = night.end ?? start
        night.listeningSeconds = max(0, duration - 15 * 60)
        night.noiseFloor = -58

        let minutes = Int(duration / 60)
        var snoreMinutes = Set<Int>()
        var episodeCount = Int.random(in: 2...5, using: &rng)
        if factors.contains("alcohol") { episodeCount += 4 }
        if factors.contains("congestion") { episodeCount += 2 }
        if factors.contains("nasal_strip") { episodeCount = max(1, episodeCount - 2) }

        var events: [SoundEvent] = []
        for _ in 0..<episodeCount {
            let first = Int.random(in: 30..<max(31, minutes - 30), using: &rng)
            let length = Int.random(in: 3...22, using: &rng)
            let peak = Float.random(in: 9...26, using: &rng)
            for minute in first..<min(minutes, first + length) { snoreMinutes.insert(minute) }
            events.append(makeEvent(.snoring, label: "snoring", at: start.addingTimeInterval(Double(first) * 60),
                                    duration: Double(length) * 60 * 0.85, peak: peak, rng: &rng))
        }

        let extras: [(SoundCategory, [String], ClosedRange<Int>)] = [
            (.talking, ["speech", "whispering", "laughter"], 1...4),
            (.coughing, ["cough", "sneeze", "throat_clearing"], 0...3),
            (.breathing, ["gasp", "sigh"], 0...2),
            (.other, ["dog_bark", "door", "car_horn", "siren", "knock"], 1...3),
        ]
        for (category, labels, range) in extras {
            for _ in 0..<Int.random(in: range, using: &rng) {
                let minute = Int.random(in: 20..<max(21, minutes - 5), using: &rng)
                let label = labels.randomElement(using: &rng) ?? category.rawValue
                events.append(makeEvent(category, label: label, at: start.addingTimeInterval(Double(minute) * 60 + Double.random(in: 0...59, using: &rng)),
                                        duration: Double.random(in: 1.5...9, using: &rng),
                                        peak: Float.random(in: 7...24, using: &rng), rng: &rng))
            }
        }
        night.events = events.sorted { $0.start < $1.start }

        var weighted = 0.0
        var categorySeconds: [String: Double] = [:]
        for minute in 0..<minutes {
            var bin = TimelineBin(start: start.addingTimeInterval(Double(minute) * 60),
                                  peakLevel: Float.random(in: 0...3.5, using: &rng),
                                  meanLevel: Float.random(in: 0...1, using: &rng), seconds: [:])
            if snoreMinutes.contains(minute) {
                let seconds = Double.random(in: 18...42, using: &rng)
                bin.peakLevel = Float.random(in: 9...24, using: &rng)
                bin.seconds["snoring"] = seconds
                categorySeconds["snoring", default: 0] += seconds
                weighted += seconds / 60 * SnoreScore.intensityWeight(levelAboveFloor: bin.peakLevel)
            }
            for event in night.events where event.category != .snoring {
                if Int(event.start.timeIntervalSince(start) / 60) == minute {
                    bin.peakLevel = max(bin.peakLevel, event.peakLevel)
                    bin.seconds[event.category.rawValue, default: 0] += event.duration
                    categorySeconds[event.category.rawValue, default: 0] += event.duration
                }
            }
            night.timeline.append(bin)
        }
        night.categorySeconds = categorySeconds
        night.weightedSnoreMinutes = weighted
        return night
    }

    private static func makeEvent(_ category: SoundCategory, label: String, at start: Date, duration: TimeInterval,
                                  peak: Float, rng: inout SeededGenerator) -> SoundEvent {
        SoundEvent(id: UUID(), category: category, detectedCategory: category, topLabel: label, start: start,
                   duration: duration, peakLevel: peak, confidence: Double.random(in: 0.62...0.97, using: &rng),
                   clipFileName: nil, clipLeadIn: 0, clipDuration: 0, isFavorite: false)
    }

    /// Writes short synthetic clips so playback works in the demo.
    private static func writeClips(for night: inout SleepSession, in directory: URL, rng: inout SeededGenerator) {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else { return }
        for index in night.events.indices {
            let seconds = min(8, night.events[index].duration + 3)
            let frames = AVAudioFrameCount(seconds * format.sampleRate)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
                  let samples = buffer.floatChannelData?[0] else { continue }
            buffer.frameLength = frames
            let pitch = night.events[index].category == .snoring ? 90.0 : 320.0
            for frame in 0..<Int(frames) {
                let t = Double(frame) / format.sampleRate
                let envelope = max(0, sin(.pi * min(1, max(0, (t - 3) / max(0.5, seconds - 3)))))
                let noise = Double.random(in: -1...1, using: &rng) * 0.05
                samples[frame] = Float((sin(2 * .pi * pitch * t) * 0.25 + noise) * (t < 3 ? 0.1 : envelope))
            }
            let name = "\(night.events[index].id.uuidString).m4a"
            do {
                let writer = try ClipWriter(url: directory.appendingPathComponent(name), format: format)
                writer.write(buffer)
                writer.close()
                night.events[index].clipFileName = name
                night.events[index].clipLeadIn = 3
                night.events[index].clipDuration = seconds
            } catch {
                continue
            }
        }
        if let first = night.events.firstIndex(where: { $0.category == .talking }) {
            night.events[first].isFavorite = true
        }
    }
}

/// Small deterministic random generator (SplitMix64) so demo data looks the same on every run.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
#endif
