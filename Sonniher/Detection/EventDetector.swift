import Foundation

/// Turns a stream of loudness readings and classifier results into discrete sound events.
///
/// Pure logic with no audio framework dependencies, so it can be unit tested with synthetic input.
/// All times are seconds on the recording's own clock.
final class EventDetector {
    struct Config {
        var confidenceThreshold: Double
        var minLevelAboveFloor: Float
        var loudNoiseAboveFloor: Float
        /// Long episodes are split so one clip never stands for an hour of snoring.
        var maxEventDuration: TimeInterval = 600

        init(sensitivity: Sensitivity) {
            confidenceThreshold = sensitivity.confidenceThreshold
            minLevelAboveFloor = sensitivity.minLevelAboveFloor
            loudNoiseAboveFloor = sensitivity.loudNoiseAboveFloor
        }
    }

    struct Detected: Equatable {
        let id: UUID
        let category: SoundCategory
        let topLabel: String
        let start: TimeInterval
        let end: TimeInterval
        let peakLevel: Float
        let confidence: Double
        var duration: TimeInterval { end - start }
    }

    enum Output: Equatable {
        case started(id: UUID, at: TimeInterval)
        case ended(Detected)
    }

    private struct Active {
        let id: UUID
        let start: TimeInterval
        var lastActivity: TimeInterval
        var categoryScores: [SoundCategory: Double] = [:]
        var labelScores: [String: Double] = [:]
        var peakLevel: Float = 0
        var confidenceSum: Double = 0
        var confidenceCount: Int = 0

        var leader: SoundCategory {
            categoryScores.max { $0.value < $1.value }?.key ?? .other
        }
    }

    var config: Config
    /// While false (start delay), nothing is detected or counted, but the noise floor still learns the room.
    var isArmed = true
    private(set) var noiseFloor = NoiseFloorTracker()
    private(set) var categorySeconds: [SoundCategory: Double] = [:]
    private(set) var weightedSnoreMinutes: Double = 0
    /// Labels heard in the most recent classifier window (empty while not armed).
    private(set) var lastHits: Set<SoundCategory> = []
    private var active: Active?
    private var recentLevels: [(time: TimeInterval, aboveFloor: Float)] = []

    var hasActiveEvent: Bool { active != nil }

    init(config: Config) {
        self.config = config
    }

    /// Feed one loudness reading (dBFS) covering `duration` seconds that ended at `time`.
    func ingestLevel(time: TimeInterval, level: Float, duration: TimeInterval) -> [Output] {
        noiseFloor.update(level: level, dt: duration)
        let above = noiseFloor.levelAboveFloor(level)
        recentLevels.append((time, above))
        recentLevels.removeAll { time - $0.time > 6 }

        var outputs: [Output] = []
        if var event = active {
            event.peakLevel = max(event.peakLevel, above)
            if above >= config.loudNoiseAboveFloor { event.lastActivity = time }
            active = event
        } else if isArmed, above >= config.loudNoiseAboveFloor {
            // A sudden loud sound: open an event now so the clip starts on time; the classifier names it shortly.
            let event = Active(id: UUID(), start: max(0, time - duration), lastActivity: time, peakLevel: above)
            active = event
            outputs.append(.started(id: event.id, at: event.start))
        }
        outputs.append(contentsOf: closeIfIdle(now: time))
        return outputs
    }

