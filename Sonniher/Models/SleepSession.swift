import Foundation

/// One detected sound, with an optional audio clip on disk.
struct SoundEvent: Codable, Identifiable, Hashable {
    var id: UUID
    /// The label shown to the user (may be corrected by the user).
    var category: SoundCategory
    /// The label the detector picked.
    var detectedCategory: SoundCategory
    /// The strongest raw SoundAnalysis class, for example "dog_bark".
    var topLabel: String
    var start: Date
    var duration: TimeInterval
    /// Peak loudness in dB above the room's noise floor.
    var peakLevel: Float
    /// Mean classifier confidence (0...1).
    var confidence: Double
    /// File name inside the night's folder, or nil when no clip was kept.
    var clipFileName: String?
    /// Seconds of audio in the clip before `start` (pre-roll).
    var clipLeadIn: TimeInterval
    var clipDuration: TimeInterval
    var isFavorite: Bool

    var wasRelabeled: Bool { category != detectedCategory }
    var end: Date { start.addingTimeInterval(duration) }
    var detailName: String { LabelMapper.displayName(for: topLabel) }
}

/// Loudness and sound activity for one minute of the night.
struct TimelineBin: Codable, Hashable {
    var start: Date
    /// Peak dB above noise floor in this minute.
    var peakLevel: Float
    /// Mean dB above noise floor in this minute.
    var meanLevel: Float
    /// Seconds of each label heard in this minute.
    var seconds: [String: Double]

    var dominantCategory: SoundCategory? {
        guard let best = seconds.max(by: { $0.value < $1.value }), best.value >= 1 else { return nil }
        return SoundCategory(rawValue: best.key)
    }
}

struct SleepSession: Codable, Identifiable, Equatable {
    var id: UUID
    var start: Date
    var end: Date?
    var lastUpdate: Date
    var events: [SoundEvent]
    var timeline: [TimelineBin]
    /// Seconds each label was heard (from the classifier, independent of events).
    var categorySeconds: [String: Double]
    /// Snoring minutes weighted by loudness (1x quiet, 2x medium, 3x loud).
    var weightedSnoreMinutes: Double
    /// Seconds the detector was armed (after the start delay).
    var listeningSeconds: Double
    var startDelayMinutes: Int
    var sensitivity: Sensitivity
    var noiseFloor: Float?
    var factors: [String]
    var note: String
    var wakeRating: Int?
    /// True when the app was closed or crashed before the night was stopped.
    var interrupted: Bool
    /// Times listening was paused by the system (calls, alarms...).
    var pauses: [DateInterval]

    init(id: UUID = UUID(), start: Date = Date(), startDelayMinutes: Int, sensitivity: Sensitivity, factors: [String]) {
        self.id = id
        self.start = start
        self.end = nil
        self.lastUpdate = start
        self.events = []
        self.timeline = []
        self.categorySeconds = [:]
        self.weightedSnoreMinutes = 0
        self.listeningSeconds = 0
        self.startDelayMinutes = startDelayMinutes
        self.sensitivity = sensitivity
        self.noiseFloor = nil
        self.factors = factors
        self.note = ""
        self.wakeRating = nil
        self.interrupted = false
        self.pauses = []
    }

    var effectiveEnd: Date { end ?? lastUpdate }
    var duration: TimeInterval { max(0, effectiveEnd.timeIntervalSince(start)) }
    var isActive: Bool { end == nil && !interrupted }

    var snoreScore: Int {
        SnoreScore.score(weightedSnoreMinutes: weightedSnoreMinutes, listeningSeconds: listeningSeconds)
    }

    func seconds(of category: SoundCategory) -> Double { categorySeconds[category.rawValue] ?? 0 }

    func events(of category: SoundCategory) -> [SoundEvent] { events.filter { $0.category == category } }

    func count(of category: SoundCategory) -> Int { events.lazy.filter { $0.category == category }.count }

    var clipCount: Int { events.lazy.filter { $0.clipFileName != nil }.count }

    /// Label used to group nights by the calendar day they belong to (a night started after midnight still counts for the previous evening).
    var nightOf: Date {
        let calendar = Calendar.current
        let shifted = start.addingTimeInterval(-6 * 3600)
        return calendar.startOfDay(for: shifted)
    }
}
