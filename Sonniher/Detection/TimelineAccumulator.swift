import Foundation

/// Collects per-minute loudness and label activity for the night's timeline chart.
struct TimelineAccumulator {
    struct Bin: Equatable {
        var minute: Int
        var peak: Float = 0
        var sum: Float = 0
        var samples: Int = 0
        var seconds: [SoundCategory: Double] = [:]
        var mean: Float { samples > 0 ? sum / Float(samples) : 0 }
    }

    let binLength: TimeInterval
    private(set) var current: Bin?

    init(binLength: TimeInterval = 60) {
        self.binLength = binLength
    }

    /// Returns a finished bin when `time` moves into a new minute.
    mutating func ingest(time: TimeInterval, aboveFloor: Float) -> Bin? {
        let minute = Int(time / binLength)
        var finished: Bin?
        if let bin = current, bin.minute != minute {
            finished = bin
            current = nil
        }
        var bin = current ?? Bin(minute: minute)
        bin.peak = max(bin.peak, aboveFloor)
        bin.sum += aboveFloor
        bin.samples += 1
        current = bin
        return finished
    }

    mutating func add(category: SoundCategory, seconds: Double) {
        current?.seconds[category, default: 0] += seconds
    }

    mutating func flush() -> Bin? {
        defer { current = nil }
        return current
    }
}