    /// Feed one classifier result for the window `[time - window, time]`, produced every `hop` seconds.
    func ingestClassification(time: TimeInterval, window: TimeInterval, hop: TimeInterval,
                              classifications: [(identifier: String, confidence: Double)]) -> [Output] {
        let windowLevel = peakLevel(from: time - window, to: time)
        var bestPerCategory: [SoundCategory: (label: String, confidence: Double)] = [:]
        var topOther: (label: String, confidence: Double)?

        for item in classifications {
            if let category = LabelMapper.category(for: item.identifier) {
                if (bestPerCategory[category]?.confidence ?? 0) < item.confidence {
                    bestPerCategory[category] = (item.identifier, item.confidence)
                }
            } else if !LabelMapper.background.contains(item.identifier),
                      item.confidence > (topOther?.confidence ?? 0) {
                topOther = (item.identifier, item.confidence)
            }
        }

        let hits = bestPerCategory.filter { category, best in
            best.confidence >= config.confidenceThreshold + LabelMapper.extraConfidence(for: category)
                && windowLevel >= config.minLevelAboveFloor
        }

        var outputs: [Output] = []
        lastHits = isArmed ? Set(hits.keys) : []
        guard isArmed else { return outputs }

        for (category, _) in hits {
            categorySeconds[category, default: 0] += hop
            if category == .snoring {
                weightedSnoreMinutes += hop / 60 * SnoreScore.intensityWeight(levelAboveFloor: windowLevel)
            }
        }

        if let best = hits.max(by: { $0.value.confidence < $1.value.confidence }) {
            outputs.append(contentsOf: touch(time: time, window: window, level: windowLevel) { event in
                event.categoryScores[best.key, default: 0] += best.value.confidence
                event.labelScores[best.value.label, default: 0] += best.value.confidence
                event.confidenceSum += best.value.confidence
                event.confidenceCount += 1
            })
        } else if windowLevel >= config.loudNoiseAboveFloor {
            let label: (label: String, confidence: Double) = topOther ?? (label: LabelMapper.loudNoiseLabel, confidence: 0.3)
            outputs.append(contentsOf: touch(time: time, window: window, level: windowLevel) { event in
                event.categoryScores[.other, default: 0] += max(0.3, label.confidence)
                event.labelScores[label.label, default: 0] += max(0.3, label.confidence)
                event.confidenceSum += label.confidence
                event.confidenceCount += 1
            })
        } else if var event = active, event.labelScores.isEmpty, let other = topOther {
            // Event opened by loudness: keep the best guess of what it was.
            event.labelScores[other.label, default: 0] += other.confidence
            active = event
        }

        outputs.append(contentsOf: closeIfIdle(now: time))
        return outputs
    }

    /// Ends any open event (for example when recording stops).
    func flush(time: TimeInterval) -> [Output] {
        guard let event = active else { return [] }
        active = nil
        return [.ended(finish(event, at: min(time, event.lastActivity)))]
    }

    // MARK: - Private

    private func touch(time: TimeInterval, window: TimeInterval, level: Float, update: (inout Active) -> Void) -> [Output] {
        var outputs: [Output] = []
        var event: Active
        if let current = active {
            event = current
        } else {
            event = Active(id: UUID(), start: max(0, time - window), lastActivity: time)
            outputs.append(.started(id: event.id, at: event.start))
        }
        update(&event)
        event.lastActivity = time
        event.peakLevel = max(event.peakLevel, level)
        active = event
        return outputs
    }

    private func closeIfIdle(now: TimeInterval) -> [Output] {
        guard let event = active else { return [] }
        let idle = now - event.lastActivity
        if idle > event.leader.holdTime || now - event.start >= config.maxEventDuration {
            active = nil
            return [.ended(finish(event, at: event.lastActivity))]
        }
        return []
    }

    private func finish(_ event: Active, at end: TimeInterval) -> Detected {
        let category = event.leader
        let labelsForCategory = event.labelScores.filter { label, _ in
            category == .other ? LabelMapper.category(for: label) == nil : LabelMapper.category(for: label) == category
        }
        let topLabel = (labelsForCategory.isEmpty ? event.labelScores : labelsForCategory)
            .max { $0.value < $1.value }?.key ?? LabelMapper.loudNoiseLabel
        let confidence = event.confidenceCount > 0 ? event.confidenceSum / Double(event.confidenceCount) : 0
        return Detected(
            id: event.id,
            category: category,
            topLabel: topLabel,
            start: event.start,
            end: max(end, event.start + 0.5),
            peakLevel: event.peakLevel,
            confidence: confidence
        )
    }

    private func peakLevel(from start: TimeInterval, to end: TimeInterval) -> Float {
        recentLevels.filter { $0.time >= start - 0.2 && $0.time <= end + 0.2 }.map(\.aboveFloor).max() ?? 0
    }
}
